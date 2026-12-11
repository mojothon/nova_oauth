"""Built-in login endpoints.

The demo authorization server ships a tiny username/password login
against the built-in ``oauth_users`` table so the full authorize flow
can run out of the box.  ``next`` is only accepted when it is a
relative path, preventing open redirects.
"""

from nova.core.request import NovaRequest
from nova.http.responses import Response, redirect
from nova.security import verify_password

from nova_oauth.auth import find_user_by_username, login_user, logout_user
from nova_oauth.store import cfg_str
from nova_oauth.ui import render_login


def _safe_next(next_url: String, prefix: String) raises -> String:
    if next_url == "":
        return prefix
    if next_url.startswith("/") and not next_url.startswith("//"):
        return next_url
    return prefix


def login_get(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    var next = req.query("next")
    return render_login(prefix, _safe_next(next, prefix))


def login_post(req: NovaRequest) raises -> Response:
    var prefix = cfg_str("prefix")
    var f = req.form()
    var username = f.get("username")
    var password = f.get("password")
    var next = f.get("next")
    var user = find_user_by_username(username)
    if user is not None and verify_password(password, user.value().password_hash):
        login_user(req, user.value().id)
        return redirect(_safe_next(next, prefix))
    return render_login(prefix, _safe_next(next, prefix), "Invalid username or password")


def logout_get(req: NovaRequest) raises -> Response:
    logout_user(req)
    return redirect(cfg_str("prefix") + "/login")
