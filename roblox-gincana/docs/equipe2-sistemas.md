# Equipe 2 — Sistemas: especificação

Documento do líder da Equipe 2 para Sonnet 1 (servidor e lógica) e Sonnet 2 (tela e dados). Vale junto
com `docs/PLANO.md`, `docs/MODOS.md` e `docs/CONTRATO.md` (vinculante; se divergir, vale o contrato).
Vocabulário: **modo** = um jogo inteiro no mesmo lugar (Gincana é o modo 1); **variação** = conjunto de
regras de uma rodada da Gincana (`variant` no código).

## 0. Convenções

- `--!strict` em todo arquivo novo; identificadores em inglês; comentários e textos de tela em pt-BR.
- **Módulo puro** (`src/shared/Logic/*.luau` e `src/shared/Net/State.luau`): sem `game`, `script`,
  `workspace`, `task`, `Vector3`, `CFrame`, `Random`, `tick` e **sem `require`** (no Lune não existe
  `require` por instância, e `Config.luau` quebra no Lune porque usa `Vector3` — conferido aqui). Tempo,
  números de configuração e sorteio (`rng: (min: number, max: number) -> number`) entram por parâmetro.
  Tipos compartilhados são redeclarados localmente (tipagem estrutural). Só `math`, `table`, `string`.
- Testes: `tests/<modulo>.spec.luau` por módulo puro, no formato de `tests/contract-check.spec.luau`,
  com `require("../src/shared/Logic/<Modulo>")`.
- Relógio: `workspace:GetServerTimeNow()` em tudo que vai ao cliente; o cliente calcula contagens com o
  mesmo relógio (nunca replicar "segundos restantes").
- Chamada a código de outra equipe ou E/S: sempre em `pcall`, com `warn("[Gincana] ...")`.
- **Nada assume que todo jogador do servidor está na corrida.** Quem corre é marcado por `InRace`;
  tela, classificação, colisão, queda e dados olham esse atributo ou a lista da rodada, nunca
  `Players:GetPlayers()` inteiro (exceto para limpar atributos).

## 1. Máquina de rodada

### 1.1 Entrar na gincana (participação opcional)

**Botão "Entrar na gincana"** (vira "Sair da gincana") que liga o atributo `Queued` via `SetQueued(bool)`
(`src/server/Players/Queue.luau`). Igual no celular, sem física, sem 50 pessoas disputando uma área. Não
área/fila no chão do lobby: exigiria detecção de posição, aglomera e briga com o lobby de outros modos.
- `Queued` começa `false` e **continua ligado entre rodadas**; desliga com "Sair" ou com
  `Queue.set(player, false)` no servidor (API para o lobby de modos).
- A foto da largada (`Loading`) leva só quem tem `Queued=true` e `HumanoidRootPart`. Desligar `Queued`
  durante a corrida não tira da corrida atual; vale para a próxima.
- **Ninguém na fila**: fica em `Waiting`, nenhum mapa carregado; tela: "Ninguém na gincana — aperte
  Entrar". Fila esvaziou no `Intermission` → volta a `Waiting`.

### 1.2 Fases

`src/server/Round/RoundService.luau`: laço sequencial numa `task.spawn` (mais legível que tabela de
transições; as contas ficam nos módulos puros). Cada rodada roda em `pcall`; erro → `warn`, limpeza
(1.6), espera 5 s, recomeça.

| Fase | Entra quando | Dura | O que acontece |
|---|---|---|---|
| `Waiting` | fila com menos de `MIN_PLAYERS` (1) | até alguém entrar | nada; `PhaseEndsAt = 0` |
| `Intermission` | fila ≥ `MIN_PLAYERS` | `INTERMISSION_SECONDS` (20) | `chooseVariant()`, escolha do mapa (E1 fixo, E2 votação), convites de dupla |
| `Loading` | fim do intervalo | até todos confirmarem ou `MAP_READY_TIMEOUT` (6 s) | carrega mapa, foto da largada, inscrições, colisão, espera `MapReady` |
| `Countdown` | fim do Loading | `COUNTDOWN_SECONDS` (3) | corredores no StartPad, presos; tela 3, 2, 1 |
| `Racing` | fim da contagem | até o prazo | portões somem, soltos, checkpoints e chegada valem |
| `Results` | fim da corrida | `RESULTS_SECONDS` (10) | pontos, resultado enviado, registro da rodada |
| (limpeza) | fim do Results | instante | corredores ao lobby, mapa destruído → `Intermission` ou `Waiting` |

Prazo: `deadline = min(RaceStartAt + TimeLimit, FirstFinishAt + FINISH_GRACE_SECONDS)` (`Race.deadline`).
Termina antes se todas as inscrições chegaram ou não sobrou corredor conectado sem chegar
(`Race.isOver`). "Primeiro chega" = o primeiro **jogador** a cruzar (é o que a tela mostra).

Casos de borda:
- **Entrou no servidor ou na fila no meio da rodada**: fica no lobby com `InRace=false`; tela: "Rodada em
  andamento — você entra na próxima". Não entra na corrida corrente (justo e simples).
- **Saiu do servidor**: `Race.leave(userId)`; some do resultado de tela (fica no registro com
  `left=true`); parceiro de dupla segue como inscrição de 1. Sem corredores restantes → `Results`.
