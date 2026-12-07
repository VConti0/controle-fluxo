#!/usr/bin/env bash
# Monta o arquivo do jogo em build/gincana.rbxlx.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/maps
lune run tools/build-maps.luau
rojo build -o build/gincana.rbxlx
echo "Pronto: build/gincana.rbxlx"
