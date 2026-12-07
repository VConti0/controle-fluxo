#!/usr/bin/env bash
# Confere os tipos de src/ contra a API do Roblox, sem o Studio.
#
# Usa o verificador de tipos do próprio Luau (crate luau-analyze, do crates.io) com três ajustes
# (luau-analyze.patch): limites maiores para aceitar as definições do Roblox, `require` por caminho
# de instância (script.Parent.X, game:GetService(...).X) e estreitamento por IsA. As definições de
# tipos da API vêm do projeto luau-lsp e ganham sobrecargas por classe (augment-defs.py).
#
# A primeira execução baixa e compila tudo em build/typecheck (uns 3 minutos); as seguintes levam
# menos de um minuto. Precisa de cargo, python3, patch e curl.
set -euo pipefail
cd "$(dirname "$0")/../.."
export PATH="$HOME/.cargo/bin:$PATH"

HERE=tools/typecheck
WORK=build/typecheck
CRATE=luau-analyze-0.0.1
DEFS_URL=https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
BIN=$WORK/cli/target/release/typecheck

mkdir -p "$WORK"

if [ ! -x "$BIN" ] || [ "$HERE/luau-analyze.patch" -nt "$BIN" ] || [ "$HERE/src/main.rs" -nt "$BIN" ]; then
	echo "typecheck: compilando o verificador (só na primeira vez)..."
	rm -rf "$WORK/fetch" "$WORK/luau-analyze" "$WORK/cli"
	mkdir -p "$WORK/fetch/src" "$WORK/cli/src"
	printf '[package]\nname = "fetch"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nluau-analyze = "=0.0.1"\n' > "$WORK/fetch/Cargo.toml"
	echo 'fn main() {}' > "$WORK/fetch/src/main.rs"
	(cd "$WORK/fetch" && cargo fetch --quiet)
	SRC=$(ls -d "$HOME"/.cargo/registry/src/*/"$CRATE" | head -1)
	cp -r "$SRC" "$WORK/luau-analyze"
	rm -f "$WORK/luau-analyze/Cargo.toml.orig"
	patch -s -p1 -d "$WORK/luau-analyze" < "$HERE/luau-analyze.patch"
	printf '[package]\nname = "typecheck"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nluau-analyze = { path = "../luau-analyze" }\n' > "$WORK/cli/Cargo.toml"
	cp "$HERE/src/main.rs" "$WORK/cli/src/main.rs"
	(cd "$WORK/cli" && cargo build --release --quiet)
fi

if [ ! -s "$WORK/defs/globalTypes.d.luau" ]; then
	mkdir -p "$WORK/defs"
	curl -fsSL "$DEFS_URL" -o "$WORK/defs/globalTypes.d.luau"
fi
if [ ! -s "$WORK/augmented.d.luau" ] || [ "$HERE/augment-defs.py" -nt "$WORK/augmented.d.luau" ]; then
	python3 -I "$HERE/augment-defs.py" "$WORK/defs/globalTypes.d.luau" "$WORK/augmented.d.luau" > /dev/null
fi

python3 "$HERE/manifest.py" > "$WORK/manifest.tsv"
"$BIN" "$WORK/augmented.d.luau" "$WORK/manifest.tsv" > "$WORK/saida.txt" 2> /dev/null || true
python3 "$HERE/filter.py" "$WORK/manifest.tsv" "$WORK/saida.txt"
