#!/usr/bin/env bash
# Roda todas as verificações que funcionam sem o Roblox Studio.
set -euo pipefail
cd "$(dirname "$0")/.."
./tools/build.sh
lune run tools/validate-maps.luau
# Rota e obstáculos de cada mapa, e as imagens de vista de cima (Equipe 1).
if [ -f tools/maplib/check.luau ]; then
	lune run tools/maplib/check.luau
fi
if [ -f tools/maplib/topview.luau ]; then
	lune run tools/maplib/topview.luau
fi
lune run tests/run.luau
lune run tools/check-syntax.luau
echo "Tudo certo."
