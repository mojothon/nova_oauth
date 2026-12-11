"""The ``authorize`` endpoint (RFC 6749 section 4.1.1).

GET renders the consent decision (or short-circuits to a redirect with
``code`` when the user already granted the same scope set).  POST
consumes the consent form decision and issues a one-time authorization
code back to the client's registered redirect URI.  PKCE challenges
(RFC 7636) are stored with the code and enforced at the token endpoint.
"""

from std.collections import Optional
from std.python import Python, PythonObject

from nova.core.request import NovaRequest
from nova.http.responses import Response, html, redirect

from nova_oauth.auth import (
    current_user_id,
    find_client,
    find_consent,
    redirect_allowed,
    require_login,
    scope_subset,
)
from nova_oauth.models import OAuthCode, OAuthConsent
from nova_oauth.store import cfg_int, cfg_str, now, session
from nova_oauth.tokens import new_random
from nova_oauth.ui import escape_html, render_consent


def _unquote(s: String) raises -> String:
    """Percent-decode a query value.

    The nova framework's ``req.query()`` returns the raw percent-encoded
    value (``_parse_query`` does not decode); real OAuth clients always
    encode ``redirect_uri`` etc., so the server must decode before
    matching.  No-op for plain strings.
    """
    var parse = Python.import_module("urllib.parse")
    return String(parse.unquote(PythonObject(s)))


def _error_page(err: String, desc: String) raises -> Response:
    var body = String(
        "<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        "<title>OAuth error</title>"
        "<style>:root{--blue:#1a73e8;--bg:#f0f4f9;--text:#202124;--muted:#5f6368;"
        "--border:#dadce0;--danger:#c5221f;--danger-bg:#fce8e6}"
        "*{box-sizing:border-box;margin:0;padding:0}"
        "body{font-family:'Google Sans','Segoe UI',Roboto,Helvetica,Arial,sans-serif;"
        "background:var(--bg);color:var(--text);min-height:100vh}"
        ".shell{max-width:460px;margin:0 auto;padding:80px 16px}"
        ".card{background:#fff;border:1px solid var(--border);border-radius:8px;"
        "box-shadow:0 1px 3px rgba(60,64,67,.12);padding:40px}"
        ".code{font-size:20px;font-weight:600;color:var(--danger);margin-bottom:8px}"
        ".desc{color:var(--muted);font-size:14px;line-height:1.6}"
        ".back{display:inline-block;margin-top:24px;color:var(--blue);"
        "font-size:14px;font-weight:500}"
        ".back:hover{text-decoration:underline}</style></head><body>"
        "<div class=\"shell\"><div class=\"card\">"
        "<div class=\"code\">" + escape_html(err) + "</div>"
        "<div class=\"desc\">" + escape_html(desc) + "</div>"
        "<a class=\"back\" href=\"/\">&larr; Back</a>"
        "</div></div></body></html>"
    )
    return html(body)


def _auth_redirect(redirect_uri: String, code: String, state: String) raises -> String:
    var sep = "?"
    if redirect_uri.find("?") >= 0:
        sep = "&"
    var out = redirect_uri + sep + "code=" + code
    if state != "":
        out += "&state=" + state
    return out


def _error_redirect(redirect_uri: String, err: String, state: String) raises -> Response:
    var sep = "?"
    if redirect_uri.find("?") >= 0:
        sep = "&"
    var url = redirect_uri + sep + "error=" + err
    if state != "":
        url += "&state=" + state
    return redirect(url)


def _rebuild_next(
    prefix: String,
    client_id: String,
    redirect_uri: String,
    scope: String,
    state: String,
    code_challenge: String,
    code_challenge_method: String,
) raises -> String:
    # 出口编码:参数在入口已 percent-decode,拼进 ``next`` 必须重新编码,
    # 否则值内的 ``&``(如 redirect_uri 查询串)会截断外层 query 解析,
    # 导致 login 后的二次 authorize 丢失参数。
    var params = Python.dict()
    _ = params.__setitem__("client_id", value=PythonObject(client_id))
    _ = params.__setitem__("redirect_uri", value=PythonObject(redirect_uri))
    _ = params.__setitem__("response_type", value=PythonObject("code"))
    if scope != "":
        _ = params.__setitem__("scope", value=PythonObject(scope))
    if state != "":
        _ = params.__setitem__("state", value=PythonObject(state))
    if code_challenge != "":
        _ = params.__setitem__("code_challenge", value=PythonObject(code_challenge))
        if code_challenge_method != "":
            _ = params.__setitem__(
                "code_challenge_method", value=PythonObject(code_challenge_method)
            )
    var parse = Python.import_module("urllib.parse")
    return prefix + "/authorize?" + String(parse.urlencode(params))


