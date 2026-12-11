"""Store bootstrap and shared helpers.

Mojo has no module-level mutable globals, so the engine configuration
lives on a Python dict attached to ``sys._nova_oauth_cfg`` (the same
slot pattern used by ``nova.session``).  Each request opens a fresh
``Engine``/``Session`` from the stored database path — SQLite keeps this
cheap and the tables are created once at mount time.
"""

from std.python import Python, PythonObject

from nova.orm import Engine, Session, SQLiteFFIDriver
from nova.security import hash_password

from nova_oauth.config import OAuthConfig
from nova_oauth.models import OAuthClient, OAuthCode, OAuthToken, OAuthRefresh, OAuthConsent, OAuthUser


def now() raises -> Int:
    """Current unix epoch seconds."""
    var time = Python.import_module("time")
    return Int(py=time.time())


def _cfg() raises -> PythonObject:
    return Python.import_module("sys")._nova_oauth_cfg


# ℹ️ 5.0.0 起 ORM 类型必须绑驱动:裸 Engine/Session 报
# "not concrete, use [] to bind missing parameters"。5.0.2 沿用此约定。
def engine() raises -> Engine[SQLiteFFIDriver]:
    var cfg = _cfg()
    var path = String(cfg.get("db"))
    return Engine[SQLiteFFIDriver].connect("sqlite:///" + path)


def session() raises -> Session[SQLiteFFIDriver]:
    return Session[SQLiteFFIDriver](engine())


def cfg_int(key: String) raises -> Int:
    return Int(py=_cfg().get(key))


def cfg_str(key: String) raises -> String:
    return String(_cfg().get(key))


def oauth_store_init(config: OAuthConfig) raises:
    """Persist configuration, create tables and bootstrap the demo user."""
    var sys_mod = Python.import_module("sys")
    var d = Python.dict()
    _ = d.__setitem__("db", value=PythonObject(config.db_path))
    _ = d.__setitem__("session_secret", value=PythonObject(config.session_secret))
    _ = d.__setitem__("token_ttl", value=Python.int(config.token_ttl))
    _ = d.__setitem__("code_ttl", value=Python.int(config.code_ttl))
    _ = d.__setitem__("refresh_ttl", value=Python.int(config.refresh_ttl))
    _ = d.__setitem__("prefix", value=PythonObject(config.prefix))
    _ = d.__setitem__("cookie_secure", value=PythonObject(config.cookie_secure))
    _ = d.__setitem__("demo_username", value=PythonObject(config.demo_username))
    _ = d.__setitem__("demo_password", value=PythonObject(config.demo_password))
    _ = d.__setitem__("client_secret_required", value=PythonObject(config.client_secret_required))
    _ = d.__setitem__("issuer", value=PythonObject(config.issuer))
    sys_mod._nova_oauth_cfg = d

    var e = engine()
    e.create_all[
        OAuthClient,
        OAuthCode,
        OAuthToken,
        OAuthRefresh,
        OAuthConsent,
        OAuthUser,
    ]()

    var s = Session[SQLiteFFIDriver](e)
    if s.count[OAuthUser]() == 0:
        var u = OAuthUser()
        u.username = config.demo_username
        u.password_hash = hash_password(config.demo_password)
        u.created_at = now()
        _ = s.add[OAuthUser](u)
