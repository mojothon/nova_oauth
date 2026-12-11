#!/usr/bin/env bash
# tests/run_tests.sh — build and run the nova_oauth TestClient suite.
# Invoked by: pixi run test
set -euo pipefail
cd "$(dirname "$0")/.."

ENV=".pixi/envs/default"
ENV_DIR="$(pwd)/$ENV"
export PATH="$ENV_DIR/bin:$PATH"
export MODULAR_HOME="$ENV_DIR/share/max"
# Mojo 1.2 的 std.python 运行时用 dlopen 按名加载 libpython3.14.so.1.0;
# 链接期 RUNPATH 不足以覆盖 dlopen,需把 env/lib 放进 LD_LIBRARY_PATH,
# 否则首次 Python.evaluate 可能报 PyRun_SimpleString symbol not found。
export LD_LIBRARY_PATH="$ENV_DIR/lib:${LD_LIBRARY_PATH:-}"

BIN=/tmp/nova_oauth_test_oauth

echo "==> building tests/test_oauth.mojo"
# ⚠️ 必须补 -L/-lpython3.14/-lsqlite3:nova 5.0.2 的 SQLiteFFIDriver 走原生
# libsqlite3,HTTP 核心直接调 CPython C-API。先删旧产物:否则编译挂了也会拿
# 上一次留下的二进制继续跑(假绿)。
rm -f "$BIN"
"$ENV/bin/mojo" build -I src tests/test_oauth.mojo -o "$BIN" \
    -Xlinker -L"$ENV_DIR/lib" -Xlinker -lpython3.14 -Xlinker -lsqlite3

echo ""
"$BIN"

echo ""
echo "All tests passed."
