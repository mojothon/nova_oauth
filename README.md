<div align="center">

![nova_oauth banner](docs/images/banner.png)

</div>

# nova_oauth

[![Version](https://img.shields.io/badge/version-0.3.0-blueviolet)](CHANGELOG.md)
![Nova 5.0.2](https://img.shields.io/badge/Nova-5.0.2-green)
![Mojo 1.2.x](https://img.shields.io/badge/Mojo-1.2.x-orange)
![license-MIT](https://img.shields.io/badge/license-MIT-lightgrey)

An OAuth 2.0 authorization server for [Nova](https://github.com/mojothon/nova),
shipped as an independent package on the `mojo-force` channel (same-channel
pattern as `flare` / `json`). It is the authorization server used by
`nova_starter`'s OAuth SSO example.

Implements the authorization-code flow with optional PKCE (RFC 7636),
refresh-token rotation, client-credentials grants, token introspection
(RFC 7662) and token revocation (RFC 7009) — plus a built-in consent UI,
client-management admin surface, and OpenID Connect `/userinfo` + Discovery.

> Version: `0.3.0` (see `src/nova_oauth/version.mojo`). Requires Nova
> `>=5.0.2,<6` and Mojo `1.2.x`.

## Features

| Endpoint | Description |
| --- | --- |
| `GET/POST <prefix>/authorize` | authorization endpoint (consent page, one-time codes, PKCE) |
| `POST <prefix>/token` | `authorization_code` / `refresh_token` / `client_credentials` grants |
| `POST <prefix>/introspect` | RFC 7662 token metadata lookup |
| `POST <prefix>/revoke` | RFC 7009 token revocation |
| `GET/POST <prefix>/login` · `GET <prefix>/logout` | built-in demo login against `oauth_users` |
| `GET/POST <prefix>/clients` | client management (create returns a one-time secret) |
| `GET <prefix>/userinfo` | OIDC Core 1.0 identity claims (`sub`, `preferred_username`) |
| `GET <prefix>/.well-known/openid-configuration` | OIDC Discovery 1.0 metadata |

Resource servers validate bearer tokens with
`nova_oauth.auth.bearer_token` + `validate_access_token`.

## Authorization-code flow

```mermaid
sequenceDiagram
    participant U as User
    participant C as Client app
    participant A as nova_oauth /authorize
    participant T as nova_oauth /token
    participant R as Resource server

    C->>A: GET /authorize?client_id&redirect_uri&code_challenge
    A->>U: login + consent page
    U->>A: approve
    A-->>C: 302 redirect_uri?code=...
    C->>T: POST /token (code + code_verifier + client_secret)
    T-->>C: access_token + refresh_token
    C->>R: Authorization: Bearer <access_token>
    R->>R: bearer_token() + validate_access_token()
    R-->>C: protected resource
```

## Install

```bash
pixi add nova_oauth -c https://prefix.dev/mojo-force
```

Version `0.3.0` requires `nova >=5.0.2,<6`, `mojo >=1.2.0,<1.3`, plus the
matching `flare` / `json` / `max` dependencies — see the
[version compatibility table](docs/version.md). It replaces `0.2.0`
(which targeted Nova 5.0.0 / Mojo 1.0.0); `0.1.0` is deprecated.

## Usage

```mojo
from nova import Nova
from nova_oauth import OAuthConfig, mount_oauth

var app = Nova()
mount_oauth(
    app,
    OAuthConfig(
        db_path="oauth.db",
        session_secret="a-long-random-secret-32-bytes-min",
        demo_username="admin",
        demo_password="change-me",
    ),
)
app.run("127.0.0.1", 8080)
```

Then: log in at `/oauth/clients`, create a client (copy the one-time
secret), and drive the standard code flow. See `main.mojo` for a
complete runnable example. OIDC clients start from
`GET /.well-known/openid-configuration` (also mounted at
`<prefix>/.well-known/openid-configuration`), and fetch identity claims
from `GET <prefix>/userinfo` (Bearer token, returns `sub` +
`preferred_username` when the `profile` scope was granted). A legacy `/me`
endpoint remains in the demo for compatibility.

## Configuration

`OAuthConfig` fields (all optional except `session_secret`):

- `db_path` — SQLite file (default `oauth.db`)
- `token_ttl` / `code_ttl` / `refresh_ttl` — seconds
- `prefix` — URL mount prefix (default `/oauth`)
- `cookie_secure` — require HTTPS cookies (default 0)
- `demo_username` / `demo_password` — bootstrap login (default `admin` / `admin`)
- `client_secret_required` — enforce client secrets (default 1)
- `issuer` — OIDC issuer for the discovery document (default empty:
  derived from the request `Host` header as `http://<host>`; set
  explicitly behind a TLS reverse proxy)

## Development

```bash
pixi install
pixi run precompile   # mojo precompile nova_oauth
pixi run test         # in-process TestClient suite (10 tests)
pixi run smoke        # build + run the demo server (blocking, :8080)
bash scripts/smoke.sh # 9-step e2e (starts its own ./oauth_demo; auto-builds if missing)
```

Or via `make`: `make test`, `make smoke`, `make build`, `make doc`.

> `oauth_demo` 在链接期必须带上 libpython：nova 的 HTTP 核心
> （`nova::http::http3`）直接调用 CPython C-API（`PyGILState_*`），而
> `mojo build` 自身不链接 libpython（其 Python 互操作走运行时 dlopen）。
> `scripts/build_oauth_demo.sh` 通过 shim `ld` 在链接命令末尾补上
> `.pixi/envs/default/lib` 的 libpython、sqlite3 与 rpath。Mojo 1.2 的
> `std.python` 运行时按名 dlopen libpython，测试脚本会把 env/lib 放进
> `LD_LIBRARY_PATH`，否则首次 `Python.evaluate` 会报
> `PyRun_SimpleString symbol not found`。若移动/删除 `.pixi` 环境需重新
> `pixi install` 并 `pixi run smoke`。

Publishing to `mojo-force` (requires `PREFIX_API_KEY`):

```bash
rm -rf output && pixi run build && bash scripts/publish.sh
```

## Verified

The `0.3.0` upgrade was validated end-to-end on Mojo 1.2.0 / Nova 5.0.2:

- `pixi run test` — **10/10** in-process tests pass (stable across repeated runs)
- `bash scripts/smoke.sh` — **SMOKE PASS** (all 9 e2e steps: login → client →
  consent → code → token → `/me` → refresh → introspect → revoke)
- `bash scripts/build_oauth_demo.sh` — demo server builds and runs
- `pixi run build` — conda package builds; `lib/mojo/nova_oauth.mojoc`
  present in the package contents gate

## Layout

```
main.mojo                 demo authorization-server entry point
src/nova_oauth/
  __init__.mojo    mount_oauth() — registers routes, initialises storage
  config.mojo      OAuthConfig
  version.mojo     comptime __version__ (single source of truth)
  models.mojo      six Nova ORM tables (clients/codes/tokens/refresh/consents/users)
  store.mojo       engine bootstrap, session factory, ORM row helpers
  auth.mojo        lookups, login, row→model conversion, bearer-token helpers
  tokens.mojo      random tokens, bcrypt client secrets, PKCE S256
  authorize.mojo   authorize GET/POST
  token.mojo       token endpoint (three grants)
  introspect.mojo  introspect / revoke
  admin.mojo       client management
  login.mojo       built-in demo login/logout
  ui.mojo          built-in login/consent/admin HTML pages
  userinfo.mojo    OIDC userinfo + discovery endpoints
tests/test_oauth.mojo   in-process TestClient suite
scripts/                build / smoke / publish helpers
docs/                   index + version compatibility
```

## License

MIT — same license as Nova.