- **1 corredor**: rodada normal, corrida contra o relógio, pontua.
- **Ninguém chegou**: termina no `TimeLimit`; todos "não chegou", ordenados por checkpoint; ninguém pontua.
- **Personagem recarregado de corredor**: `CharacterAdded` → `task.defer` → em `Countdown`, vaga e
  preso; em `Racing`, `Respawn.fall(character, "Respawn")`.
- **Botão "Redefinir"** (cliente): quando `InRace` vira `true`, `StarterGui:SetCore("ResetButtonCallback",
  bindable)` (tentativas em `pcall`: falha se chamado cedo) e o bindable chama `Respawn.fall(c, "Reset")`;
  quando vira `false`, `SetCore("ResetButtonCallback", true)` devolve o padrão aos outros modos.

### 1.3 Variação e mapa

- `src/server/Round/VariantSelector.luau`: `chooseVariant(): string` — **único ponto de decisão da
  variação**. Hoje devolve `Config.DEFAULT_VARIANT`; depois pode virar votação, rodízio ou servidor por
  variação sem tocar no `RoundService`. Chamada no início do `Intermission`; o id passa por
  `Variants.get` (desconhecido → padrão com `warn`); fica congelada até a limpeza e é replicada.
- `src/server/Round/MapSelector.luau`: `chooseMap(): string`. E1: `Config.FIXED_MAP` se não vazio e
  existir em `ServerStorage.Maps`; senão o de menor `Order ≥ 1`; senão o de `Order 0`. E2: votação.

### 1.4 Carga do mapa (`src/server/Round/MapLoader.luau`)

`MapLoader.load(name)`: `ServerStorage.Maps[name]:Clone()` → `map:PivotTo(CFrame.new(Config.MAP_ORIGIN))`
**antes** de entrar no Workspace → `map.Parent = Workspace.Arena` (pasta criada pelo servidor) →
`workspace.Gravity = map:GetAttribute("Gravity") or 196.2` → `map:SetAttribute("RoundStart",
workspace:GetServerTimeNow())` → `Obstacles.start(map)` → lê StartPad, checkpoints por `Index` (1..N),
Finish, peças `Kill`, `KillY`, `TimeLimit`, `DisplayName`; monta zonas (2.1) e pontos (2.2).
`MapLoader.unload(map)`: `Obstacles.stop(map)` → `map:Destroy()` → `workspace.Gravity = 196.2`.

Obstáculos ausentes não quebram nada: `script.Parent.Parent:FindFirstChild("Obstacles")`
(`ServerScriptService.Server.Obstacles`); se for `ModuleScript`, `pcall(require, mod)` uma vez; se a API
tiver `start`/`stop`, chamar com `pcall(api.start, map)`; qualquer falha só gera `warn`.

### 1.5 Largada

- `Loading`: foto da largada (1.1) → `InRace=true` nos corredores → `Entries.build` (3.2) →
  `Collision.apply(corredores, variant.playersCollide)` (3.1) → espera `MapReady` de cada corredor ou o
  timeout (ninguém pode ser posto num StartPad que o cliente ainda não recebeu).
- `Countdown`: `StartGrid.slots(...)` dá as vagas; ordem sorteada (Fisher-Yates com `rng`), dupla em
  vagas vizinhas. Para cada corredor: `root.Anchored = true` e
  `character:PivotTo(CFrame.lookAt(p, p + Vector3.zAxis))` com `p = (pad.CFrame * CFrame.new(x,
  pad.Size.Y/2 + 3, z)).Position`. Prender a raiz segura o personagem mesmo sem chão no cliente e com ou
  sem `StartGate`.
- `Racing`: `root.Anchored = false`; cada `StartGate` com `CanCollide=false`, `Transparency=1`;
  `RaceStartAt = workspace:GetServerTimeNow()`.

`StartGrid.slots(padX, padZ, count, spacing, minSpacing, margin)`: grade centrada no espaço local do pad,
colunas em X, primeira linha mais perto de +Z. `START_SPACING = 4`, margem 2: pad de 40 × 24 → 10 × 6 =
60 vagas, o que cabe 50 **mesmo colidindo** (personagem R15 tem ~2 studs de ombro a ombro na parte que
colide; 4 studs evitam nascer encostado, que arremessa). Se não couber, reduz de 0,5 em 0,5 até
`START_MIN_SPACING` (3); se ainda não couber, repete vagas a 4 studs de altura (só em pad fora do
contrato).

### 1.6 Fim, registro da rodada e limpeza

`Results`: `Race.toRecord` → `Scoring` (3.4) → `RaceResults:FireAllClients(payload)` → ganchos
`RoundService.onRoundFinished(callback)` (cada um em `pcall`). O **registro da rodada** é o único
resultado que sai da máquina, puro (só números, strings, booleanos), para estatística, dados salvos e um
futuro ranking:
```lua
type RoundRecord = { v: number, mode: string ("Gincana"), variantId: string, mapName: string,
	roundId: number, startedAt: number, endedAt: number, participants: number, -- inscrições na largada
	entries: { { userIds: { number }, place: number (0 = não chegou), time: number (-1 = não),
		finished: boolean, checkpoint: number, left: boolean } } }
```
Limpeza (só nos corredores da rodada): `root.Anchored=false`, `PivotTo` para `Workspace.Lobby.Spawn`
(±8 studs em X/Z, 4 acima), `Collision.reset(corredores)`, zera atributos de corrida; `MapLoader.unload`;
`RoundState.MapName = ""`.