def _issue_code(
    client_id: String,
    user_id: Int,
    redirect_uri: String,
    scope: String,
    challenge: String,
    method: String,
) raises -> String:
    var code = new_random(32)
    var c = OAuthCode()
    c.code = code
    c.client_id = client_id
    c.user_id = user_id
    c.redirect_uri = redirect_uri
    c.scope = scope
    c.code_challenge = challenge
    c.code_challenge_method = method
    c.expires_at = now() + cfg_int("code_ttl")
    c.used = 0
    var s = session()
    _ = s.add[OAuthCode](c)
    return code


def _merge_scopes(a: String, b: String) raises -> String:
    var seen = List[String]()
    for p in a.split(" "):
        var sp = String(p)
        if sp != "":
            seen.append(sp)
    var out = a
    for s in b.split(" "):
        var ss = String(s)
        if ss == "":
            continue
        var dup = False
        for x in seen:
            if x == ss:
                dup = True
                break
        if not dup:
            if out != "":
                out += " "
            out += ss
            seen.append(ss)
    return out


def _upsert_consent(client_id: String, user_id: Int, scope: String) raises:
    var existing = find_consent(client_id, user_id)
    var s = session()
    if existing is not None:
        # UPDATE in place — Session.save inserts a new row, which would
        # leave the stale consent as the row find_consent returns first.
        var q = s.query[OAuthConsent]()
        q.filter_eq("client_id", client_id)
        q.filter_eq("user_id", user_id)
        var merged = _merge_scopes(existing.value().scopes, scope)
        var data = Python.dict()
        _ = data.__setitem__("scopes", value=PythonObject(merged))
        _ = data.__setitem__("granted_at", value=Python.int(now()))
        _ = q.update(data)
    else:
        var c = OAuthConsent()
        c.client_id = client_id
        c.user_id = user_id
        c.scopes = scope
        c.granted_at = now()
        _ = s.add[OAuthConsent](c)


def authorize_get(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    # req.query() 不做 percent-decode(框架限制),这里统一解码。
    var client_id = _unquote(req.query("client_id"))
    var redirect_uri = _unquote(req.query("redirect_uri"))
    var response_type = _unquote(req.query("response_type"))
    var scope = _unquote(req.query("scope"))
    var state = _unquote(req.query("state"))
    var code_challenge = _unquote(req.query("code_challenge"))
    var code_challenge_method = _unquote(req.query("code_challenge_method"))

    if client_id == "":
        return _error_page("invalid_request", "missing client_id")
    var client = find_client(client_id)
    if client is None:
        return _error_page("invalid_client", "unknown client_id")
    if response_type != "code":
        return _error_redirect(redirect_uri, "unsupported_response_type", state)
    if redirect_uri == "" or not redirect_allowed(client.value(), redirect_uri):
        return _error_page("invalid_request", "redirect_uri is not allowed for this client")

    var uid = current_user_id(req)
    if uid is None:
        var next_url = _rebuild_next(
            prefix, client_id, redirect_uri, scope, state, code_challenge, code_challenge_method
        )
        return redirect(prefix + "/login?next=" + next_url)

    var user_id = uid.value()
    var consent = find_consent(client_id, user_id)
    if consent is not None and scope_subset(consent.value().scopes, scope):
        var code = _issue_code(
            client_id, user_id, redirect_uri, scope, code_challenge, code_challenge_method
        )
        return redirect(_auth_redirect(redirect_uri, code, state))

    return render_consent(
        prefix,
        client.value().name,
        client_id,
        redirect_uri,
        scope,
        state,
        code_challenge,
        code_challenge_method,
    )


def authorize_post(req: NovaRequest) raises -> Response:
    var f = req.form()
    var decision = f.get("decision")
    # flare form 解析已做 WHATWG percent-decode;_unquote 仅作幂等防御。
    var client_id = _unquote(f.get("client_id"))
    var redirect_uri = _unquote(f.get("redirect_uri"))
    var scope = _unquote(f.get("scope"))
    var state = _unquote(f.get("state"))
    var code_challenge = _unquote(f.get("code_challenge"))
    var code_challenge_method = _unquote(f.get("code_challenge_method"))
    var user_id = require_login(req)

    if decision == "approve":
        var code = _issue_code(
            client_id, user_id, redirect_uri, scope, code_challenge, code_challenge_method
        )
        _upsert_consent(client_id, user_id, scope)
        return redirect(_auth_redirect(redirect_uri, code, state))

    return _error_redirect(redirect_uri, "access_denied", state)
