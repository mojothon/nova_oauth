# tests/test_oauth.mojo
"""In-process OAuth 2.0 authorization-server test suite for nova_oauth.

Mirrors ``scripts/smoke.sh``'s nine-step end-to-end flow (login → create
client → authorize/consent → authorization code → token → /me → refresh →
introspect → revoke) as deterministic ``TestClient`` unit tests, plus
failure paths: bad password, unknown client, code replay, refresh-token
rotation, missing client auth, client-credentials grant, and PKCE
success/failure.

Every assertion uses ``nova.testing.check`` — a real runtime check that
aborts on failure (plain ``assert`` was a no-op on the Mojo 1.0 compiler this
suite was first written for; ``check`` is kept because it is correct on every
version).  Each test mounts a fresh app over an isolated throwaway SQLite
database (the store has no reset()).

Run with:  pixi run test   (tests/run_tests.sh)
"""

from std.collections import List
from std.python import Python, PythonObject

from nova import Nova
from nova.core.request import NovaRequest
from nova.http import HeaderMap
from nova.http.responses import Response, json
from nova.testing import TestClient, body_text
from nova.testing.check import check

from nova_oauth import OAuthConfig, mount_oauth
from nova_oauth.auth import bearer_token, validate_access_token
from nova_oauth.tokens import pkce_challenge


comptime REDIRECT_URI = "http://127.0.0.1:8080/cb"


# ── request helpers (mirrors nova_starter's verified test-suite helpers) ──


def _str_to_bytes(s: String) raises -> List[UInt8]:
    var out = List[UInt8]()
    var p = s.unsafe_ptr()
    for i in range(s.byte_length()):
        out.append(p.unsafe_offset(i)[])
    return out^


def _form_headers() raises -> HeaderMap:
    var h = HeaderMap()
    h.set("Content-Type", "application/x-www-form-urlencoded")
    return h^


def _cookie_headers(pair: String) raises -> HeaderMap:
    var h = HeaderMap()
    h.set("Cookie", pair)
    return h^


def _with_cookie(base: HeaderMap, cookie: String) raises -> HeaderMap:
    var h = HeaderMap()
    if cookie != "":
        h.set("Cookie", cookie)
    var ct = base.get("Content-Type")
    if ct != "":
        h.set("Content-Type", ct)
    return h^


def _auth_headers(token: String) raises -> HeaderMap:
    var h = HeaderMap()
    h.set("Authorization", "Bearer " + token)
    return h^


def _rm_db(db_path: String) raises:
    var f = Python.evaluate(
        "lambda p: (__import__('os').remove(p)"
        + " if __import__('os').path.exists(p) else None)"
    )
    _ = f(PythonObject(db_path))


def _between(s: String, a: String, b: String) raises -> String:
    """Return the substring of ``s`` after marker ``a`` and before the next ``b`` ("" if absent)."""
    var f = Python.evaluate(
        "lambda s, a, b: (s[s.find(a) + len(a):s.find(b, s.find(a) + len(a))]"
        + " if (a in s and b in s and s.find(b, s.find(a) + len(a)) > s.find(a) + len(a)) else '')"
    )
    return String(f(PythonObject(s), PythonObject(a), PythonObject(b)))


def _session_cookie(resp: Response) raises -> String:
    """Extract the ``nova_oauth_sid=...`` cookie pair from a Set-Cookie header."""
    var sc = resp.headers.get("Set-Cookie")
    var f = Python.evaluate(
        "lambda s: (s[s.find('nova_oauth_sid='):s.find(';', s.find('nova_oauth_sid='))]"
        + " if 'nova_oauth_sid=' in s else '')"
    )
    var pair = String(f(PythonObject(sc)))
    check(pair != "", "Set-Cookie should carry nova_oauth_sid, got: " + sc)
    return pair


# ── app / fixtures ────────────────────────────────────────────────