## 2. Checkpoints, queda e retorno

### 2.1 Detecção: varredura de posições no servidor

`src/server/Round/RaceTracker.luau` em `RunService.Heartbeat` com acumulador, `TRACK_HZ` (10) vezes por
segundo, só em `Racing`. Para cada corredor que não chegou: `root.Position` em espaço local de cada zona
(`zone.cframe:PointToObjectSpace`) e teste do **segmento amostra anterior → atual** contra as caixas de
todos os checkpoints de índice maior que o atual e da chegada (`Geometry.segmentHitsBox`, teste de lajes,
devolve `frac` ou `nil`; segmento que começa dentro conta). Zona = peça estendida para cima: centro
`part.CFrame * CFrame.new(0, CHECKPOINT_ZONE_HEIGHT/2, 0)`, meia-altura `Size.Y/2 + ZONE_HEIGHT/2`.
Tempo do cruzamento interpolado: `tPrev + frac * (tNow - tPrev)`.

Por quê: custo previsível (50 × ~11 caixas × 10 Hz ≈ 5.500 testes/s), sem física, já é a validação do
servidor, e o segmento pega quem passa voando. Não `Touched` no servidor: irregular com 50 corpos.

### 2.2 Validação contra trapaça (pura, em `Race`)

- Pontos: StartPad = 0, checkpoints 1..N, Finish = N+1. Cruzar `j > atual` vale se
  `t - tRef ≥ dist(ponto atual, ponto j) / ANTI_CHEAT_MAX_SPEED - ANTI_CHEAT_LAG_SECONDS` (linha reta é o
  mínimo possível). Pular checkpoint com tempo plausível é aceito: perder uma detecção nunca pode impedir
  um honesto de chegar. Chegada: mesma regra.
- Recusa → `"suspect"`: ignora a amostra, `warn` com nome e números, sem punição. Como o jogador continua
  na zona (≥ 8 studs de fundo) nas amostras seguintes, atraso de rede só adia a contagem. 60 studs/s
  (~4× a corrida) e 1 s de folga protegem o honesto.
- Nada conta fora de `Racing`; o servidor nunca usa tempo vindo do cliente.

### 2.3 `Respawn` (`src/shared/Respawn.luau`, servidor e cliente)

```lua
Respawn.fall(character: Model, reason: string)        -- contrato; servidor ou cliente
Respawn.initServer() / Respawn.initClient()             -- coordenador chama
Respawn.onFall(cb: (player: Player, reason: string) -> ())  -- servidor; RaceTracker usa
Respawn.onLocalFall(cb: (reason: string) -> ())             -- cliente; a tela usa no efeito
Respawn.targetCFrame(player: Player): CFrame?               -- mesma conta nos dois lados
```
`targetCFrame` lê só atributos do `Player` (escritos pelo servidor) e `Workspace.Arena`:
`InRace=false` → `nil` (**fora da corrida `fall` não faz nada**: outros modos não são afetados);
`Finished` → em cima do Finish; senão `RespawnIndex` (0 = StartPad, k = checkpoint k): topo da peça + 3,
deslocamento aleatório em X local de até `±(Size.X/2 - 4)`, virado no plano XZ para o próximo ponto
(StartPad: +Z).

**Cliente** `fall`: ignora se `character ~= LocalPlayer.Character`, se `targetCFrame` é `nil`, se a fase é
`Countdown`, ou se a última queda foi há menos de `FALL_COOLDOWN_SECONDS` (1). Senão: `humanoid.Sit=false`,
zera `AssemblyLinearVelocity`/`AssemblyAngularVelocity` da raiz, `character:PivotTo(alvo)`,
`Remotes.Fell:FireServer(reason)`, dispara `onLocalFall`. Teleporte local é imediato: o cliente é dono da
física do próprio personagem.
**Servidor** `fall`: `Players:GetPlayerFromCharacter` (NPC → ignora), mesmas condições e cooldown por
jogador, mesmo teleporte, `Remotes.Respawned:FireClient(player, reason)` (cliente só toca o efeito),
dispara `onFall`. Nunca recarrega personagem nem mexe em `Health`.

`initClient` liga as quedas do próprio jogador, só com `InRace=true`:
- Peças `Kill` (etiqueta, as existentes e `GetInstanceAddedSignal`): `Touched` filtrado para partes do
  próprio personagem → `fall(c, "Kill")`. No cliente porque é instantâneo e não pesa no servidor.
- `KillY`: a cada `Heartbeat`, `root.Position.Y < StartPad.Position.Y + KillY` → `fall(c, "KillY")`.
- Envia `MapReady` quando `Phase == "Loading"`, `InRace` e `Arena` tem o modelo `MapName` com StartPad,
  Finish e `CheckpointCount` checkpoints.

