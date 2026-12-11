"""``introspect`` (RFC 7662) and ``revoke`` (RFC 7009) endpoints."""

from nova.core.request import NovaRequest
from nova.http.responses import Response, json

from nova_oauth.auth import find_token, revoke_access_token, revoke_refresh_token
from nova_oauth.store import now


def introspect_endpoint(req: NovaRequest) raises -> Response:
    var f = req.form()
    var token = f.get("token")
    var rec = find_token(token)
    if rec is None or rec.value().revoked == 1 or rec.value().expires_at < now():
        return json("{\"active\": false}", 200)
    var t = rec.value()
    var body = (
        "{\"active\": true,\"client_id\":\"" + t.client_id
        + "\",\"user_id\":" + String(t.user_id)
        + ",\"scope\":\"" + t.scope
        + "\",\"exp\":" + String(t.expires_at)
        + ",\"token_type\":\"" + t.token_type + "\"}"
    )
    return json(body, 200)


def revoke_endpoint(req: NovaRequest) raises -> Response:
    var f = req.form()
    var token = f.get("token")
    revoke_access_token(token)
    revoke_refresh_token(token)
    return json("{}", 200)