def demo_me(req: NovaRequest) raises -> Response:
    """Resource-server stand-in: parses the Bearer token like main.mojo."""
    var token = bearer_token(req)
    if token is None:
        return json("{\"error\":\"missing bearer token\"}", 401)
    var t = validate_access_token(token.value())
    if t is None:
        return json("{\"error\":\"invalid or expired token\"}", 401)
    var body = (
        "{\"user_id\":" + String(t.value().user_id)
        + ",\"client_id\":\"" + t.value().client_id
        + "\",\"scope\":\"" + t.value().scope + "\"}"
    )
    return json(body, 200)


def _new_app(db_path: String, issuer: String = "http://as.example.com") raises -> TestClient:
    """Fresh app over a throwaway database; a ``/me`` route is registered."""
    _rm_db(db_path)
    var app = Nova()
    mount_oauth(
        app,
        OAuthConfig(
            db_path=db_path,
            session_secret="nova-oauth-test-session-secret-0123456789abcdef",
            demo_username="admin",
            demo_password="admin",
            issuer=issuer,
        ),
    )
    app.get("/me", demo_me)
    return TestClient.from_app(app)


def _login(mut client: TestClient) raises -> String:
    """POST /oauth/login as admin/admin; return the session cookie pair."""
    var r = client.post(
        "/oauth/login",
        body=_str_to_bytes("username=admin&password=admin&next=/oauth/clients"),
        headers=_form_headers(),
    )
    check(r.status == 302, "login should 302 redirect, got " + String(r.status))
    return _session_cookie(r)


def _create_client(mut client: TestClient, cookie: String) raises -> Tuple[String, String]:
    """POST /oauth/clients; parse client_id/client_secret from the flash."""
    var form = (
        "name=demo&redirect_uris=" + REDIRECT_URI
        + "&grant_types=authorization_code,refresh_token&scopes=profile%20email"
    )
    var r = client.post(
        "/oauth/clients", body=_str_to_bytes(form), headers=_with_cookie(_form_headers(), cookie)
    )
    check(r.status == 200, "client create should 200, got " + String(r.status))
    var html = body_text(r)
    var cid = _between(html, "client_id: ", "  |  client_secret: ")
    var secret = _between(html, "client_secret: ", "  (copy now")
    check(
        cid != "" and secret != "",
        "flash should expose client_id/client_secret: " + html,
    )
    return Tuple[String, String](cid, secret)


def _authorize_get_path(cid: String, state: String) raises -> String:
    return (
        "/oauth/authorize?client_id=" + cid + "&redirect_uri=" + REDIRECT_URI
        + "&response_type=code&scope=profile&state=" + state
    )


def _approve_form(cid: String, state: String) raises -> String:
    return (
        "decision=approve&client_id=" + cid + "&redirect_uri=" + REDIRECT_URI
        + "&scope=profile&state=" + state
    )


# ── tests ─────────────────────────────────────────────────────────


