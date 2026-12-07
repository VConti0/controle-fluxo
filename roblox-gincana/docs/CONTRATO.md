# Combinado entre as equipes

Este arquivo é a fronteira entre a Equipe 1 (pista) e a Equipe 2 (sistemas). Uma
equipe só pode contar com o que está escrito aqui sobre o trabalho da outra. Os
nomes usados no código ficam em `src/shared/MapContract.luau`; mudar um exige
mudar o outro, e só o coordenador altera os dois.

## 1. Quem é dono de quê

| Dono | Pastas e arquivos |
|---|---|
| Equipe 1 — Pista | `maps/`, `tools/maplib/`, `src/server/Obstacles/`, `src/client/Obstacles/`, `src/shared/Obstacles/` |
| Equipe 2 — Sistemas | `src/server/Round/`, `src/server/Players/`, `src/server/Data/`, `src/client/UI/`, `src/shared/Net/`, `src/shared/Logic/`, `src/shared/Respawn.luau` |
| Coordenador | `default.project.json`, `src/server/init.server.luau`, `src/client/init.client.luau`, `src/shared/Config.luau`, `src/shared/MapContract.luau`, `tools/build.sh`, `tools/build-maps.luau`, `tools/validate-maps.luau`, `tests/run.luau`, `docs/` |

Cada equipe também cria os testes dos seus módulos puros em `tests/<modulo>.spec.luau`.
Ninguém edita arquivo de outro dono; quem precisa de mudança pede ao coordenador.

## 2. O mapa

Um mapa é um `Model` em `ServerStorage.Maps`. O nome do modelo é o identificador
do mapa (por exemplo `Pier`). Não há scripts dentro do mapa: todo comportamento
vem de etiquetas (CollectionService) e atributos.

### Atributos do modelo

| Atributo | Tipo | Obrigatório | Significado |
|---|---|---|---|
| `DisplayName` | string | sim | Nome mostrado ao jogador |
| `Order` | number | sim | 1 a 10; 0 é o mapa de teste, que não entra na votação |
| `TimeLimit` | number | sim | Limite da rodada em segundos |
| `Difficulty` | number | sim | 1 (fácil) a 5 (difícil) |
| `KillY` | number | sim | Altura, relativa ao StartPad, abaixo da qual o jogador caiu |
| `Gravity` | number | não | Gravidade do mapa; ausente significa 196.2 |

A Equipe 2 grava no modelo, ao carregá-lo, o atributo `RoundStart` (seção 4).

### Posição e orientação

- `PrimaryPart` do modelo é o StartPad, sem rotação. A Equipe 2 posiciona o mapa
  com `map:PivotTo(CFrame.new(Config.MAP_ORIGIN))`.
- A pista começa no StartPad e sai dele no sentido +Z.
- Como o mapa é movido depois de criado, um obstáculo nunca usa coordenada
  absoluta: todo movimento parte da posição da peça no momento da ativação.

### Peças obrigatórias

| Etiqueta | Quantas | Regras |
|---|---|---|
| `StartPad` | 1 | Piso de largada. `Anchored`, com colisão, no mínimo 40 × 24 studs (X × Z) para caber 50 jogadores |
| `StartGate` | 0 ou mais | Barreiras que seguram os jogadores na contagem. A Equipe 2 as torna atravessáveis e invisíveis na largada |
| `Checkpoint` | 1 ou mais | Piso de checkpoint, dentro da pasta `Checkpoints`. Atributo `Index` de 1 a N, sem buracos. `Anchored`, com colisão, ocupa toda a largura da pista e tem no mínimo 8 studs de profundidade. O jogador reaparece em cima dele |
| `Finish` | 1 | Piso de chegada. `Anchored`, com colisão, ocupa toda a largura da pista |
| `Kill` | 0 ou mais | Peça que derruba quem encosta (água, lava), dentro da pasta `KillZones`. É um `Part` de forma `Block` com `CanTouch = true` |
| `Obstacle` | 0 ou mais | Raiz de um obstáculo, dentro da pasta `Obstacles`. Atributo `Type` (string) diz qual; os demais atributos são definidos pela Equipe 1 |

Os 14 studs acima de cada `Checkpoint` e do `Finish` são a área de detecção: o
caminho do jogador passa por ela e nada sólido a tampa.

Pastas dentro do modelo: `Geometry` (chão, paredes, enfeites), `Checkpoints`,
`Obstacles`, `KillZones`. O StartPad e o Finish ficam direto no modelo.

### Opcionais, da Equipe 1

- Um filho `Theme` (`Configuration`) guarda a iluminação do mapa: atributos com
  os nomes das propriedades de `Lighting` e, se houver, um filho `Atmosphere`. A
  Equipe 1 aplica em `Obstacles.start` e restaura em `Obstacles.stop`. A Equipe 2
  não mexe em `Lighting` durante a rodada.