Reserva no servidor (contra quem ignora a queda): na varredura, a cada 0,5 s, raiz abaixo do `KillY` ou
dentro da caixa de uma `Kill` em **duas verificações seguidas** e última queda (inclusive a avisada pelo
cliente) há mais de 1 s → `Respawn.fall(c, "ServerCheck")`. `Fell` recebido: valida (seção 4), marca a
última queda, dispara `onFall`; não teleporta de novo. `onFall` no RaceTracker: `Falls += 1` e
`Race.applyRespawn(userId, t)`, que dá o crédito do checkpoint de volta (importa quando a variação manda
voltar ao checkpoint do parceiro) e reinicia o `tRef` da validação.

## 3. Variações, inscrições, classificação e pontuação

### 3.1 Variação (`src/shared/Logic/Variants.luau`, puro)

```lua
export type Variant = { id: string, displayName: string,
	playersCollide: boolean, duosAllowed: boolean,
	duoFinish: string,  -- chave em DuoRule.finish
	duoRespawn: string } -- chave em DuoRule.respawn
Variants.DEFAULT_ID = "Classica"
Variants.all: { [string]: Variant }   -- congelada
Variants.get(id: string): Variant     -- desconhecida → padrão; campo ausente → valor de DEFAULTS
```
E1: só `Classica = { displayName = "Clássica", playersCollide = false, duosAllowed = false,
duoFinish = "SecondArrives", duoRespawn = "BestOfPair" }`. Regra nova = campo novo com valor em
`DEFAULTS` + quem o lê; variação nova = uma linha na tabela. O `RoundService` só repassa a `Variant` a
`Entries.build`, `Race.new`, `Collision.apply` e `RoundState`; não conhece regra nenhuma.

**Colisão por rodada** (`src/server/Players/Collision.luau`): três grupos registrados uma vez:
`PlayersGhost` (não colide com nenhum grupo de jogador), `RacersGhost` (idem) e `RacersSolid` (colide só
consigo); todos colidem com `Default` (pista, obstáculos, lobby). Quem não corre fica sempre em
`PlayersGhost` (lobby compartilhado, sem empurra-empurra). `Collision.apply(corredores, collide)` troca o
`CollisionGroup` de todas as `BasePart` dos personagens dos corredores; `CharacterAdded` e
`DescendantAdded` (acessórios) usam o grupo do jogador (guardado numa tabela). `Collision.reset` volta os
corredores a `PlayersGhost`. Trocar a propriedade da peça é replicação comum e confiável; não
`CollisionGroupSetCollidable` em jogo (efeito nos clientes menos previsível). Só em `Loading` (antes do
teleporte) e na limpeza; nunca durante a corrida.

### 3.2 Inscrição

```lua
type Member = { userId: number, checkpoint: number, tRef: number, finished: boolean,
	finishTime: number, left: boolean, falls: number }
type Entry = { id: number, members: { Member }, finished: boolean, finishTime: number, seq: number }
```
`Entries.build(userIds, pairs, duosAllowed) -> { { userIds } }`: dupla só se os dois estão na foto e a
variação permite; resto solo. `Race.new({ entries, points = { {x,y,z} } (StartPad, CP1..N, Finish),
variant, duoRule, maxSpeed, lagSeconds, startAt })`. Na E1 `pairs` é vazio e tudo já passa por inscrições.

### 3.3 Regra da dupla, isolada (`src/shared/Logic/DuoRule.luau`, puro)

```lua
DuoRule.finish[name](members: { { finished: boolean, finishTime: number, left: boolean } }): number?
DuoRule.respawn[name](own: number, partners: { number }): number  -- checkpoint de volta
```
`finish.SecondArrives` (proposta): ignora `left`; todos os restantes chegaram → maior tempo, senão `nil`.
`finish.FirstArrives`: menor tempo dos que chegaram. `respawn.BestOfPair` (proposta): maior entre o
próprio e os parceiros não saídos. `respawn.Own`: o próprio. Com 1 membro, toda regra vira a solo.
Trocar a regra = trocar o nome na variação ou escrever uma função aqui. Restrição para regra nova: a
inscrição só "chega" no instante em que a função passa a devolver um tempo `≤ agora`.

### 3.4 Classificação, pontos, placar, desempate

- Colocação: inscrições que chegaram por `finishTime`, empate exato → `seq` (ordem de detecção); depois as
  que não chegaram, por maior checkpoint e menor tempo nele, com `place = 0`, sem pontos.
- Pontos: `Scoring.pointsForPlace(place, Config.POINTS_BY_PLACE, Config.POINTS_ANY_FINISH)` =
  10, 8, 6, 5, 4, 3, 2, 1 e depois 1 por chegar. Cada membro da dupla ganha os pontos da inscrição.
- Placar do servidor (`src/server/Players/Scoreboard.luau`): `leaderstats` com `IntValue` "Gincana"
  (pontos) e "Vitórias" — técnica padrão, aparece na lista de jogadores do Roblox. Quem nunca correu fica
  com 0; o painel da tela mostra só quem correu na sessão (atributo `Raced`). Ordem: pontos ↓, vitórias ↓,
  nome ↑ (`Scoring.sortBoard`).
- `Place` do jogador = colocação provisória da inscrição no instante em que ela chega.

### 3.5 Convite de dupla (E2; puro `Logic/Duos.luau`, servidor `Players/Duos.luau`)

