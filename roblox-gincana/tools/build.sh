#!/usr/bin/env bash
# Monta o arquivo do jogo em build/gincana.rbxlx.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/maps
if [ -f tools/build-maps.luau ]; then
	lune run tools/build-maps.luau
fi
rojo build -o build/gincana.rbxlx
echo "Pronto: build/gincana.rbxlx"
