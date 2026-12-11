#!/usr/bin/env bash
# Build the demo server binary (oauth_demo).
#
# Nova's HTTP server core (nova::http::http3) calls the CPython C-API
# (PyGILState_Ensure/Release) directly, so the executable must link against
# libpython.  `mojo build` never adds libpython by itself (Mojo's own Python
# interop resolves libpython via dlopen at runtime) and exposes no linker
# flags, so we shim `ld` on PATH to append the pixi environment's libpython.
set -euo pipefail
cd "$(dirname "$0")/.."

PIXI=.pixi/envs/default
export MODULAR_HOME=${MODULAR_HOME:-"$(pwd)/.pixi/envs/default/share/max"}
LIBPY=$(ls "$PIXI"/lib/libpython3.*.so 2>/dev/null | head -1 || true)
if [ -z "${LIBPY:-}" ]; then
  echo "libpython not found under $PIXI/lib — is 'python' installed in the env?" >&2
  exit 1
fi
LIBPY_LINK=-l$(basename "${LIBPY%.so}" | sed 's/^lib//')
LIBPY_DIR=$(pwd)/"$PIXI"/lib

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT
cat > "$WORKDIR/ld" <<EOF
#!/bin/bash
# ⚠️ 补 -lsqlite3:nova 5.x 的 SQLiteFFIDriver 走原生 libsqlite3,
# 不加会在链接期报 undefined reference to sqlite3_*。
exec /usr/bin/ld "\$@" -L"$LIBPY_DIR" $LIBPY_LINK -lsqlite3 -rpath "$LIBPY_DIR"
EOF
chmod +x "$WORKDIR/ld"

if command -v mojo >/dev/null 2>&1; then
  MOJO=mojo
else
  MOJO="$PIXI/bin/mojo"
fi
# ⚠️ 根目录若残留**旧编译器**生成的 nova_oauth.mojoc,`mojo build main.mojo` 会
# 直接段错误(编译器会扫入口文件所在目录并加载它,版本不符即崩;不是缺符号,
# 所以报错完全指不到真正原因)。每次构建前用当前编译器重新生成,顺带保证
# 发布用的预编译包与工具链一致。
"$MOJO" precompile src/nova_oauth -o nova_oauth.mojoc 2>/dev/null || true

PATH="$WORKDIR:$PATH" "$MOJO" build main.mojo -o oauth_demo -I src
echo "built ./oauth_demo"
