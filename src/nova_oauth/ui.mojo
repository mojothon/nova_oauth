"""Built-in HTML pages.

The authorization server ships self-contained HTML for the three pages
it must render (login, consent, admin) so the package works out of the
box with zero external templates.  The pages follow a clean, Google-like
visual language (Google Blue accents on a light surface, card-based
layout) with no client-side dependencies.  Applications can override any
page by supplying files in ``config.template_dir`` later; the markup here
stays self-contained and dependency-free.
"""

from std.collections import List
from std.python import PythonObject

from nova.http.responses import Response, html
from nova.orm.rowvalue import Row

from nova_oauth.auth import row_dict
from nova_oauth.models import OAuthClient


def escape_html(s: String) raises -> String:
    var out = s
    out = out.replace("&", "&amp;")
    out = out.replace("<", "&lt;")
    out = out.replace(">", "&gt;")
    out = out.replace('"', "&quot;")
    return out


def _style() -> String:
    """Shared stylesheet (Google-inspired palette, no external fonts/JS)."""
    return String(
        "<style>"
        ":root{--blue:#1a73e8;--blue-hover:#1765cc;--bg:#f0f4f9;--text:#202124;"
        "--muted:#5f6368;--border:#dadce0;--danger:#c5221f;--danger-bg:#fce8e6}"
        "*{box-sizing:border-box;margin:0;padding:0}"
        "body{font-family:'Google Sans','Segoe UI',Roboto,Helvetica,Arial,sans-serif;"
        "background:var(--bg);color:var(--text);min-height:100vh;"
        "-webkit-font-smoothing:antialiased}"
        "a{text-decoration:none}"
        "h1{font-size:24px;font-weight:400;letter-spacing:-.3px;margin-bottom:6px}"
        "h2{font-size:16px;font-weight:500;margin:28px 0 4px;color:#3c4043}"
        "p.sub{color:var(--muted);font-size:14px;line-height:1.5;margin:0 0 8px}"
        ".shell{max-width:420px;margin:0 auto;padding:64px 16px 32px}"
        ".shell.wide{max-width:900px;padding:40px 16px 32px}"
        ".card{background:#fff;border:1px solid var(--border);border-radius:8px;"
        "box-shadow:0 1px 3px rgba(60,64,67,.12),0 1px 2px rgba(60,64,67,.06);"
        "padding:36px 40px 32px}"
        ".card h1:first-child{padding-top:4px}"
        ".brand{display:flex;align-items:center;gap:10px;margin-bottom:26px;"
        "user-select:none}"
        ".brand .mark{width:32px;height:32px;border-radius:8px;color:#fff;"
        "background:linear-gradient(135deg,#4285f4,#1a73e8);display:flex;"
        "align-items:center;justify-content:center;font-size:17px;font-weight:600}"
        ".brand-name{font-size:16px;font-weight:500;color:var(--text)}"
        ".topbar{display:flex;align-items:center;justify-content:space-between;"
        "margin-bottom:20px}"
        ".topbar .brand{margin-bottom:0}"
        ".link{color:var(--blue);font-size:14px;font-weight:500;cursor:pointer}"
        ".link:hover{text-decoration:underline}"
        "label{display:block;font-size:13px;font-weight:500;color:#3c4043;"
        "margin:18px 0 6px}"
        "input{width:100%;height:40px;padding:8px 12px;font-size:14px;color:var(--text);"
        "background:#fff;border:1px solid var(--border);border-radius:4px;outline:none;"
        "transition:border-color .15s,box-shadow .15s}"
        "input:focus{border-color:var(--blue);"
        "box-shadow:0 0 0 3px rgba(26,115,232,.25)}"
        ".btn{display:inline-flex;align-items:center;justify-content:center;"
        "padding:10px 24px;font:500 14px/1 'Google Sans','Segoe UI',Roboto,Arial,sans-serif;"
        "border-radius:4px;border:1px solid transparent;cursor:pointer;"
        "transition:background .15s,box-shadow .15s}"
        ".btn-block{width:100%;margin-top:28px}"
        ".btn-primary{background:var(--blue);color:#fff}"
        ".btn-primary:hover{background:var(--blue-hover);"
        "box-shadow:0 1px 2px rgba(66,133,244,.4)}"
        ".btn-outline{background:#fff;color:var(--blue);border-color:var(--border)}"
        ".btn-outline:hover{background:#f8fbff;border-color:var(--blue)}"
        ".btn-danger{background:#fff;color:var(--danger);border-color:var(--border);"
        "padding:6px 14px;font-size:13px}"
        ".btn-danger:hover{background:var(--danger-bg);border-color:var(--danger)}"
        ".btn-mt{margin-top:12px}"
        ".alert{padding:12px 14px;border-radius:6px;font-size:13px;line-height:1.5;"
        "margin:0 0 4px}"
        ".alert-error{background:var(--danger-bg);color:var(--danger)}"
        ".alert-info{background:#e8f0fe;color:#174ea6;word-break:break-all}"
        ".scopes{display:flex;flex-wrap:wrap;gap:8px;margin:20px 0 4px}"
        ".chip{background:#e8f0fe;border:1px solid #d2e3fc;color:#174ea6;"
        "border-radius:16px;padding:6px 14px;font-size:13px;font-weight:500}"
        "table{width:100%;border-collapse:collapse;font-size:13px}"
        "th{color:var(--muted);font-weight:500;text-align:left;padding:10px;"
        "border-bottom:1px solid var(--border);white-space:nowrap}"
        "td{padding:12px 10px;border-bottom:1px solid #e8eaed;vertical-align:top}"
        "tr:last-child>td{border-bottom:0}"
        "tbody tr:hover{background:#f8f9fa}"
        "td code{background:#f1f3f4;border-radius:4px;padding:2px 6px;font-size:12px;"
        "word-break:break-all}"
        ".empty{color:var(--muted);font-size:14px;padding:18px 0}"
        "</style>"
    )


