"""Authentication, lookups and row helpers.

Centralises session login (built-in demo users via ``nova.session``),
the ORM row-to-model conversion for all six tables, and small shared
predicates (redirect allow-list, scope subset).
"""

from std.collections import Optional
from std.python import Python, PythonObject

from nova.core.request import NovaRequest
from nova.orm.pyparams import params_to_python
from nova.orm.rowvalue import Row
from nova.session import session_destroy, session_get, session_set

from nova_oauth.models import (
    OAuthClient,
    OAuthCode,
    OAuthToken,
    OAuthRefresh,
    OAuthConsent,
    OAuthUser,
)
from nova_oauth.store import session, now


# ── row → model ────────────────────────────────────────────────────


def row_dict(raw: Row, cols: PythonObject) raises -> PythonObject:
    """Convert a Nova ORM ``Row`` into a column-keyed dict.

    Nova 5.0.2's ``Query.all()`` yields Mojo ``Row`` values, not Python
    tuples.  Whole-package precompile rejects an implicit ``Row`` →
    ``PythonObject`` conversion, so convert explicitly through the kernel's
    ``DbValue`` → Python bridge (``params_to_python``).
    """
    var mkdict = Python.evaluate("lambda ks, vs: dict(zip(ks, vs))")
    var keys = Python.evaluate("lambda cs: ['id'] + list(cs)")(cols)
    return mkdict(keys, params_to_python(raw.values))


def client_from_row(raw: Row) raises -> OAuthClient:
    var row = row_dict(raw, OAuthClient.columns())
    var c = OAuthClient()
    c.id = Int(py=row.get("id"))
    c.client_id = String(row.get("client_id"))
    c.client_secret_hash = String(row.get("client_secret_hash"))
    c.name = String(row.get("name"))
    c.redirect_uris = String(row.get("redirect_uris"))
    c.grant_types = String(row.get("grant_types"))
    c.scopes = String(row.get("scopes"))
    c.confidential = Int(py=row.get("confidential"))
    c.created_at = Int(py=row.get("created_at"))
    return c


def user_from_row(raw: Row) raises -> OAuthUser:
    var row = row_dict(raw, OAuthUser.columns())
    var u = OAuthUser()
    u.id = Int(py=row.get("id"))
    u.username = String(row.get("username"))
    u.password_hash = String(row.get("password_hash"))
    u.created_at = Int(py=row.get("created_at"))
    return u


def code_from_row(raw: Row) raises -> OAuthCode:
    var row = row_dict(raw, OAuthCode.columns())
    var c = OAuthCode()
    c.id = Int(py=row.get("id"))
    c.code = String(row.get("code"))
    c.client_id = String(row.get("client_id"))
    c.user_id = Int(py=row.get("user_id"))
    c.redirect_uri = String(row.get("redirect_uri"))
    c.scope = String(row.get("scope"))
    c.code_challenge = String(row.get("code_challenge"))
    c.code_challenge_method = String(row.get("code_challenge_method"))
    c.expires_at = Int(py=row.get("expires_at"))
    c.used = Int(py=row.get("used"))
    return c


def token_from_row(raw: Row) raises -> OAuthToken:
    var row = row_dict(raw, OAuthToken.columns())
    var t = OAuthToken()
    t.id = Int(py=row.get("id"))
    t.token = String(row.get("token"))
    t.client_id = String(row.get("client_id"))
    t.user_id = Int(py=row.get("user_id"))
    t.scope = String(row.get("scope"))
    t.token_type = String(row.get("token_type"))
    t.expires_at = Int(py=row.get("expires_at"))
    t.revoked = Int(py=row.get("revoked"))
    return t


def refresh_from_row(raw: Row) raises -> OAuthRefresh:
    var row = row_dict(raw, OAuthRefresh.columns())
    var r = OAuthRefresh()
    r.id = Int(py=row.get("id"))
    r.token = String(row.get("token"))
    r.client_id = String(row.get("client_id"))
    r.user_id = Int(py=row.get("user_id"))
    r.scope = String(row.get("scope"))
    r.expires_at = Int(py=row.get("expires_at"))
    r.revoked = Int(py=row.get("revoked"))
    return r


def consent_from_row(raw: Row) raises -> OAuthConsent:
    var row = row_dict(raw, OAuthConsent.columns())
    var c = OAuthConsent()
    c.id = Int(py=row.get("id"))
    c.client_id = String(row.get("client_id"))
    c.user_id = Int(py=row.get("user_id"))
    c.scopes = String(row.get("scopes"))
    c.granted_at = Int(py=row.get("granted_at"))
    return c


# ── lookups ────────────────────────────────────────────────────────


