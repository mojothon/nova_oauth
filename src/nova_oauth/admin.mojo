"""OAuth client management (admin surface).

Requires a logged-in user (the built-in login).  Creating a client
returns a one-time plaintext secret; rotating is a future extension but
the row plumbing supports it via ``oauth_clients.client_secret_hash``.
"""

from std.python import Python

from nova.core.request import NovaRequest
from nova.http.responses import Response, redirect

from nova_oauth.auth import current_user_id
from nova_oauth.models import OAuthClient
from nova_oauth.store import cfg_str, now, session
from nova_oauth.tokens import hash_secret, new_random
from nova_oauth.ui import render_admin


def _parse_id(raw: String) raises -> Int:
    var py = Python.int(raw)
    return Int(py=py)


def clients_get(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    var uid = current_user_id(req)
    if uid is None:
        return redirect(prefix + "/login?next=" + prefix + "/clients")
    var q = session().query[OAuthClient]()
    q.order_by_desc("id")
    var rows = q.all()
    return render_admin(prefix, rows)


def clients_post(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    var uid = current_user_id(req)
    if uid is None:
        return redirect(prefix + "/login?next=" + prefix + "/clients")
    var f = req.form()
    var name = f.get("name")
    var redirect_uris = f.get("redirect_uris")
    var grant_types = f.get("grant_types")
    if grant_types == "":
        grant_types = "authorization_code,refresh_token"
    var scopes = f.get("scopes")

    var client_id = new_random(12)
    var secret = new_random(24)
    var c = OAuthClient()
    c.client_id = client_id
    c.client_secret_hash = hash_secret(secret)
    c.name = name
    c.redirect_uris = redirect_uris
    c.grant_types = grant_types
    c.scopes = scopes
    c.confidential = 1
    c.created_at = now()
    var s = session()
    _ = s.add[OAuthClient](c)

    var q = session().query[OAuthClient]()
    q.order_by_desc("id")
    var rows = q.all()
    var flash = "client_id: " + client_id + "  |  client_secret: " + secret + "  (copy now, shown only once)"
    return render_admin(prefix, rows, flash)


def client_delete(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    var uid = current_user_id(req)
    if uid is None:
        return redirect(prefix + "/login?next=" + prefix + "/clients")
    var id = _parse_id(req.param("id"))
    var s = session()
    _ = s.delete_by_id[OAuthClient](id)
    return redirect(prefix + "/clients")