`invite(from, to, now)`: ok se `from ≠ to`, nenhum tem dupla, `from` sem convite pendente e ≥ 2 s desde o
último; expira em `DUO_INVITE_SECONDS` (30). `accept(to, from, now)`: convite válido e ninguém com dupla →
forma a dupla e apaga convites dos dois. `decline(to, from)`; `leave(userId)` desfaz; `removePlayer`
= `leave` + apaga convites. Vale em qualquer fase; entra na corrida na próxima foto. Os dois precisam
estar na fila; se só um está, ele corre solo. Variação com `duosAllowed=false`: a dupla continua, mas
corre solo.

## 4. Rede

`src/shared/Net/Remotes.luau`: `initServer()` cria `ReplicatedStorage.Remotes` com os `RemoteEvent`;
`get(name)` (cliente: `WaitForChild`). `src/shared/Net/State.luau` (puro): fases, nomes de atributos,
nomes de remotes e tipos — **é a interface entre Sonnet 1 e Sonnet 2**.

| Remote | Direção | Carga | Validação no servidor |
|---|---|---|---|
| `SetQueued` | C→S | `queued: boolean` | tipo; ≤ 2 por s |
| `MapReady` | C→S | `mapName: string` | ≤ 64 caracteres, igual ao mapa atual, fase `Loading`, `InRace`; 1 por rodada |
| `Fell` | C→S | `reason: string` | ≤ 32; ≤ 1 por 0,5 s; `InRace`; só estatística |
| `Respawned` | S→C | `reason: string` | — |
| `RaceResults` | S→todos | `ResultsPayload` | — |
| `Vote` (E2) | C→S | `mapName` | fase `Intermission`; `Queued`; nome entre as opções |
| `DuoRequest` (E2) | C→S | `{ action, userId? }` (`invite/accept/decline/leave`) | tipos; alvo existe; regras 3.5; ≤ 4 por s |
| `DuoUpdate` (E2) | S→C | `{ kind, userId, text }` (`invited/formed/declined/disbanded/error`) | — |

Atributos (chegam sozinhos a quem entra depois e têm sinal de mudança):
- `ReplicatedStorage.RoundState` (Folder): `Phase`, `PhaseEndsAt` (0 = sem prazo), `RoundId`, `MapName`,
  `MapDisplayName` ("" no lobby), `CheckpointCount`, `RaceStartAt`, `FirstFinishAt` (0 = ninguém),
  `Deadline`, `Racers`, `FinishedCount`, `QueuedCount`, `VariantId`, `VariantName`, `PlayersCollide`,
  `DuosAllowed`. E2: `VoteOptions` (nomes separados por vírgula), `Votes_<mapName>`.
- `Player`: `Queued`, `InRace`, `Raced`, `Finished` (bool); `Checkpoint`, `RespawnIndex`, `FinishTime`
  (s desde a largada, -1 = não), `Place` (0 = não), `Falls`, `PartnerUserId` (0 = sem dupla).

```lua
type ResultRow = { place: number, userIds: { number }, names: { string }, time: number,
	checkpoint: number, points: number }                      -- time = -1 se não chegou
type ResultsPayload = { roundId: number, mapName: string, mapDisplayName: string,
	variantName: string, checkpointCount: number, rows: { ResultRow } } -- só corredores, até 50
```
`State.luau` exporta: `Phase` (6 fases, valor = nome), `RoundAttr` e `PlayerAttr` (chave = valor = nomes
acima), `Remote` (`SetQueued`, `MapReady`, `Fell`, `Respawned`, `RaceResults`), `ROUND_STATE_FOLDER =
"RoundState"`, `REMOTES_FOLDER = "Remotes"`, `ARENA_FOLDER = "Arena"` e os dois tipos.

## 5. Tela do jogador (`src/client/UI/`)

Uma `ScreenGui` "GincanaHud", `ResetOnSpawn=false`, `ScreenInsets=DeviceSafeInsets`, criada por
código. Tamanhos em escala com `UISizeConstraint` e `UITextSizeConstraint` (texto ≥ 14, botões ≥ 44 px);
nada no canto superior esquerdo (menu do Roblox) nem no inferior direito (pulo no celular). Fonte
`Enum.Font.GothamBold`, painéis escuros 30 % transparentes com `UICorner`. Um único `RenderStepped`
atualiza os relógios. A HUD inteira tem `Hud.setVisible(bool)` para o lobby de modos esconder a gincana.

| Estado | Barra do topo (centro) | Centro / extra |
|---|---|---|
| Fora da fila (qualquer fase) | "Gincana: próxima rodada em 0:12" ou "Corrida em andamento" | botão "Entrar na gincana" (inferior esquerdo) |
| `Waiting` na fila | "Esperando jogadores na gincana" | botão "Sair da gincana" |
| `Intermission` na fila | "Próxima rodada em 0:12 · Clássica" | botões "Sair da gincana", "Placar" |
| Na fila, rodada em curso | "Rodada em andamento — você entra na próxima · 0:41" | — |
| `Loading`/`Countdown` correndo | "Píer na praia · Clássica" | número enorme 3, 2, 1, depois "VAI!" por 1 s |
| `Racing` | "1:23.4" e "Checkpoint 2/5" | após a 1ª chegada: "Restam 0:32!" em vermelho; aviso "Fulano chegou em 1º!" 3 s |
| Chegou | "Você chegou! 3º · 1:02.35" | "Aguardando os outros… 0:21" |
| Queda | — | tela pisca branco 0,3 s e "Voltando ao checkpoint 2" 1 s (`onLocalFall`) |
| `Results` | "Resultado — Píer na praia" | painel abaixo, para todos (corredores e não) |

