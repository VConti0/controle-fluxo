# Lê a saída do verificador e separa o que é limite da ferramenta do que é erro de verdade.
# Uso: filter.py <manifesto.tsv> <saida.txt>   (sai com 1 se sobrar erro)
#
# O que é descartado, e por quê:
# - "Key 'X' not found in class ..." quando X é um script ou pasta do projeto: o verificador não
#   conhece a árvore do jogo (o Studio conhece), então todo acesso a filho por nome cai aqui.
# - "Instance? could be nil" em linha com script.Parent: Parent é opcional no tipo, nunca num script.
# - "only returns 1 value, but 2 are required" em linha com pcall: pcall de função sem retorno.
import os, re, sys

manifest, output = sys.argv[1], sys.argv[2]
names = set()
for line in open(manifest):
    names.update(line.split("\t")[0].split("/"))

cwd = os.getcwd() + os.sep
sources = {}

def source_line(path, number):
    if path not in sources:
        try:
            sources[path] = open(path).read().split("\n")
        except OSError:
            sources[path] = []
    lines = sources[path]
    return lines[number - 1] if 0 < number <= len(lines) else ""

kept, dropped, keeping = [], 0, False
for line in open(output):
    line = line.rstrip("\n")
    head = re.match(r"^(.*?):(\d+):(\d+): (erro|aviso): (.*)$", line)
    if not head:
        # linhas de continuação ("caused by: ...") acompanham o erro anterior
        if keeping and line.strip() and not re.match(r"^\d+ erro\(s\)", line):
            kept.append("    " + line)
        continue
    path, number, message = head.group(1), int(head.group(2)), head.group(5)
    text = source_line(path, number)
    key = re.search(r"Key '(\w+)' not found in class '\w+'", message)
    noise = (
        (key is not None and key.group(1) in names)
        or ("'Instance?' could be nil" in message and "script.Parent" in text)
        or ("only returns 1 value, but 2 are required" in message and "pcall(" in text)
    )
    keeping = not noise
    if noise:
        dropped += 1
    else:
        kept.append(line.replace(cwd, ""))

for line in kept:
    print(line)
errors = sum(1 for line in kept if ": erro: " in line)
warnings = sum(1 for line in kept if ": aviso: " in line)
print(f"tipos: {errors} erro(s), {warnings} aviso(s); {dropped} descartado(s) por limite da ferramenta")
sys.exit(1 if errors else 0)
