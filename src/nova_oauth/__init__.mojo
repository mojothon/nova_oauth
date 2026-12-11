"""nova_oauth — an OAuth 2.0 authorization server for Nova.

Drop-in mount::

    from nova import Nova
    from nova_oauth import OAuthConfig, mount_oauth

    var app = Nova()
    mount_oauth(
        app,
        OAuthConfig(
            db_path="oauth.db",
            session_secret="change-me-32-bytes-min",
        ),
    )

Serves, under the configured ``prefix`` (default ``/oauth``):

* ``GET/POST /oauth/authorize`` — the authorization endpoint (code flow,
  optional PKCE, consent page for first-time grants)
* ``POST /oauth/token`` — ``authorization_code`` / ``refresh_token`` /
  ``client_credentials`` grants
* ``POST /oauth/introspect`` (RFC 7662) and ``POST /oauth/revoke``
  (RFC 7009)
* ``GET/POST /oauth/login`` + ``GET /oauth/logout`` — built-in demo
  login against ``oauth_users``
* ``GET/POST /oauth/clients`` — client management (list / create with
  one-time secret / delete)

Resource servers protect routes with ``bearer_token`` +
``validate_access_token`` (see ``nova_oauth.auth``).
"""

from nova import Nova

from nova_oauth.admin import client_delete, clients_get, clients_post
from nova_oauth.authorize import authorize_get, authorize_post
from nova_oauth.config import OAuthConfig
from nova_oauth.introspect import introspect_endpoint, revoke_endpoint
from nova_oauth.login import login_get, login_post, logout_get
from nova_oauth.store import oauth_store_init
from nova_oauth.token import token_endpoint
from nova_oauth.userinfo import discovery_endpoint, userinfo_endpoint
from nova_oauth.version import __version__

from nova.session import mount_session


def mount_oauth(mut app: Nova, config: OAuthConfig) raises:
    """Register the full OAuth surface on ``app`` and initialise storage."""
    if config.session_secret == "":
        raise Error("OAuthConfig.session_secret must be set to a strong secret")
    oauth_store_init(config)
    _ = mount_session(
        app,
        cookie_name="nova_oauth_sid",
        secret=config.session_secret,
        max_age=604800,
        secure=config.cookie_secure == 1,
        http_only=True,
        same_site="Lax",
    )
    var p = config.prefix
    app.get(p + "/login", login_get)
    app.post(p + "/login", login_post)
    app.get(p + "/logout", logout_get)
    app.get(p + "/authorize", authorize_get)
    app.post(p + "/authorize", authorize_post)
    app.post(p + "/token", token_endpoint)
    app.post(p + "/introspect", introspect_endpoint)
    app.post(p + "/revoke", revoke_endpoint)
    app.get(p + "/clients", clients_get)
    app.post(p + "/clients", clients_post)
    app.post(p + "/clients/{id}/delete", client_delete)
    app.get(p + "/userinfo", userinfo_endpoint)
    app.get(p + "/.well-known/openid-configuration", discovery_endpoint)