- Atributos que começam com `Route` nas peças (`RouteStep`, `RouteSweep`,
  `RouteLaunch`, `RouteRamp`, `RouteVolume`) servem só ao validador de travessia.
  A Equipe 2 os ignora e ninguém os remove.

### Limites

- Largura mínima da pista: 24 studs. Com 50 jogadores, passagem mais estreita só
  em trechos com alternativa ao lado.
- Até 1500 peças por mapa e até 40 obstáculos com física simulada no servidor.
  Os números são um ponto de partida; quem precisar de mais avisa o coordenador.

## 3. Cair

Nenhum obstáculo mata nem teleporta jogador por conta própria. Tudo que derruba
chama a mesma função, de propriedade da Equipe 2:

```lua
local Respawn = require(ReplicatedStorage.Shared.Respawn)
Respawn.fall(character, "Sweeper") -- o segundo argumento é o motivo, para estatística
```

- Pode ser chamada no servidor (qualquer personagem) ou no cliente (só o próprio
  personagem; chamadas para outros são ignoradas).
- A Equipe 2 decide o que acontece: efeito, volta ao último checkpoint, contagem.
- Peças com a etiqueta `Kill` e a altura `KillY` são tratadas pela Equipe 2. A
  Equipe 1 só chama `Respawn.fall` para obstáculos.

## 4. Ciclo de vida dos obstáculos

A Equipe 1 entrega dois módulos:

```lua
-- Servidor: ServerScriptService.Server.Obstacles
Obstacles.start(map: Model)  -- o mapa já está posicionado dentro do Workspace
Obstacles.stop(map: Model)   -- chamada antes de o mapa ser destruído

-- Cliente: Client.Obstacles
Obstacles.init()             -- chamada uma vez; liga-se sozinho às peças etiquetadas que surgirem no Workspace
```

O mapa da rodada fica em `Workspace.Arena`. A Equipe 2 chama `start` logo depois
de posicionar o mapa e `stop` antes de destruí-lo. Antes de chamar `start`, ela
grava no modelo o atributo `RoundStart` com `workspace:GetServerTimeNow()`.
Obstáculo cíclico calcula sua posição a partir desse instante, para todos os
jogadores verem a mesma coisa. `RoundStart` é o carregamento do mapa, alguns
segundos antes da largada; o instante da largada fica em
`ReplicatedStorage.RoundState`, atributo `RaceStartAt`.

A gravidade do mapa (`Gravity`) vale para o servidor inteiro enquanto o mapa
está carregado, lobby incluído.

Peças de mapas guardados em `ServerStorage` não se movem; só o que está dentro
do `Workspace` fica ativo.

## 5. Jogadores

- Se os jogadores colidem entre si depende da variação da rodada, controlado pela
  Equipe 2 por grupos de colisão. A Equipe 1 não assume nenhum dos dois casos:
  a pista precisa funcionar com 50 jogadores que se atravessam e com 50 que se
  bloqueiam. Obstáculos colidem com jogadores normalmente.
- Os personagens usam os grupos de colisão `PlayersGhost`, `RacersGhost` e
  `RacersSolid`, e os três colidem com `Default`. Um obstáculo que use grupo de
  colisão próprio precisa colidir com os três. A troca de grupo só acontece
  entre rodadas.
- O personagem usa velocidade 16 studs/s e pulo por altura (`JumpHeight` de
  7,2 studs, não `JumpPower`), fixados em `default.project.json`. Ninguém muda
  esses valores durante a corrida. Com gravidade menor o pulo fica mais longo,
  não mais alto. A Equipe 1 dimensiona os vãos para isso.
- Só a Equipe 2 cria ou troca grupos de colisão.

## 6. Lógica testável

Regra que não depende do Roblox (pontuação, classificação, votação, duplas,
geometria de mapa) fica em módulo puro, sem `game:GetService`, para rodar nos
testes daqui com `lune run tests/run.luau`. Módulo puro da Equipe 2 fica em
`src/shared/Logic/`; da Equipe 1, em `tools/maplib/` ou `src/shared/Obstacles/`.

## 7. Verificação

- `./tools/check.sh` roda tudo: gera os mapas e o arquivo do jogo, confere cada
  mapa contra a seção 2, confere rota e obstáculos (quando o validador da Equipe 1
  existir), roda os testes e compila todos os arquivos.
- Os testes ficam em `tests/` ou em `tools/maplib/tests/`, em arquivos
  `*.spec.luau`; `lune run tests/run.luau` roda os dois lugares.
- Um mapa só é entregue se `./tools/check.sh` passar.