def find_client(client_id: String) raises -> Optional[OAuthClient]:
    var s = session()
    var q = s.query[OAuthClient]()
    q.filter_eq("client_id", client_id)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return client_from_row(rows[0])


def find_user_by_username(username: String) raises -> Optional[OAuthUser]:
    var s = session()
    var q = s.query[OAuthUser]()
    q.filter_eq("username", username)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return user_from_row(rows[0])


def find_user_by_id(user_id: Int) raises -> Optional[OAuthUser]:
    var s = session()
    var q = s.query[OAuthUser]()
    q.filter_eq("id", user_id)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return user_from_row(rows[0])


def find_code(code: String) raises -> Optional[OAuthCode]:
    var s = session()
    var q = s.query[OAuthCode]()
    q.filter_eq("code", code)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return code_from_row(rows[0])


def find_token(token: String) raises -> Optional[OAuthToken]:
    var s = session()
    var q = s.query[OAuthToken]()
    q.filter_eq("token", token)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return token_from_row(rows[0])


def find_refresh(token: String) raises -> Optional[OAuthRefresh]:
    var s = session()
    var q = s.query[OAuthRefresh]()
    q.filter_eq("token", token)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return refresh_from_row(rows[0])


def find_consent(client_id: String, user_id: Int) raises -> Optional[OAuthConsent]:
    var s = session()
    var q = s.query[OAuthConsent]()
    q.filter_eq("client_id", client_id)
    q.filter_eq("user_id", user_id)
    var rows = q.all()
    if len(rows) == 0:
        return None
    return consent_from_row(rows[0])


# ── session / login ────────────────────────────────────────────────


def current_user_id(req: NovaRequest) raises -> Optional[Int]:
    var s = session_get(req)
    if s is None:
        return None
    var uid = s.get("oauth_uid")
    if uid is None:
        return None
    return Int(py=uid)


def login_user(req: NovaRequest, user_id: Int) raises:
    session_set(req, "oauth_uid", PythonObject(user_id))


def logout_user(req: NovaRequest) raises:
    session_destroy(req)


def require_login(req: NovaRequest) raises -> Int:
    var uid = current_user_id(req)
    if uid is None:
        raise Error("unauthorized")
    return uid.value()


# ── predicates ─────────────────────────────────────────────────────


def redirect_allowed(client: OAuthClient, redirect_uri: String) raises -> Bool:
    """A requested redirect_uri is allowed when it starts with one of the
    client's registered URIs (prefix matching, like many providers)."""
    var parts = client.redirect_uris.split(",")
    for p in parts:
        var base = p
        if base == "":
            continue
        if redirect_uri.startswith(base):
            return True
    return False


def scope_subset(have: String, want: String) raises -> Bool:
    """True when every scope in *want* is present in *have*."""
    if want == "":
        return True
    var wanted = want.split(" ")
    var granted = have.split(" ")
    for w in wanted:
        var found = False
        if w == "":
            continue
        for g in granted:
            if g == w:
                found = True
                break
        if not found:
            return False
    return True


def mark_code_used(code_id: Int) raises:
    """Flip *code_id* to used — an UPDATE, not a new row.

    ``Session.save`` is a plain INSERT, so a naive load-modify-save would
    duplicate the row and leave the original (used=0) as the row lookups
    return first — letting the code be replayed.  A filtered UPDATE fixes
    every matching row in place.
    """
    var s = session()
    var q = s.query[OAuthCode]()
    q.filter_eq("id", code_id)
    var data = Python.dict()
    _ = data.__setitem__("used", value=Python.int(1))
    _ = q.update(data)


def revoke_access_token(token: String) raises:
    var s = session()
    var q = s.query[OAuthToken]()
    q.filter_eq("token", token)
    var data = Python.dict()
    _ = data.__setitem__("revoked", value=Python.int(1))
    _ = q.update(data)


def revoke_refresh_token(token: String) raises:
    var s = session()
    var q = s.query[OAuthRefresh]()
    q.filter_eq("token", token)
    var data = Python.dict()
    _ = data.__setitem__("revoked", value=Python.int(1))
    _ = q.update(data)


# ── resource-server helpers ────────────────────────────────────────


def bearer_token(req: NovaRequest) raises -> Optional[String]:
    """Extract the ``Authorization: Bearer <token>`` value, if present."""
    var h = req.header("Authorization")
    if not h.startswith("Bearer "):
        return None
    var py: PythonObject = h
    return String(py[7:])


def validate_access_token(token: String) raises -> Optional[OAuthToken]:
    """Resolve an access token to its row when it is known and not
    revoked or expired — the helper resource servers call in their
    ``require_oauth`` middleware."""
    var rec = find_token(token)
    if rec is None:
        return None
    var t = rec.value()
    if t.revoked == 1 or t.expires_at < now():
        return None
    return t