def test_login_and_full_flow() raises:
    """Nine-step smoke flow: login → client → consent → code → token → /me → refresh → introspect → revoke."""
    var client = _new_app("/tmp/oauth_test_full_flow.db")
    var cookie = _login(client)

    # (2) admin page renders once the session is established
    var r = client.get("/oauth/clients", headers=_cookie_headers(cookie))
    check(r.status == 200, "clients page should 200, got " + String(r.status))
    check(body_text(r).find("OAuth clients") >= 0, "clients page title")

    # (3) create a client and read the credentials from the flash
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)

    # (4) authorize GET (logged in) → consent page
    r = client.get(_authorize_get_path(cid, "s1"), headers=_cookie_headers(cookie))
    check(r.status == 200, "authorize should render consent, got " + String(r.status))
    check(body_text(r).find("is requesting access") >= 0, "consent page copy")

    # (5) approve → 302 to redirect_uri with one-time code
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid, "s1")),
        headers=_with_cookie(_form_headers(), cookie),
    )
    check(r.status == 302, "approve should 302 redirect, got " + String(r.status))
    var loc = r.headers.get("Location")
    check(loc.find("code=") >= 0, "redirect should carry code: " + loc)
    check(loc.find("&state=s1") >= 0, "redirect should echo state: " + loc)
    var code = _between(loc, "code=", "&state=s1")
    check(code != "", "authorization code extracted: " + loc)

    # (6) exchange the code for tokens
    var token_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(token_form), headers=_form_headers())
    check(r.status == 200, "token should 200, got " + String(r.status))
    var tok = body_text(r)
    check(tok.find('"access_token"') >= 0, "token JSON has access_token")
    check(tok.find('"refresh_token"') >= 0, "token JSON has refresh_token")
    check(tok.find('"expires_in"') >= 0, "token JSON has expires_in")
    check(tok.find('"scope":"profile"') >= 0, "token JSON has scope")
    var at = _between(tok, '"access_token":"', '"')
    var rt = _between(tok, '"refresh_token":"', '"')
    check(at != "" and rt != "", "access/refresh tokens extracted")

    # (7) resource server accepts the access token
    r = client.get("/me", headers=_auth_headers(at))
    check(r.status == 200, "/me should 200, got " + String(r.status))
    var me = body_text(r)
    check(me.find('"user_id"') >= 0, "/me returns user_id")
    check(me.find('"client_id":"' + cid + '"') >= 0, "/me returns client_id")

    # (8) refresh token rotates
    var refresh_form = (
        "grant_type=refresh_token&refresh_token=" + rt
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(refresh_form), headers=_form_headers())
    check(r.status == 200, "refresh should 200, got " + String(r.status))
    tok = body_text(r)
    var at2 = _between(tok, '"access_token":"', '"')
    check(at2 != "" and at2 != at, "refresh issues a fresh access token")

    # (9) introspect the fresh token
    var int_form = "token=" + at2 + "&client_id=" + cid + "&client_secret=" + secret
    r = client.post("/oauth/introspect", body=_str_to_bytes(int_form), headers=_form_headers())
    check(r.status == 200, "introspect should 200, got " + String(r.status))
    var int_body = body_text(r)
    check(int_body.find('"active": true') >= 0, "introspect active:true: " + int_body)

    # revoke → introspect now reports inactive
    r = client.post(
        "/oauth/revoke",
        body=_str_to_bytes("token=" + at2 + "&client_id=" + cid + "&client_secret=" + secret),
        headers=_form_headers(),
    )
    check(r.status == 200, "revoke should 200, got " + String(r.status))
    r = client.post("/oauth/introspect", body=_str_to_bytes(int_form), headers=_form_headers())
    check(
        body_text(r).find('"active": false') >= 0,
        "introspect inactive after revoke",
    )


def test_wrong_password_rejected() raises:
    var client = _new_app("/tmp/oauth_test_wrong_pwd.db")
    var r = client.post(
        "/oauth/login",
        body=_str_to_bytes("username=admin&password=nope&next=/oauth/clients"),
        headers=_form_headers(),
    )
    check(r.status == 200, "bad login should re-render page, got " + String(r.status))
    check(
        body_text(r).find("Invalid username or password") >= 0,
        "bad login should show the error copy",
    )
    check(r.headers.get("Set-Cookie") == "", "bad login must not set a session cookie")


def test_authorize_requires_login() raises:
    var client = _new_app("/tmp/oauth_test_requires_login.db")
    var cookie = _login(client)
    var cid: String
    var _: String
    (cid, _) = _create_client(client, cookie)

    # no session cookie → redirect to login with the authorize URL preserved as next
    # 匿名请求:先清空 cookie jar —— 5.0.0 的 TestClient 会把上一次
    # 响应的 Set-Cookie 自动注入,否则这里并不匿名。
    client.clear_cookies()
    var r = client.get(_authorize_get_path(cid, "s2"))
    check(r.status == 302, "unauth authorize should redirect, got " + String(r.status))
    var loc = r.headers.get("Location")
    check(loc.find("/oauth/login?next=") >= 0, "redirect to login with next: " + loc)


