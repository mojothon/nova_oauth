# Nova OAuth

![nova_oauth banner](images/banner.png)

An OAuth 2.0 / OpenID Connect authorization server for [Nova](https://github.com/mojothon/nova),
shipped as an independent package on the `mojo-force` channel.

`0.3.0` targets **Nova >=5.0.2,<6** and **Mojo 1.2.x** — the same dependency
set as `nova_starter` and `nova-demo`. See the [version compatibility
table](version.md) for the full pin set.

## What it provides

| Endpoint | Description |
| --- | --- |
| `GET/POST <prefix>/authorize` | authorization endpoint (consent page, one-time codes, PKCE) |
| `POST <prefix>/token` | `authorization_code` / `refresh_token` / `client_credentials` grants |
| `POST <prefix>/introspect` | RFC 7662 token metadata lookup |
| `POST <prefix>/revoke` | RFC 7009 token revocation |
| `GET/POST <prefix>/login` · `GET <prefix>/logout` | built-in demo login |
| `GET/POST <prefix>/clients` | client management (create returns a one-time secret) |
| `GET <prefix>/userinfo` | OIDC Core 1.0 §5.3 identity claims (Bearer) |
| `GET <prefix>/.well-known/openid-configuration` | OIDC Discovery 1.0 |

Resource servers validate bearer tokens with `nova_oauth.auth.bearer_token` +
`validate_access_token`.

## Quick start

```bash
pixi add nova_oauth -c https://prefix.dev/mojo-force
```

```mojo
from nova import Nova
from nova_oauth import OAuthConfig, mount_oauth

var app = Nova()
mount_oauth(app, OAuthConfig(
    db_path="oauth.db",
    session_secret="a-long-random-secret-32-bytes-min",
))
app.run("127.0.0.1", 8080)
```

Then log in at `/oauth/clients`, create a client (copy the one-time secret),
and drive the standard authorization-code flow.

For development, installation and smoke instructions, see the project
[README](../README.md).
