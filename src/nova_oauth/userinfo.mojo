"""OIDC endpoints: ``userinfo`` (OpenID Connect Core 1.0, §5.3) and
``.well-known/openid-configuration`` (OpenID Connect Discovery 1.0).

The UserInfo endpoint lets a client fetch identity claims about the
user who authorized the access token.  ``sub`` is always returned;
``preferred_username`` is added when the token carries the ``profile``
scope.  The discovery document advertises the authorization, token,
userinfo, introspection and revocation endpoints, so a client can
bootstrap the whole surface from a single well-known URL.
"""

from nova.core.request import NovaRequest
from nova.http.responses import Response, json

from nova_oauth.auth import (
    bearer_token,
    find_user_by_id,
    scope_subset,
    validate_access_token,
)
from nova_oauth.store import cfg_str


def userinfo_endpoint(req: NovaRequest) raises -> Response:
    """OIDC UserInfo — ``GET <prefix>/userinfo`` with ``Authorization:
    Bearer <access_token>``.  Returns standard claims when the token is
    valid and belongs to a user; ``invalid_token`` otherwise."""
    var tok = bearer_token(req)
    if tok is None:
        return json("{\"error\": \"invalid_token\"}", 401)
    var t = validate_access_token(tok.value())
    if t is None:
        return json("{\"error\": \"invalid_token\"}", 401)
    var rec = find_user_by_id(t.value().user_id)
    if rec is None:
        return json("{\"error\": \"invalid_token\"}", 401)
    var user = rec.value()
    var body = "{\"sub\":\"" + String(t.value().user_id) + "\""
    if scope_subset(t.value().scope, "profile"):
        body += ",\"preferred_username\":\"" + user.username + "\""
    body += "}"
    return json(body, 200)


def discovery_endpoint(req: NovaRequest) raises -> Response:
    """OIDC Discovery — ``GET <prefix>/.well-known/openid-configuration``.
    The issuer comes from ``OAuthConfig.issuer`` when set, otherwise it
    is derived from the request ``Host`` header (``http://<host>``)."""
    var p = cfg_str("prefix")
    var iss = cfg_str("issuer")
    if iss == "":
        var host = req.header("Host")
        if host == "":
            return json("{\"error\": \"issuer not configured\"}", 500)
        iss = "http://" + host
    var body = (
        "{\"issuer\":\"" + iss
        + "\",\"authorization_endpoint\":\"" + iss + p + "/authorize"
        + "\",\"token_endpoint\":\"" + iss + p + "/token"
        + "\",\"userinfo_endpoint\":\"" + iss + p + "/userinfo"
        + "\",\"introspection_endpoint\":\"" + iss + p + "/introspect"
        + "\",\"revocation_endpoint\":\"" + iss + p + "/revoke"
        + "\",\"response_types_supported\":[\"code\"]"
        + ",\"grant_types_supported\":[\"authorization_code\",\"refresh_token\",\"client_credentials\"]"
        + ",\"subject_types_supported\":[\"public\"]"
        + ",\"scopes_supported\":[\"profile\",\"email\"]"
        + ",\"token_endpoint_auth_methods_supported\":[\"client_secret_post\"]"
        + ",\"code_challenge_methods_supported\":[\"S256\"]}"
    )
    return json(body, 200)
