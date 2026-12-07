# Gincana de Travessia (Roblox)

Corrida de obstáculos para 1 a 50 jogadores, com 10 mapas.

- Modos de jogo: [docs/MODOS.md](docs/MODOS.md)
- Plano e etapas da gincana: [docs/PLANO.md](docs/PLANO.md)
- Combinado entre as equipes (formato do mapa): [docs/CONTRATO.md](docs/CONTRATO.md)
- O que é testado sem o Studio: [docs/TESTES.md](docs/TESTES.md)

## Gerar o jogo

Precisa de [Rojo](https://rojo.space) 7 e [Lune](https://lune-org.github.io/docs) 0.11.

```sh
./tools/build.sh    # gera build/gincana.rbxlx
./tools/check.sh    # gera e roda todas as verificações (mapas, testes, sintaxe, tipos, simulador)
```

Abra `build/gincana.rbxlx` no Roblox Studio e aperte Play.

## Pastas

| Pasta | Conteúdo |
|---|---|
| `src/shared` | Código usado por servidor e cliente |
| `src/server` | Código do servidor |
| `src/client` | Código do jogador |
| `maps` | Um arquivo por mapa; cada um descreve a pista em código |
| `tools` | Geração dos mapas, validador e montagem do arquivo do jogo |
| `tests` | Testes que rodam sem o Roblox |