def _head(title: String) raises -> String:
    return String(
        "<!DOCTYPE html><html lang=\"en\"><head><meta charset=\"utf-8\">"
        "<meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">"
        "<title>" + escape_html(title) + "</title>"
    )


def render_login(prefix: String, next: String, error: String = "") raises -> Response:
    var body = _head("Sign in - Nova OAuth")
    body += _style()
    body += "</head><body><div class=\"shell\"><div class=\"card\">"
    body += "<div class=\"brand\"><span class=\"mark\">N</span>"
    body += "<span class=\"brand-name\">Nova OAuth</span></div>"
    body += "<h1>Sign in</h1>"
    body += "<p class=\"sub\">Use your account to manage OAuth clients.</p>"
    if error != "":
        body += "<div class=\"alert alert-error\">" + escape_html(error) + "</div>"
    body += "<form method=\"post\" action=\"" + escape_html(prefix + "/login") + "\">"
    body += "<input type=\"hidden\" name=\"next\" value=\"" + escape_html(next) + "\">"
    body += "<label for=\"username\">Username</label>"
    body += "<input id=\"username\" name=\"username\" autocomplete=\"username\" "
    body += "spellcheck=\"false\" required>"
    body += "<label for=\"password\">Password</label>"
    body += "<input id=\"password\" type=\"password\" name=\"password\" "
    body += "autocomplete=\"current-password\" required>"
    body += "<button type=\"submit\" class=\"btn btn-primary btn-block\">Sign in</button>"
    body += "</form></div></div></body></html>"
    return html(body)


