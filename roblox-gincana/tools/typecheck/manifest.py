# Gera o manifesto do verificador: caminho no jogo (game/...) <TAB> arquivo, seguindo default.project.json.
import os, sys

ROOTS = [
    ("src/shared", "game/ReplicatedStorage/Shared"),
    ("src/server", "game/ServerScriptService/Server"),
    ("src/client", "game/StarterPlayer/StarterPlayerScripts/Client"),
]

for src, virt in ROOTS:
    for folder, dirs, files in os.walk(src):
        dirs.sort()
        for name in sorted(files):
            if not name.endswith(".luau"):
                continue
            rel = os.path.relpath(folder, src)
            parts = [] if rel == "." else rel.split(os.sep)
            base = name[: -len(".luau")]
            for suffix in (".server", ".client"):
                if base.endswith(suffix):
                    base = base[: -len(suffix)]
            if base != "init":
                parts.append(base)
            sys.stdout.write("/".join([virt] + parts) + "\t" + os.path.abspath(os.path.join(folder, name)) + "\n")
