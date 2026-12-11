"""OAuth server configuration.

``OAuthConfig`` carries every tunable for the authorization server:
SQLite database location, session signing secret, token/code/refresh
TTLs, URL prefix, cookie flags and the bootstrap demo user.  TTLs are
in seconds.  ``prefix`` is the URL path the whole ``/oauth`` surface is
mounted under.

``issuer`` is the OIDC issuer URL advertised by
``GET <prefix>/.well-known/openid-configuration`` (OpenID Connect
Discovery 1.0).  When empty the discovery document derives it from the
request's ``Host`` header as ``http://<host>`` — correct for a plain
HTTP deployment, but behind a TLS reverse proxy you should set it
explicitly (e.g. ``https://idp.example.com``).
"""

struct OAuthConfig:
    var db_path: String
    var session_secret: String
    var token_ttl: Int
    var code_ttl: Int
    var refresh_ttl: Int
    var prefix: String
    var cookie_secure: Int
    var demo_username: String
    var demo_password: String
    var client_secret_required: Int
    var issuer: String

    def __init__(
        out self,
        db_path: String = "oauth.db",
        session_secret: String = "",
        token_ttl: Int = 3600,
        code_ttl: Int = 600,
        refresh_ttl: Int = 2592000,
        prefix: String = "/oauth",
        cookie_secure: Int = 0,
        demo_username: String = "admin",
        demo_password: String = "admin",
        client_secret_required: Int = 1,
        issuer: String = "",
    ):
        self.db_path = db_path
        self.session_secret = session_secret
        self.token_ttl = token_ttl
        self.code_ttl = code_ttl
        self.refresh_ttl = refresh_ttl
        self.prefix = prefix
        self.cookie_secure = cookie_secure
        self.demo_username = demo_username
        self.demo_password = demo_password
        self.client_secret_required = client_secret_required
        self.issuer = issuer
