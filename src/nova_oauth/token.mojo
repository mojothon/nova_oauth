"""The ``token`` endpoint (RFC 6749 section 4.1.3).

Supports ``authorization_code`` (with optional PKCE), ``refresh_token``
(rotation) and ``client_credentials`` grants.  Clients authenticate via
HTTP Basic or form parameters.  All errors follow the
``{"error", "error_description"}`` JSON shape with the right HTTP code.
"""

from std.collections import Optional
from std.python import Python, PythonObject

from nova.core.request import NovaRequest
from nova.http.form import FormData
from nova.http.responses import Response, json

from nova_oauth.auth import find_client, find_code, find_refresh, mark_code_used, revoke_refresh_token
from nova_oauth.models import OAuthClient, OAuthRefresh, OAuthToken
from nova_oauth.store import cfg_int, now, session
from nova_oauth.tokens import new_random, pkce_verify, verify_secret


def _err(code: Int, err: String, desc: String) raises -> Response:
    var body = "{\"error\":\"" + err + "\",\"error_description\":\"" + desc + "\"}"
    return json(body, code)


def _token_json(access: String, ttl: Int, refresh: String, scope: String) raises -> Response:
    var body = (
        "{\"access_token\":\"" + access + "\",\"token_type\":\"Bearer\",\"expires_in\":"
        + String(ttl)
        + ",\"refresh_token\":\"" + refresh + "\",\"scope\":\"" + scope + "\"}"
    )
    return json(body, 200)


def _client_auth(req: NovaRequest, f: FormData) raises -> Optional[OAuthClient]:
    """Resolve and authenticate the requesting client."""
    var client_id = ""
    var secret = ""
    var auth = req.header("Authorization")
    if auth.startswith("Basic "):
        var py = Python.import_module("base64")
        var decoded = String(py.b64decode(auth[byte=6:]).decode("utf-8"))
        var parts = decoded.split(":")
        if len(parts) >= 2:
            client_id = String(parts[0])
            secret = String(parts[1])
    if client_id == "":
        client_id = f.get("client_id")
        secret = f.get("client_secret")
    if client_id == "":
        return None
    var client = find_client(client_id)
    if client is None:
        return None
    var stored = client.value().client_secret_hash
    if cfg_int("client_secret_required") == 1:
        if not verify_secret(secret, stored):
            return None
    else:
        if secret != "" and not verify_secret(secret, stored):
            return None
    return client^


def _insert_token(token: String, client_id: String, user_id: Int, scope: String, ttl: Int) raises:
    var t = OAuthToken()
    t.token = token
    t.client_id = client_id
    t.user_id = user_id
    t.scope = scope
    t.token_type = "Bearer"
    t.expires_at = now() + ttl
    t.revoked = 0
    var s = session()
    _ = s.add[OAuthToken](t)


def _insert_refresh(token: String, client_id: String, user_id: Int, scope: String, ttl: Int) raises:
    var r = OAuthRefresh()
    r.token = token
    r.client_id = client_id
    r.user_id = user_id
    r.scope = scope
    r.expires_at = now() + ttl
    r.revoked = 0
    var s = session()
    _ = s.add[OAuthRefresh](r)


def _grant_code(req: NovaRequest, f: FormData) raises -> Response:
    var client_opt = _client_auth(req, f)
    if client_opt is None:
        return _err(401, "invalid_client", "client authentication failed")
    var client = client_opt.value()

    var code = f.get("code")
    var redirect_uri = f.get("redirect_uri")
    var code_verifier = f.get("code_verifier")
    if code == "":
        return _err(400, "invalid_request", "missing code")
    var rec = find_code(code)
    if rec is None:
        return _err(400, "invalid_grant", "unknown authorization code")
    var c = rec.value()
    if c.used == 1:
        return _err(400, "invalid_grant", "authorization code already used")
    if c.expires_at < now():
        return _err(400, "invalid_grant", "authorization code expired")
    if c.client_id != client.client_id:
        return _err(400, "invalid_grant", "code was issued to another client")
    if redirect_uri != "" and c.redirect_uri != redirect_uri:
        return _err(400, "invalid_grant", "redirect_uri does not match")
    if c.code_challenge != "" and not pkce_verify(code_verifier, c.code_challenge, c.code_challenge_method):
        return _err(400, "invalid_grant", "PKCE verification failed")

    mark_code_used(c.id)
    var access = new_random(32)
    var refresh = new_random(32)
    var ttl = cfg_int("token_ttl")
    var refresh_ttl = cfg_int("refresh_ttl")
    _insert_token(access, client.client_id, c.user_id, c.scope, ttl)
    _insert_refresh(refresh, client.client_id, c.user_id, c.scope, refresh_ttl)
    return _token_json(access, ttl, refresh, c.scope)


def _grant_refresh(req: NovaRequest, f: FormData) raises -> Response:
    var client_opt = _client_auth(req, f)
    if client_opt is None:
        return _err(401, "invalid_client", "client authentication failed")
    var client = client_opt.value()

    var rt = f.get("refresh_token")
    if rt == "":
        return _err(400, "invalid_request", "missing refresh_token")
    var rec = find_refresh(rt)
    if rec is None:
        return _err(400, "invalid_grant", "unknown refresh token")
    var r = rec.value()
    if r.revoked == 1:
        return _err(400, "invalid_grant", "refresh token revoked")
    if r.expires_at < now():
        return _err(400, "invalid_grant", "refresh token expired")
    if r.client_id != client.client_id:
        return _err(400, "invalid_grant", "refresh token belongs to another client")

    revoke_refresh_token(rt)
    var access = new_random(32)
    var refresh = new_random(32)
    var ttl = cfg_int("token_ttl")
    var refresh_ttl = cfg_int("refresh_ttl")
    _insert_token(access, client.client_id, r.user_id, r.scope, ttl)
    _insert_refresh(refresh, client.client_id, r.user_id, r.scope, refresh_ttl)
    return _token_json(access, ttl, refresh, r.scope)


def _grant_cc(req: NovaRequest, f: FormData) raises -> Response:
    var client_opt = _client_auth(req, f)
    if client_opt is None:
        return _err(401, "invalid_client", "client authentication failed")
    var client = client_opt.value()

    var scope = f.get("scope")
    var access = new_random(32)
    var ttl = cfg_int("token_ttl")
    _insert_token(access, client.client_id, 0, scope, ttl)
    return _token_json(access, ttl, "", scope)


def token_endpoint(req: NovaRequest) raises -> Response:
    var f = req.form()
    var grant_type = f.get("grant_type")
    if grant_type == "authorization_code":
        return _grant_code(req, f)
    if grant_type == "refresh_token":
        return _grant_refresh(req, f)
    if grant_type == "client_credentials":
        return _grant_cc(req, f)
    return _err(
        400,
        "unsupported_grant_type",
        "grant_type must be authorization_code, refresh_token or client_credentials",
    )
