# Changelog

All notable changes to nova_oauth are documented here.

## [Unreleased]

## [0.3.0] - 2026-12-11

### Changed

- **升级到 Nova 5.0.2 / Mojo 1.2.0**（与 `nova_starter` 0.6.0、`nova-demo`
  同一依赖线）：`pixi.toml` 与 `src/recipe.yaml` 的 `requirements.run` 现为
  `nova >=5.0.2,<6` + `mojo >=1.2.0,<1.3`,并补齐 `flare >=0.4.2,<0.5`、
  `json >=0.2.1,<0.3`、`max >=26.5.0,<27`、`bcrypt >=5.0.0,<6`、
  `jinja2 >=3.1.6,<4`。旧的 `<1.1` mojo 上界与 nova 5.0.2 的 run pin 无交集,
  解析必炸。**两处 pin 必须同步改**,别只改 `pixi.toml`。
- **ORM 行访问适配 5.0.2 的 `Row` 类型**:`Query.all()` 在 5.0.2 返回 Mojo
  `Row` 而非 Python tuple,整包预编译拒绝隐式 `Row`→`PythonObject` 转换。
  `row_dict()` 改为经内核的 `nova.orm.pyparams.params_to_python(raw.values)`
  桥接;六个 `*_from_row` 与 `render_admin(rows: List[Row])` 参数同步改为
  `Row` / `List[Row]`。
- **打包 host 依赖**:`src/recipe.yaml` 现把 `nova`/`flare`/`json` 列为 host
  依赖,预编译命令加 `-I ${PREFIX}/lib/mojo`,否则整包预编译报
  `unable to locate module 'nova'`。
- 版本号统一抬到 **0.3.0**:新增 `src/nova_oauth/version.mojo`
  (`comptime __version__`),`pixi.toml` / `recipe.yaml` 同步。

### Fixed

- **`.mojoc` 陈旧导致崩溃**:根目录残留的旧编译器生成的 `nova_oauth.mojoc`
  会让 `mojo build` 段错误。构建脚本每次构建前重新 precompile;发布树已清理
  该产物并补 `.gitignore`。
- **测试脚本 `LD_LIBRARY_PATH`**:Mojo 1.2 的 `std.python` 运行时按名 dlopen
  libpython3.14,只靠链接期 RUNPATH 不够。`tests/run_tests.sh` 现显式把 env/lib
  放进 `LD_LIBRARY_PATH`、前置 env/bin 到 PATH,并用绝对 `MODULAR_HOME`/
  库路径;配合 `pixi update` 后的 Python 3.14.11,测试稳定 10/10 通过
  (旧 3.14.7 的 libpython 会偶发 `PyRun_SimpleString symbol not found`)。
- **文档串 lint**:`__init__.mojo` 模块 docstring 首字母大小写修正。

### Added

- `docs/version.md` 版本兼容表、`mkdocs.yml` 文档站、`Makefile` 统一命令入口;
  README 增加徽章、验证结果段与完整目录树。
- 项目 banner 配图 (`docs/images/banner.svg`, README 顶部居中嵌入) 与
  Mermaid 授权码 + PKCE 时序图,提升 README 美观度与可读性。

### Verified

- `pixi run test` 10/10(重复运行稳定);`bash scripts/smoke.sh` 9 步全过
  (SMOKE PASS);demo 构建成功;`pixi run build` 打包成功且
  `lib/mojo/nova_oauth.mojoc` 通过 contents 门禁。

## [0.2.0] - 2026-10-10

### Deprecated

- **0.1.0 已废弃**:它钉的是 `nova >=0.12.0,<0.13`(与内核 5.0.0 差 4 个 MAJOR),
  无法与现内核共存。旧 build 仍留在 channel 上给已锁定的人用,但不再维护 ——
  请用 0.2.0 及以上。

### Added

