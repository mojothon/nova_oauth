#!/usr/bin/env bash
# End-to-end smoke test for the nova_oauth demo server.
#
# Exercises: login → client create → authorize (consent) → code →
# token (authorization_code) → /me (Bearer) → refresh → introspect →
# revoke.  Exits non-zero on the first failed step.
set -u

cd "$(dirname "$0")/.."

# 自包含:二进制缺失时先构建,避免"忘了 build 就跑 smoke"导致的假失败。
if [ ! -x ./oauth_demo ]; then
  echo "==> oauth_demo missing, building it first"
  bash scripts/build_oauth_demo.sh || exit 1
fi

BASE=http://127.0.0.1:8080
JAR=$(mktemp)
DB=oauth.db
LOG=/tmp/oauth_demo.log
rm -f "$DB" "$JAR"

step() { echo "== $1"; }
fail() { echo "FAIL: $1"; kill "$SRV" 2>/dev/null; rm -f "$JAR"; exit 1; }
ok() { echo "ok: $1"; }

# 二进制内嵌 pixi python:导出 env 的 CONDA_PREFIX / MODULAR_HOME /
# PATH 才能定位 site-packages(如 bcrypt)
env CONDA_PREFIX="$(pwd)/.pixi/envs/default" \
  MODULAR_HOME="$(pwd)/.pixi/envs/default/share/max" \
  PATH="$(pwd)/.pixi/envs/default/bin:$PATH" \
  ./oauth_demo >"$LOG" 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null; rm -f "$JAR"' EXIT
for _ in $(seq 1 40); do
  curl -s -o /dev/null "$BASE/oauth/login" && break
  sleep 0.25
done

# 1. login
step "login"
curl -s -c "$JAR" -b "$JAR" -o /dev/null \
  -d "username=admin&password=admin&next=/oauth/clients" \
  "$BASE/oauth/login" || fail "login request"
curl -s -b "$JAR" -o /dev/null -w "%{http_code}" "$BASE/oauth/clients" | grep -q 200 \
  && ok "session persists after login" || fail "login did not establish session"

# 2. create client
step "create client"
CREATE=$(curl -s -b "$JAR" -d "name=demo&redirect_uris=http://127.0.0.1:8080/cb&grant_types=authorization_code,refresh_token&scopes=profile,email" "$BASE/oauth/clients")
CID=$(echo "$CREATE" | grep -oP "client_id: \K[a-z0-9]+" | head -1)
SECRET=$(echo "$CREATE" | grep -oP "client_secret: \K[a-z0-9]+" | head -1)
[ -n "$CID" ] && [ -n "$SECRET" ] && ok "client $CID" || fail "could not parse client_id/secret from create response"

# 3. authorize (first grant → consent page)
step "authorize GET (consent)"
curl -s -b "$JAR" \
  "$BASE/oauth/authorize?client_id=$CID&redirect_uri=http://127.0.0.1:8080/cb&response_type=code&scope=profile&state=s1" \
  | grep -q "is requesting access" && ok "consent page rendered" || fail "consent page not rendered"

# 4. authorize POST approve → code
step "authorize POST approve"
LOC=$(curl -s -b "$JAR" -D - -o /dev/null \
  -d "decision=approve&client_id=$CID&redirect_uri=http://127.0.0.1:8080/cb&scope=profile&state=s1" \
  "$BASE/oauth/authorize" | tr -d '\r' | grep -i "^Location:" | cut -d' ' -f2)
CODE=$(echo "$LOC" | grep -oP "code=\K[a-z0-9]+")
[ -n "$CODE" ] && ok "issued code $CODE" || fail "no code in redirect: $LOC"

# 5. token (authorization_code)
step "token grant"
TOK=$(curl -s -d "grant_type=authorization_code&code=$CODE&redirect_uri=http://127.0.0.1:8080/cb&client_id=$CID&client_secret=$SECRET" "$BASE/oauth/token")
AT=$(echo "$TOK" | grep -oP '"access_token":"\K[a-z0-9]+' | head -1)
RT=$(echo "$TOK" | grep -oP '"refresh_token":"\K[a-z0-9]+' | head -1)
[ -n "$AT" ] && ok "access token issued" || { echo "body: $TOK"; fail "no access_token"; }

# 6. /me with Bearer
step "resource server /me"
ME=$(curl -s -H "Authorization: Bearer $AT" "$BASE/me")
echo "$ME" | grep -q '"user_id"' && echo "$ME" | grep -q '"client_id"' && ok "me: $ME" || fail "bad /me: $ME"

# 7. refresh
step "refresh grant"
RT2=$(curl -s -d "grant_type=refresh_token&refresh_token=$RT&client_id=$CID&client_secret=$SECRET" "$BASE/oauth/token")
AT2=$(echo "$RT2" | grep -oP '"access_token":"\K[a-z0-9]+' | head -1)
[ -n "$AT2" ] && ok "rotated refresh token issued" || fail "no token from refresh: $RT2"

# 8. introspect
step "introspect"
IN=$(curl -s -d "token=$AT2" -d "client_id=$CID" -d "client_secret=$SECRET" "$BASE/oauth/introspect")
echo "$IN" | grep -qE '"active"[[:space:]]*:[[:space:]]*true' && ok "introspect active" || fail "introspect not active: $IN"

# 9. revoke + re-introspect
step "revoke"
curl -s -o /dev/null -d "token=$AT2" -d "client_id=$CID" -d "client_secret=$SECRET" "$BASE/oauth/revoke"
IN2=$(curl -s -d "token=$AT2" -d "client_id=$CID" -d "client_secret=$SECRET" "$BASE/oauth/introspect")
echo "$IN2" | grep -qE '"active"[[:space:]]*:[[:space:]]*false' && ok "revoked token now inactive" || fail "token still active after revoke: $IN2"

echo
echo "SMOKE PASS"
