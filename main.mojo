"""Demo OAuth 2.0 server for nova_oauth.

Run with ``pixi run smoke`` (or ``mojo build main.mojo -o oauth_demo``
then ``./oauth_demo``), open http://127.0.0.1:8080/oauth/clients ,
log in as the demo user, create a client, then exercise the flow:

1. ``GET /oauth/authorize?client_id=...&redirect_uri=http://127.0.0.1:8080/cb&response_type=code&scope=profile``
2. ``POST /oauth/token`` with ``grant_type=authorization_code``
3. ``GET /oauth/userinfo`` with ``Authorization: Bearer <access_token>``
   (OIDC claims; the legacy ``/me`` stays available for compatibility)

OIDC clients should start from the discovery document — it is served
at both the library path ``/oauth/.well-known/openid-configuration``
and the standard host-level ``/.well-known/openid-configuration``.
"""

from nova import Nova
from nova.core.request import NovaRequest
from nova.http.responses import Response, json
from nova.http.responses import redirect

from nova_oauth import OAuthConfig, mount_oauth
from nova_oauth.auth import bearer_token, validate_access_token
from nova_oauth.userinfo import discovery_endpoint


def demo_me(req: NovaRequest) raises -> Response:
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


def redirect_root(req: NovaRequest) raises -> Response:
    return redirect("/oauth/clients")


def main() raises:
    var app = Nova()
    mount_oauth(
        app,
        OAuthConfig(
            db_path="oauth.db",
            session_secret="demo-secret-key-change-me-in-production",
            demo_username="admin",
            demo_password="admin",
            issuer="http://127.0.0.1:8080",
        ),
    )
    app.get("/me", demo_me)
    app.get("/cb", demo_me)
    app.get("/.well-known/openid-configuration", discovery_endpoint)
    app.get("/", redirect_root)
    app.run("127.0.0.1", 8080)
    