- **OIDC 支持（标准 `/userinfo` + Discovery）**：`GET <prefix>/userinfo`（OpenID Connect Core 1.0 §5.3）以 `Authorization: Bearer <access_token>` 返回标准 claims——`sub` 恒返回（值为用户 ID），token 携带 `profile` scope 时附加 `preferred_username`；缺失/伪造/已 revoke/过期 token 与 client_credentials（无用户）统一 401 `{"error":"invalid_token"}`。`GET <prefix>/.well-known/openid-configuration`（OpenID Connect Discovery 1.0）发布 issuer、authorization/token/userinfo/introspection/revocation 端点与受支持的 response/grant/scope/subject 类型及 PKCE S256——issuer 优先取 `OAuthConfig.issuer`，未设置时从请求 `Host` 头推导（`http://<host>`，TLS 反代后建议显式配置）。demo 入口（`main.mojo`）同时注册 host 级 `/.well-known/openid-configuration` 并预设 issuer。
- **TestClient 单测套件（`tests/test_oauth.mojo` + `tests/run_tests.sh`，`pixi run test`）**：将 `scripts/smoke.sh` 的 9 步真实服务器 e2e 流程固化为进程内 `TestClient` 单元测试——login → 创建 client → authorize/consent → 授权码 → token → /me → refresh 轮换 → introspect → revoke，外加 8 条失败/边界路径（错误密码、未登录 authorize 重定向、未知 client_id 错误页、授权码重放 400、refresh token 轮换后旧 token 400、缺失 client 认证 401、client_credentials 无 refresh token、PKCE 成功/失败）。全部断言使用 `nova.testing.check`（真实运行时检查，失败 abort 退出 132，规避 Mojo 1.0.0 裸 `assert` 空转），每测试独立临时 SQLite 库（store 无 reset），9/9 通过。

### Changed

- **依赖抬到 nova 5.0.0**(原 `>=0.12.0,<0.13`,差约 4 个 MAJOR):`pixi.toml` 现为
  `nova >=5.0.0,<6` + `mojo >=1.0.0,<1.1`(**必须**上界:nova 5.0.0 是拿 mojo 1.0.0
  预编译的,解析到 1.1.0 会报 “Mojo precompiled file is incompatible …”)。
  ⚠️ `src/recipe.yaml` 的 `requirements.run` 是**第二处**,同样钉着 nova/mojo
  —— 发布出去的包会带着旧约束,别只改 `pixi.toml`。
- **ORM 参数化**:`Engine` / `Session` 一律写 `Engine[SQLiteFFIDriver]` /
  `Session[SQLiteFFIDriver]`;裸类型在 5.0.0 报 `not concrete, use [] to bind missing
  parameters`。改了 `store.mojo` 的 `engine()` / `session()` 与建表处共 4 处。

### Fixed

- **测试:`TestClient.get` / `post` 现为 `mut self`** ⇒ `_login` / `_create_client` 的
  client 参数改 `mut client: TestClient`(否则报 invalid use of mutating method on
  rvalue)。
- **测试:cookie jar 让「匿名请求」不匿名**。5.0.0 的 `TestClient` 自带 `TestCookieJar`,
  请求没显式带 `Cookie` 时会把上一次响应的 `Set-Cookie` **自动注入** ⇒ 用例内先
  `_login()` 再打「未登录 authorize」时拿到 200 而不是 302。手管 cookie 的套件须在匿名
  请求前 `client.clear_cookies()`(本套件 2 处)。
- **构建:补 `-lsqlite3`**。nova 5.0.0 的 `SQLiteFFIDriver` 走原生 libsqlite3 ⇒
  `tests/run_tests.sh` 与 `scripts/build_oauth_demo.sh`(ld shim)都要补,否则链接期
  `undefined reference to sqlite3_*`。
- ⚠️ **根目录残留旧 `nova_oauth.mojoc` 会让 `mojo build main.mojo` 段错误**:编译器扫入口
  文件所在目录并加载它,编译器版本不符即崩;报错是 “Failed to initialize Crashpad” +
  SIGSEGV,**完全指不到真因**(把同一份源码复制到 /tmp 编就正常)。
  `scripts/build_oauth_demo.sh` 现在每次构建前先用当前编译器 `mojo precompile` 重新生成。
- **测试脚本 `run_tests.sh` 会造假绿**:原先没带任何 `-Xlinker`,也从不删旧产物 ⇒ 编译挂了
  也会拿上一次留下的二进制继续跑。已补链接标志并在编译前 `rm -f`。

