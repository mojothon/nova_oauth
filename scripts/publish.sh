#!/usr/bin/env bash
# Publish nova_oauth to the prefix.dev mojo-force channel.
# Requires PREFIX_API_KEY in the environment.
set -euo pipefail
cd "$(dirname "$0")/.."

CHANNEL="mojo-force"
# ⚠️ 必须 sort -V:字符串排序会让 0.9.0 赢过 0.10.0(and 3.1.0 输给 0.9.0),
# 于是"只传最高版本"会传错。
PKG="$(find output -name '*.conda' | sort -V | tail -1)"
if [ -z "$PKG" ]; then
  echo "no package found under output/; run: pixi run build" >&2
  exit 1
fi

echo "uploading: $PKG -> $CHANNEL"
rattler-build upload prefix --channel "$CHANNEL" "$PKG"
echo "done"