```
┌ Resultado — Píer na praia · Clássica ─┐
│ 1º  Fulano               0:58.10  +10 │   ScrollingFrame, largura min(90 %, 520 px),
│ 2º  Ana & Bia            1:01.02   +8 │   altura 70 %, UIListLayout, AutomaticCanvasSize=Y,
│ 3º  Você                 1:02.35   +6 │   linhas de 32 px (50 linhas é leve), a sua em amarelo,
│ …                                     │   rola até a sua; "Fechar" 44 px; fecha sozinho no
│ –   Zé      não chegou · CP 3/5        │   Intermission
└───────────────────────────────────────┘
```
Placar: botão "Placar" (superior direito) abre painel rolável com os `leaderstats` de quem tem `Raced`,
ordenado por pontos, vitórias, nome; atualiza enquanto aberto. Textos de tempo vêm de `Logic/Format.luau`
(puro): `time(62.35) → "1:02.35"`, `clock(31.2) → "0:32"` (arredonda para cima), `ordinal(3) → "3º"`,
`names({"Ana","Bia"}) → "Ana & Bia"`.

## 6. Etapas 2 e 3 (resumo para não fechar portas)

- **Votação (E2)**: `Logic/Vote.luau`: `pickOptions(maps, last, n, rng)` (n entre `Order ≥ 1`, sem repetir
  o último se houver opções), `tally(votes, options, rng)` (empate ou sem votos → sorteio). Só quem está
  na fila vota. Painel com 3 botões grandes e contagem. Só `MapSelector` muda.
- **Duplas (E2)**: 3.5 + painel "Dupla" no lobby (lista de jogadores com "Convidar"; convite recebido com
  "Aceitar"/"Recusar"; "Desfazer dupla") + `duosAllowed=true` na `Classica`. Sugestão de segunda variação
  para o dono: `Empurra` (`playersCollide=true`).
- **Melhores tempos (E3)**: `src/server/Data/PlayerData.luau` + `Logic/PlayerData.luau` (puro: `migrate`,
  `merge`, `applyRecord`). DataStore **por modo**: `"Gincana"` (o modo 2 usa o seu, sem disputa de chave),
  chave `"u_<userId>"`, valor `{ v = 1, variants = { [variantId] = { best = { [mapName] = s }, rounds = n } } }`.
  Toda leitura passa por `migrate(raw)` (testada), para um campo novo (ex.: `rating`) entrar sem migração
  dolorosa. Consome o `RoundRecord` por `onRoundFinished`. Carrega no `PlayerAdded` com até 3 tentativas
  (1, 2, 4 s); se falhar, `dataOk=false` e **nunca grava** esse jogador na sessão. Grava com `UpdateAsync`
  (fusão = menor tempo) quando melhora, no máximo 1 vez por 60 s por jogador, no `PlayerRemoving` e no
  `game:BindToClose` (orçamento 60 + 10 × jogadores por minuto: 50 cabem). Tudo em `pcall`; falha nunca para
  a rodada. Atributo `PersonalBest` para a tela. No Studio exige "Enable Studio Access to API Services";
  sem isso roda e não salva.
- **Espectador (E3)**: só cliente: depois de `Finished`, botões "◀ ▶" trocam `Camera.CameraSubject`
  entre corredores com `InRace and not Finished`; "Voltar" devolve. Até lá, quem chegou anda no Finish.
- **Ranked (futuro, não confirmado)**: `Logic/Ranked.luau` consome o `RoundRecord`. Pontuação pela
  colocação relativa `1 - (place - 1) / (participants - 1)` convertida em ganho/perda (não chegou ou
  `left` = última posição); a rodada só vale com `participants ≥ RANKED_MIN` (ex.: 4) e em variação com
  `ranked = true`. Guarda `variants[id].rating` no DataStore do modo e publica em `OrderedDataStore`
  `"Ranked_Gincana_<variantId>"` (chave userId, valor inteiro), lido com `GetSortedAsync` a cada poucos
  minutos. Antitrapaça além da E1: `"suspect"` invalida a rodada do jogador, checagem de velocidade entre
  amostras e de voo, tempo mínimo por mapa medido pelos melhores tempos honestos, e dupla travada antes
  do intervalo (sem trocar parceiro para acumular pontos).

## 7. Divisão do trabalho da Etapa 1

**Sonnet 1**: `src/shared/Logic/Variants.luau`, `DuoRule.luau`, `Race.luau`, `Scoring.luau`,
`StartGrid.luau`, `Geometry.luau`, `Entries.luau`; `src/shared/Net/State.luau`, `Net/Remotes.luau`;
`src/shared/Respawn.luau`; `src/server/Round/RoundService.luau`, `VariantSelector.luau`,
`MapSelector.luau`, `MapLoader.luau`, `RaceTracker.luau`, `Settings.luau`; `src/server/Players/Queue.luau`,
`Collision.luau`, `Scoreboard.luau`; testes `tests/variants`, `duo-rule`, `race`, `scoring`, `start-grid`,
`geometry`, `entries` (`.spec.luau`).