def render_consent(
    prefix: String,
    client_name: String,
    client_id: String,
    redirect_uri: String,
    scope: String,
    state: String,
    code_challenge: String,
    code_challenge_method: String,
) raises -> Response:
    var body = _head(client_name + " - Authorize")
    body += _style()
    body += "</head><body><div class=\"shell\"><div class=\"card\">"
    body += "<div class=\"brand\"><span class=\"mark\">N</span>"
    body += "<span class=\"brand-name\">Nova OAuth</span></div>"
    body += "<h1>Authorize access</h1>"
    body += "<p class=\"sub\"><b>" + escape_html(client_name) + "</b> is requesting access "
    body += "to the following scopes:</p>"
    body += "<div class=\"scopes\">"
    if scope == "":
        body += "<span class=\"chip\">basic</span>"
    else:
        var scopes = scope.split(" ")
        for s in scopes:
            var sp = String(s)
            if sp != "":
                body += "<span class=\"chip\">" + escape_html(sp) + "</span>"
    body += "</div>"
    body += "<form method=\"post\" action=\"" + escape_html(prefix + "/authorize") + "\">"
    body += "<input type=\"hidden\" name=\"decision\" value=\"approve\">"
    body += "<input type=\"hidden\" name=\"client_id\" value=\"" + escape_html(client_id) + "\">"
    body += "<input type=\"hidden\" name=\"redirect_uri\" value=\"" + escape_html(redirect_uri) + "\">"
    body += "<input type=\"hidden\" name=\"scope\" value=\"" + escape_html(scope) + "\">"
    body += "<input type=\"hidden\" name=\"state\" value=\"" + escape_html(state) + "\">"
    body += "<input type=\"hidden\" name=\"code_challenge\" value=\"" + escape_html(code_challenge) + "\">"
    body += "<input type=\"hidden\" name=\"code_challenge_method\" value=\""
    body += escape_html(code_challenge_method) + "\">"
    body += "<button type=\"submit\" class=\"btn btn-primary btn-block\">Allow</button>"
    body += "</form>"
    body += "<form method=\"post\" action=\"" + escape_html(prefix + "/authorize") + "\">"
    body += "<input type=\"hidden\" name=\"decision\" value=\"deny\">"
    body += "<input type=\"hidden\" name=\"client_id\" value=\"" + escape_html(client_id) + "\">"
    body += "<input type=\"hidden\" name=\"redirect_uri\" value=\"" + escape_html(redirect_uri) + "\">"
    body += "<input type=\"hidden\" name=\"scope\" value=\"" + escape_html(scope) + "\">"
    body += "<button type=\"submit\" class=\"btn btn-outline btn-block btn-mt\">Deny</button>"
    body += "</form></div></div></body></html>"
    return html(body)


def render_admin(
    prefix: String,
    rows: List[Row],
    flash: String = "",
) raises -> Response:
    var body = _head("OAuth clients - Nova OAuth")
    body += _style()
    body += "</head><body><div class=\"shell wide\">"
    body += "<header class=\"topbar\">"
    body += "<div class=\"brand\"><span class=\"mark\">N</span>"
    body += "<span class=\"brand-name\">Nova OAuth</span></div>"
    body += "<a class=\"link\" href=\"" + escape_html(prefix + "/logout") + "\">Sign out</a>"
    body += "</header><div class=\"card\">"
    body += "<h1>OAuth clients</h1>"
    if flash != "":
        body += "<div class=\"alert alert-info\">" + escape_html(flash) + "</div>"
    body += "<h2>Register a new client</h2>"
    body += "<form method=\"post\" action=\"" + escape_html(prefix + "/clients") + "\">"
    body += "<label for=\"name\">Name</label>"
    body += "<input id=\"name\" name=\"name\" placeholder=\"My application\" required>"
    body += "<label for=\"redirect_uris\">Redirect URIs (comma separated)</label>"
    body += "<input id=\"redirect_uris\" name=\"redirect_uris\" "
    body += "placeholder=\"http://localhost:8080/cb\" required>"
    body += "<label for=\"grant_types\">Grant types (comma separated)</label>"
    body += "<input id=\"grant_types\" name=\"grant_types\" "
    body += "value=\"authorization_code,refresh_token\">"
    body += "<label for=\"scopes\">Allowed scopes (space separated)</label>"
    body += "<input id=\"scopes\" name=\"scopes\" value=\"profile email\">"
    body += "<button type=\"submit\" class=\"btn btn-primary btn-block\">"
    body += "Create client</button></form>"
    body += "<h2>Registered clients</h2>"
    body += "<table><thead><tr><th>Client ID</th><th>Name</th><th>Redirect URIs</th>"
    body += "<th>Scopes</th><th></th></tr></thead><tbody>"
    var any_row = False
    for raw in rows:
        any_row = True
        var row = row_dict(raw, OAuthClient.columns())
        body += "<tr><td><code>" + escape_html(String(row.get("client_id"))) + "</code></td>"
        body += "<td>" + escape_html(String(row.get("name"))) + "</td>"
        body += "<td>" + escape_html(String(row.get("redirect_uris"))) + "</td>"
        body += "<td>" + escape_html(String(row.get("scopes"))) + "</td>"
        body += "<td><form method=\"post\" action=\"" + escape_html(prefix + "/clients/")
        body += String(Int(py=row.get("id"))) + "/delete\" "
        body += "onsubmit=\"return confirm('Delete this client?')\">"
        body += "<button type=\"submit\" class=\"btn btn-danger\">Delete</button>"
        body += "</form></td></tr>"
    if not any_row:
        body += "<tr><td colspan=\"5\" class=\"empty\">No clients yet. "
        body += "Register one above to start the OAuth flow.</td></tr>"
    body += "</tbody></table></div></div></body></html>"
    return html(body)