def test_unknown_client_error_page() raises:
    var client = _new_app("/tmp/oauth_test_unknown_client.db")
    var cookie = _login(client)
    var r = client.get(
        "/oauth/authorize?client_id=deadbeef&redirect_uri=" + REDIRECT_URI
        + "&response_type=code&scope=profile&state=s3",
        headers=_cookie_headers(cookie),
    )
    check(r.status == 200, "unknown client shows error page, got " + String(r.status))
    check(body_text(r).find("unknown client_id") >= 0, "unknown client_id copy")


def test_code_replay_rejected() raises:
    var client = _new_app("/tmp/oauth_test_code_replay.db")
    var cookie = _login(client)
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)

    var r = client.get(_authorize_get_path(cid, "s4"), headers=_cookie_headers(cookie))
    check(r.status == 200, "consent page")
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid, "s4")),
        headers=_with_cookie(_form_headers(), cookie),
    )
    var code = _between(r.headers.get("Location"), "code=", "&state=s4")
    check(code != "", "code extracted")

    var token_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(token_form), headers=_form_headers())
    check(r.status == 200, "first use of code should 200")

    r = client.post("/oauth/token", body=_str_to_bytes(token_form), headers=_form_headers())
    check(r.status == 400, "code replay should 400, got " + String(r.status))
    var err = body_text(r)
    check(err.find("already used") >= 0, "replay error copy: " + err)


def test_refresh_rotation() raises:
    var client = _new_app("/tmp/oauth_test_refresh_rotation.db")
    var cookie = _login(client)
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)

    var r = client.get(_authorize_get_path(cid, "s5"), headers=_cookie_headers(cookie))
    check(r.status == 200, "consent page")
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid, "s5")),
        headers=_with_cookie(_form_headers(), cookie),
    )
    var code = _between(r.headers.get("Location"), "code=", "&state=s5")

    var token_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(token_form), headers=_form_headers())
    var rt = _between(body_text(r), '"refresh_token":"', '"')
    check(rt != "", "refresh token extracted")

    var refresh_form = (
        "grant_type=refresh_token&refresh_token=" + rt
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(refresh_form), headers=_form_headers())
    check(r.status == 200, "first refresh should 200, got " + String(r.status))

    r = client.post("/oauth/token", body=_str_to_bytes(refresh_form), headers=_form_headers())
    check(r.status == 400, "reused refresh token should 400, got " + String(r.status))
    check(body_text(r).find("refresh token revoked") >= 0, "rotation error copy")


def test_missing_client_auth() raises:
    var client = _new_app("/tmp/oauth_test_missing_auth.db")
    var r = client.post(
        "/oauth/token",
        body=_str_to_bytes(
            "grant_type=authorization_code&code=abc&redirect_uri=" + REDIRECT_URI
        ),
        headers=_form_headers(),
    )
    check(r.status == 401, "missing client auth should 401, got " + String(r.status))
    var err = body_text(r)
    check(err.find("invalid_client") >= 0, "invalid_client error: " + err)


def test_client_credentials_grant() raises:
    var client = _new_app("/tmp/oauth_test_cc.db")
    var cookie = _login(client)
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)

    var form = (
        "grant_type=client_credentials&client_id=" + cid
        + "&client_secret=" + secret + "&scope=profile"
    )
    var r = client.post("/oauth/token", body=_str_to_bytes(form), headers=_form_headers())
    check(r.status == 200, "client_credentials should 200, got " + String(r.status))
    var tok = body_text(r)
    check(_between(tok, '"access_token":"', '"') != "", "cc access token")
    check(tok.find('"refresh_token":""') >= 0, "cc grant has no refresh token")