**Sonnet 2**: `src/client/UI/Hud.luau` (`Hud.start()`, `Hud.setVisible`), `Theme.luau`, `TopBar.luau`,
`QueueButton.luau`, `Countdown.luau`, `RaceHud.luau`, `Results.luau`, `Scoreboard.luau`, `FallFlash.luau`;
`src/shared/Logic/Format.luau`; `tests/format.spec.luau`.

**Interface**: só a seção 4 (nomes exatos em `State.luau`) e `Respawn.onLocalFall`. Sonnet 2 usa
`require(ReplicatedStorage.Shared.Net.State)` e `Remotes.get(State.Remote.X)` contando com esses nomes
e não lê nada de `src/server`. Os dois escrevem contra o texto desta seção, não contra o código do outro.

**Ordem**: Sonnet 1 — `State`/`Remotes` → módulos puros com testes → `Queue`/`Collision`/`Scoreboard` →
`MapLoader` → `RoundService` (fases sem corrida) → `RaceTracker` → `Respawn`. Sonnet 2 — `Format` com
testes → `Theme`/`Hud` → botão da fila e barra → contagem → HUD de corrida → resultado → placar → queda.

**Testes exigidos (casos mínimos)**:
- `Variants`: padrão existe; id desconhecido → padrão; campo ausente preenchido; tabela congelada; toda
  variação aponta para regras que existem em `DuoRule` (o teste pode requerer os dois).
- `DuoRule`: SecondArrives (nenhum, um, dois chegaram; parceiro saiu); FirstArrives; BestOfPair
  (parceiro à frente, atrás, saiu); Own.
- `Race`: solo chega em 1º; checkpoints em ordem; pular com tempo plausível aceita; chegada rápida demais
  → `"suspect"` e depois aceita; antes de `startAt` ignora; dupla SecondArrives classifica no segundo;
  `applyRespawn` dá crédito; `leave` do único → `isOver`; `deadline` = mínimo dos dois prazos; `ranking`
  (chegados, não chegados por checkpoint, empate por `seq`, quem saiu fora); `toRecord` (`participants`,
  `left`, `time = -1`).
- `Scoring`: 1º..8º, 9º+ = 1, `place 0` = 0; `sortBoard` com empates.
- `StartGrid`: 50 em 40 × 24 sem repetir, dentro da margem, distância mínima 4; pad grande centrado; pad
  pequeno reduz espaçamento; 1 jogador no centro da primeira linha.
- `Geometry`: atravessa, fora, começa dentro, rente à face, `frac` certo; `distance`.
- `Entries`: sem pares → solo; par presente → dupla; par com um ausente → solo; `duosAllowed=false` → solo.
- `Format`: 0, 59.999, 62.35, 3600+; `clock` para cima; ordinais; 1 e 2 nomes.

**Critérios de aceite (rodados aqui, na pasta `roblox-gincana`)**:
```sh
lune run tests/run.luau            # tudo passa, inclusive os 9 testes atuais
./tools/build.sh                   # gera build/gincana.rbxlx sem erro
lune run tools/validate-maps.luau  # continua passando
grep -rnwE 'game|workspace|script|require|Vector3|CFrame|task' src/shared/Logic src/shared/Net/State.luau  # vazio
grep -rL -- '--!strict' src/server/Round src/server/Players src/client/UI src/shared/Logic src/shared/Net src/shared/Respawn.luau  # vazio
```
Revisão minha: nenhum arquivo fora das pastas da Equipe 2 e dos testes novos; todo acesso a outra equipe
em `pcall`; nenhum `Players:GetPlayers()` usado como lista de corredores.

**Valores novos em `Config.luau`** (pedido ao coordenador; tabelas internas congeladas):
`MIN_PLAYERS = 1`, `INTERMISSION_SECONDS = 20`, `MAP_READY_TIMEOUT = 6`, `COUNTDOWN_SECONDS = 3`,
`RESULTS_SECONDS = 10`, `TRACK_HZ = 10`, `CHECKPOINT_ZONE_HEIGHT = 14`, `FALL_COOLDOWN_SECONDS = 1`,
`ANTI_CHEAT_MAX_SPEED = 60`, `ANTI_CHEAT_LAG_SECONDS = 1`, `START_SPACING = 4`, `START_MIN_SPACING = 3`,
`POINTS_BY_PLACE = {10, 8, 6, 5, 4, 3, 2, 1}`, `POINTS_ANY_FINISH = 1`, `DEFAULT_VARIANT = "Classica"`,
`FIXED_MAP = ""`, `DUO_INVITE_SECONDS = 30`. Até entrarem, `src/server/Round/Settings.luau` lê
`(Config :: any).NOME or padrão` e o resto do servidor só lê `Settings`. A tela não usa nenhum.

**Chamadas que o coordenador acrescenta**:
```lua
-- src/server/init.server.luau, depois do print:
require(ReplicatedStorage.Shared.Net.Remotes).initServer()
require(script.Players.Collision).init()
require(script.Players.Queue).init()
require(script.Players.Scoreboard).init()
require(ReplicatedStorage.Shared.Respawn).initServer()
require(script.Round.RoundService).start()   -- não bloqueia

-- src/client/init.client.luau:
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
require(Shared:WaitForChild("Respawn")).initClient()
require(script:WaitForChild("UI"):WaitForChild("Hud")).start()
local obstacles = script:FindFirstChild("Obstacles")
if obstacles then
	local ok, err = pcall(function() require(obstacles).init() end)
	if not ok then warn("[Gincana] Obstacles.init falhou: " .. tostring(err)) end
end
```

