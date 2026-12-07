#!/usr/bin/env bash
# Roda todas as verificações que funcionam sem o Roblox Studio.
#   SKIP_SIM=1        pula o simulador de partidas (uns 2 a 3 min)
#   SKIP_TYPECHECK=1  pula a conferência de tipos (uns 45 s; a primeira vez compila por uns 3 min)
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$PATH"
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
# Tipos de src/ contra a API do Roblox (tools/typecheck/README.md).
if [ -z "${SKIP_TYPECHECK:-}" ]; then
	./tools/typecheck/run.sh
fi
# Partidas completas com o código real do jogo, sem física (tools/sim/README.md).
if [ -z "${SKIP_SIM:-}" ]; then
	lune run tools/sim/run.luau | tail -1
fi
echo "Tudo certo."