def test_pkce_flow() raises:
    var client = _new_app("/tmp/oauth_test_pkce.db")
    var cookie = _login(client)

    var verifier = "test-pkce-verifier-0123456789abcdefghijklmnopqrstuvwxyz"
    var challenge = pkce_challenge(verifier)
    check(challenge != "", "pkce challenge generated")

    # happy path: correct code_verifier
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)
    var auth_path = (
        _authorize_get_path(cid, "p1") + "&code_challenge=" + challenge
        + "&code_challenge_method=S256"
    )
    var r = client.get(auth_path, headers=_cookie_headers(cookie))
    check(r.status == 200, "consent page (pkce)")
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid, "p1") + "&code_challenge=" + challenge
            + "&code_challenge_method=S256"),
        headers=_with_cookie(_form_headers(), cookie),
    )
    var code = _between(r.headers.get("Location"), "code=", "&state=p1")
    check(code != "", "pkce code extracted")

    var ok_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid + "&client_secret=" + secret
        + "&code_verifier=" + verifier
    )
    r = client.post("/oauth/token", body=_str_to_bytes(ok_form), headers=_form_headers())
    check(r.status == 200, "valid code_verifier should 200, got " + String(r.status))

    # failure path: a second client issued a challenge but the verifier is missing
    var cid2: String
    var secret2: String
    (cid2, secret2) = _create_client(client, cookie)
    auth_path = (
        _authorize_get_path(cid2, "p2") + "&code_challenge=" + challenge
        + "&code_challenge_method=S256"
    )
    r = client.get(auth_path, headers=_cookie_headers(cookie))
    check(r.status == 200, "consent page (pkce fail)")
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid2, "p2") + "&code_challenge=" + challenge
            + "&code_challenge_method=S256"),
        headers=_with_cookie(_form_headers(), cookie),
    )
    code = _between(r.headers.get("Location"), "code=", "&state=p2")
    check(code != "", "pkce fail code extracted")

    var bad_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid2 + "&client_secret=" + secret2
    )
    r = client.post("/oauth/token", body=_str_to_bytes(bad_form), headers=_form_headers())
    check(r.status == 400, "missing verifier should 400, got " + String(r.status))
    check(body_text(r).find("PKCE verification failed") >= 0, "PKCE failure copy")