## 8. Pedidos de mudança no combinado

1. **`default.project.json`**: `Workspace.StreamingEnabled = false` explícito (hoje a propriedade não vai
   no arquivo). Com streaming o cliente pode não ter o mapa, a 4000 studs do lobby, nem os checkpoints
   que o `Respawn` local usa. 1500 peças por mapa cabem sem streaming.
2. **CONTRATO §5** (complemento ao texto novo): "A Equipe 2 usa os grupos `PlayersGhost`, `RacersGhost` e
   `RacersSolid`; todos colidem com `Default`. Obstáculo com grupo próprio precisa colidir com os três.
   A troca só acontece entre rodadas."
3. **CONTRATO §2, `Kill`**: "`Part` de forma `Block` com `CanTouch = true`; a Equipe 2 usa `Touched` no
   cliente e a caixa da peça no servidor." Outra forma funciona no cliente; a reserva usa a caixa inteira.
4. **CONTRATO §2, `Checkpoint`/`Finish`**: "Os 14 studs acima da peça são a área de detecção; o caminho
   passa por ela e nada sólido a tampa." (o validador da Equipe 1 pode conferir).
5. **CONTRATO §4**: "O mapa da rodada fica em `Workspace.Arena`. `RoundStart` é gravado no carregamento,
   alguns segundos antes da largada; `ReplicatedStorage.RoundState.RaceStartAt` dá a largada.
   `workspace.Gravity` vale para o servidor todo durante a rodada, lobby incluído" (afeta outros modos:
   ver risco 8).
6. **CONTRATO §1**: a Equipe 2 cria `tests/<modulo>.spec.luau` dos seus módulos puros.
7. **Config.luau**: os valores da seção 7. `Config` não carrega no Lune (usa `Vector3`); por isso os
   módulos puros recebem números por parâmetro. Se quiserem testar a Config, `MAP_ORIGIN` viraria 3 números.
8. **MODOS.md**: o lobby de modos deve esconder a HUD da gincana com `Hud.setVisible(false)` e tirar o
   jogador da fila com `Queue.set(player, false)` quando ele abrir outro modo.

## 9. Riscos que só o teste no Studio revela (do mais grave ao menos)

1. **Personagem preso na contagem e solto na largada.** Prender a raiz pelo servidor tira a posse de rede;
   ao soltar, ela volta ao cliente. Observar: no "VAI!" o personagem anda na hora, sem tranco. Plano B:
   não prender; `WalkSpeed=0`/`JumpHeight=0` na contagem e restaurar 16/7,2, com o portão segurando.
2. **Cair do StartPad ao ser teleportado** (mapa ainda não chegou). Observar: aparece em cima do pad.
   Plano B: `MAP_READY_TIMEOUT` maior e teleporte 6 studs acima.
3. **Teleporte do servidor contra a física do cliente** (reserva de queda, volta ao lobby). Observar: após
   cair na água, reaparece no checkpoint uma vez, sem puxão. Plano B: servidor só manda `Respawned` e o
   cliente faz o `PivotTo`.
4. **Detecção de checkpoint e chegada.** Observar: "Checkpoint k/N" sempre ao pisar, inclusive pulando por
   cima; chegada ao tocar o piso verde; tempo igual ao da tela (±0,2 s). Plano B: zona mais alta, 20 Hz.
5. **`Touched` em `Kill` sem colisão.** Observar: cair na água devolve em menos de 0,5 s. Plano B: no
   cliente, `workspace:GetPartsInPart(root)` a cada quadro filtrando a etiqueta.
6. **Laço de quedas** (checkpoint junto de obstáculo ou abaixo do `KillY`): o contador de quedas no
   resultado sobe sozinho → mapa errado (Equipe 1) ou cooldown curto.
7. **Tela no celular**: emulador de dispositivo do Studio, celular deitado; nada sob o pulo ou o menu;
   botão "Entrar na gincana" fácil de tocar; resultado rola com o dedo.
8. **Quem fica fora da corrida** (teste com 2 contas no "Servidor local" do Studio): o de fora não é
   teleportado nem preso, só vê a barra do topo e o resultado, e não aparece nele. Gravidade do mapa 8
   vale no lobby. "Redefinir": na corrida volta ao checkpoint sem morrer; fora, comportamento normal.

Só com servidor cheio (Etapa 4 ou depois de publicar):
- Replicação de um mapa de 1500 peças para 50 clientes: vários podem estourar o `MAP_READY_TIMEOUT` e cair
  na largada. Plano B: timeout maior ou carregar o mapa no início do intervalo.
- Custo do `RaceTracker`: no console (F9 → Scripts), `RoundService` abaixo de 2 % de atividade.
- 50 teleportes no mesmo quadro: se engasgar, 5 lotes de 10 por quadro.
- Variação com colisão: 50 corpos na saída podem arremessar gente (física resolvida em vários clientes).
  Plano B: espaçamento 5 e soltar em duas levas de 0,5 s.
- DataStore no `BindToClose` com 50 jogadores (E3): conferir no log que todas as gravações saíram.