- **真实客户端 redirect_uri 匹配失败（percent-decode）**：nova 框架 `_parse_query` 不做 URL 解码，`req.query()` 返回原始百分号编码值——真实 OAuth 客户端（如 nova_starter）始终编码 `redirect_uri`，与注册值前缀匹配必然失败，表现为 authorize 返回错误页而非 302。authorize GET/POST 入口统一 `_unquote()` 解码（`importlib.import_module('urllib.parse')`；`__import__('urllib.parse')` 会返回顶层 urllib 包，无 `unquote` 属性）。token 端点无需同样处理：flare `parse_form_urlencoded` 已按 WHATWG 语义 `urldecode`，`req.form()` 值天然解码。
- **`next` 参数被 `&` 截断**：`_rebuild_next` 用解码后参数拼 next URL 且不重新编码，值内 `&`（redirect_uri 带查询串时）会截断外层 query 解析。改为 `urllib.parse.urlencode` 出口统一编码，与入口解码配对。
- **Token revocation 不生效**：`revoke_access_token` / `revoke_refresh_token` 用 `Session.save()` 做"更新"——nova ORM 的 `save` 是纯 INSERT，导致每次 revoke 向 `oauth_tokens` / `oauth_refresh_tokens` 插入 revoked=1 的新行，而查询（`filter_eq` + 取首行）仍命中旧的 revoked=0 行，RFC 7009 revoke 后 introspect 依旧 active。改为 `query.update()` 原地更新所有匹配行，DB 不再产生重复记录。
- **授权码可重用（安全）**：`mark_code_used` 同样的 save-as-insert 缺陷使授权码交换后旧 code 行仍为 used=0，可无限重放。改为 `query.update()` 将匹配行全部置 used=1，一次性消费生效。
- **Consent 重复行**：`_upsert_consent` 对已存在 consent 走 save 造成重复行，`find_consent` 命中旧行导致 scope 合并不回读。改为 `query.update()` 原地合并 scopes 与 granted_at。
- **登录会话往返失败（依赖侧）**：根因在 nova 0.12.0 的 Cookie 头缺失（`req.header("Cookie")` 恒空），已随 nova 0.12.0 `hb0f4dca_1` 修复并重新发布；本仓库升级依赖后登录 → 会话 → authorize/token 全链路恢复。
- **demo 服务器无法链接（`PyGILState_Ensure/Release` undefined）**：nova 的 HTTP 核心（`nova::http::http3`）在链接期引用 CPython C-API，而 `mojo build` 从不自动链接 libpython（Python 互操作走运行时 dlopen）也无链接参数入口。新增 `scripts/build_oauth_demo.sh`：以 shim `ld` 在链接命令末尾追加 `.pixi/envs/default/lib` 的 `-lpython3.14` 并写入 rpath；`pixi run smoke` 改为“构建 + 前台运行 demo 服务器”。
- **`/oauth/clients` 未登录 500 → 302 登录页**：`clients_get/clients_post/client_delete` 由 `require_login` 抛错改为 `current_user_id` 判空后重定向 `…/login?next=…/clients`，与 `/oauth/authorize` 一致。
- **内嵌页面改为 Google 风格**：`ui.mojo` 三页（login/consent/admin）重构为共享样式（Google Blue `#1a73e8`、浅灰背景、白卡片、focus ring、scope chips、按钮体系、管理页顶栏 Sign out），`authorize` 错误页同风格并补 HTML 转义（修潜在 XSS）。


- **打包链路修复 + 干净环境验证**:`src/recipe.yaml` 的 build script 原为 `pixi run mojo
  precompile nova_oauth`,而构建工作目录里没有 `pixi.toml`(source 的 `path: .` 指向
  `src/`,只有包目录和 LICENSE/tests),实测**构建直接失败**(`Script failed with status 1`)。
  已改为直接调 PATH 里的宿主 mojo、并按二进制路径推导 `MODULAR_HOME`(与内核 recipe 同法);
  另补 `about`(MIT + `license_file`)与 `tests.package_contents` 门禁。
  发版前用 `output/`(rattler-build 会生成 `repodata.json`,可直接当 pixi 的 `file://` channel)
  建**全新** pixi 环境验证:安装 → 编译最小消费者应用(不带 `-I src`,只能靠包里的 mojoc)→
  完整授权码闭环 → OIDC `userinfo` 返回标准 claims、revoke 后立即 401。

## [0.1.0] - 2026-08-30 [DEPRECATED]

- 首个可运行版本：基于 nova 框架的 OAuth 2.0 授权服务器（authorization code + refresh token 流程、RFC 7009 revoke、RFC 7662 introspect、内置登录/consent/管理 UI、SQLite + nova ORM 存储、会话签名 Cookie）。