def test_oidc_userinfo_and_discovery() raises:
    """OIDC: discovery document, standard /userinfo claims, and the
    invalid-token failure paths (missing / forged / revoked / client-only)."""
    var client = _new_app("/tmp/oauth_test_oidc.db")
    var cookie = _login(client)
    var cid: String
    var secret: String
    (cid, secret) = _create_client(client, cookie)

    # discovery document advertises the whole surface from one URL
    # 匿名请求:先清空 cookie jar —— 5.0.0 的 TestClient 会把上一次
    # 响应的 Set-Cookie 自动注入,否则这里并不匿名。
    client.clear_cookies()
    var r = client.get("/oauth/.well-known/openid-configuration")
    check(r.status == 200, "discovery should 200, got " + String(r.status))
    var doc = body_text(r)
    check(doc.find('"issuer":"http://as.example.com"') >= 0, "discovery issuer: " + doc)
    check(
        doc.find('"authorization_endpoint":"http://as.example.com/oauth/authorize"') >= 0,
        "discovery authorization_endpoint",
    )
    check(
        doc.find('"token_endpoint":"http://as.example.com/oauth/token"') >= 0,
        "discovery token_endpoint",
    )
    check(
        doc.find('"userinfo_endpoint":"http://as.example.com/oauth/userinfo"') >= 0,
        "discovery userinfo_endpoint",
    )
    check(
        doc.find('"grant_types_supported":["authorization_code","refresh_token","client_credentials"]')
            >= 0,
        "discovery grant_types_supported",
    )
    check(doc.find('"code_challenge_methods_supported":["S256"]') >= 0, "discovery pkce")

    # userinfo with a valid user-bound token returns OIDC claims
    r = client.get(_authorize_get_path(cid, "o1"), headers=_cookie_headers(cookie))
    check(r.status == 200, "consent page (oidc)")
    r = client.post(
        "/oauth/authorize",
        body=_str_to_bytes(_approve_form(cid, "o1")),
        headers=_with_cookie(_form_headers(), cookie),
    )
    var code = _between(r.headers.get("Location"), "code=", "&state=o1")
    check(code != "", "oidc code extracted")
    var token_form = (
        "grant_type=authorization_code&code=" + code + "&redirect_uri=" + REDIRECT_URI
        + "&client_id=" + cid + "&client_secret=" + secret
    )
    r = client.post("/oauth/token", body=_str_to_bytes(token_form), headers=_form_headers())
    check(r.status == 200, "oidc token should 200, got " + String(r.status))
    var at = _between(body_text(r), '"access_token":"', '"')
    check(at != "", "oidc access token extracted")

    r = client.get("/oauth/userinfo", headers=_auth_headers(at))
    check(r.status == 200, "userinfo should 200, got " + String(r.status))
    var ui = body_text(r)
    check(ui.find('"sub":"1"') >= 0, "userinfo sub is the user id: " + ui)
    check(ui.find('"preferred_username":"admin"') >= 0, "userinfo preferred_username: " + ui)

    # missing token → 401 invalid_token
    r = client.get("/oauth/userinfo", headers=HeaderMap())
    check(r.status == 401, "userinfo without token should 401, got " + String(r.status))
    check(body_text(r).find("invalid_token") >= 0, "userinfo missing-token error")

    # forged token → 401
    r = client.get("/oauth/userinfo", headers=_auth_headers("forged-token-123"))
    check(r.status == 401, "userinfo with forged token should 401, got " + String(r.status))

    # revoked token → 401
    r = client.post(
        "/oauth/revoke",
        body=_str_to_bytes("token=" + at + "&client_id=" + cid + "&client_secret=" + secret),
        headers=_form_headers(),
    )
    check(r.status == 200, "revoke should 200")
    r = client.get("/oauth/userinfo", headers=_auth_headers(at))
    check(r.status == 401, "userinfo with revoked token should 401, got " + String(r.status))

    # client-credentials token carries no user → 401
    var cc_form = (
        "grant_type=client_credentials&client_id=" + cid
        + "&client_secret=" + secret + "&scope=profile"
    )
    r = client.post("/oauth/token", body=_str_to_bytes(cc_form), headers=_form_headers())
    check(r.status == 200, "cc token should 200")
    var cc_at = _between(body_text(r), '"access_token":"', '"')
    r = client.get("/oauth/userinfo", headers=_auth_headers(cc_at))
    check(r.status == 401, "userinfo with cc token should 401, got " + String(r.status))


# ── runner ────────────────────────────────────────────────────────


def main() raises:
    print("")
    print("nova_oauth TestClient suite (tests/test_oauth.mojo)")
    var tests = List[String]()
    tests.append("login_and_full_flow")
    tests.append("wrong_password_rejected")
    tests.append("authorize_requires_login")
    tests.append("unknown_client_error_page")
    tests.append("code_replay_rejected")
    tests.append("refresh_rotation")
    tests.append("missing_client_auth")
    tests.append("client_credentials_grant")
    tests.append("pkce_flow")
    tests.append("oidc_userinfo_and_discovery")
    var passed = 0
    var failed = 0
    for name in tests:
        try:
            if name == "login_and_full_flow":
                test_login_and_full_flow()
            elif name == "wrong_password_rejected":
                test_wrong_password_rejected()
            elif name == "authorize_requires_login":
                test_authorize_requires_login()
            elif name == "unknown_client_error_page":
                test_unknown_client_error_page()
            elif name == "code_replay_rejected":
                test_code_replay_rejected()
            elif name == "refresh_rotation":
                test_refresh_rotation()
            elif name == "missing_client_auth":
                test_missing_client_auth()
            elif name == "client_credentials_grant":
                test_client_credentials_grant()
            elif name == "pkce_flow":
                test_pkce_flow()
            elif name == "oidc_userinfo_and_discovery":
                test_oidc_userinfo_and_discovery()
            else:
                check(False, "unknown test: " + name)
            print("  PASS " + name)
            passed += 1
        except e:
            print("  FAIL " + name + ": " + String(e))
            failed += 1
    print("")
    print(String(passed) + "/" + String(passed + failed) + " tests passed")
    if failed > 0:
        check(False, String(failed) + " test(s) failed")

