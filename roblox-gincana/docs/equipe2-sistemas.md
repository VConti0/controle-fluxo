# Equipe 2 — Sistemas: especificação

Documento do líder da Equipe 2 para os implementadores Sonnet 1 (servidor e lógica) e Sonnet 2 (tela e
dados). Vale junto com `docs/PLANO.md` e `docs/CONTRATO.md` (vinculante). Onde este texto e o contrato
divergirem, vale o contrato; os pedidos de mudança estão na seção 8.

## 0. Convenções que valem para tudo

- `--!strict` em todo arquivo novo; identificadores em inglês; comentários e textos de tela em pt-BR.
- **Módulo puro** (`src/shared/Logic/*.luau` e `src/shared/Net/State.luau`): sem `game`, `script`,
  `workspace`, `task`, `Vector3`, `CFrame`, `Random`, `os.time`, `tick` e **sem `require`** (testado aqui:
  `require` por instância não existe no Lune e `Config.luau` quebra no Lune porque usa `Vector3`). Tempo,
  números de configuração e sorteio (`rng: (min: number, max: number) -> number`) entram como parâmetro.
  Tipos compartilhados são redeclarados localmente (tipos estruturais compatíveis). Só `math`, `table`,
  `string`.
- Testes: um arquivo `tests/<modulo>.spec.luau` por módulo puro, no formato de
  `tests/contract-check.spec.luau`, com `require("../src/shared/Logic/<Modulo>")`.
- Tempo no servidor: `workspace:GetServerTimeNow()` em tudo que vai para o cliente; o cliente calcula
  contagens localmente com o mesmo relógio (nada de replicar "segundos restantes").
- Todo código de servidor que chama algo de outra equipe ou faz E/S usa `pcall` e `warn("[Gincana] ...")`.

## 1. Máquina de rodada

Servidor: `src/server/Round/RoundService.luau` roda um laço sequencial em uma única `task.spawn`
(laço imperativo, mais fácil de ler e depurar que uma tabela de transições; as regras com conta ficam nos
módulos puros). Cada volta do laço é uma rodada envolvida em `pcall`: se der erro, `warn`, faz a limpeza
(seção 1.4), espera 5 s e recomeça. Nunca deixa o servidor parado.

| Fase (`Phase`) | Entra quando | Dura | O que acontece |
|---|---|---|---|
| `Waiting` | 0 jogadores no servidor | até alguém entrar | nada; `PhaseEndsAt = 0` |
| `Intermission` | ≥ `Config.MIN_PLAYERS` (1) | `INTERMISSION_SECONDS` (20) | todos no lobby; `chooseMode()`; escolha do mapa (Etapa 1: fixo; Etapa 2: votação); convites de dupla |
| `Loading` | fim do intervalo | até todos confirmarem ou `MAP_READY_TIMEOUT` (6 s) | carrega o mapa, fixa o modo, monta inscrições, espera `MapReady` dos clientes |
| `Countdown` | fim do Loading | `COUNTDOWN_SECONDS` (3) | teleporta para o StartPad com o personagem preso; tela mostra 3, 2, 1 |
| `Racing` | fim da contagem | até o prazo (abaixo) | portões somem, personagens soltos, checkpoints e chegada valem |
| `Results` | fim da corrida | `RESULTS_SECONDS` (10) | pontos somados, lista de resultado enviada; quem estava na pista continua lá |
| (limpeza) | fim do Results | instante | todos ao lobby, `Obstacles.stop`, mapa destruído, gravidade 196.2 → `Intermission` ou `Waiting` |

Prazo da corrida: `deadline = min(RaceStartAt + TimeLimit, FirstFinishAt + FINISH_GRACE_SECONDS)`
(`Race.deadline`). A corrida também termina antes se todas as inscrições chegaram ou se não sobrou
nenhum corredor conectado sem chegar (`Race.isOver`). "Primeiro chega" = **o primeiro jogador** a cruzar
a chegada (é o que a tela mostra; esperar a inscrição inteira confundiria em modo de dupla).

Casos de borda (decididos):
- **Entrou no meio** (em `Loading`, `Countdown`, `Racing` ou `Results`): fica no lobby com `InRace=false`;
  a tela mostra "Rodada em andamento — você entra na próxima". Não entra na corrida corrente (justo e
  simples; entrar na pista no meio exigiria regra própria de pontuação).
- **Saiu**: `Race.leave(userId)`; o jogador some do resultado; se era de dupla, o parceiro segue como
  inscrição de 1 (a regra da dupla trata membros que saíram como inexistentes). Se ninguém sobrou na
  corrida, vai direto ao `Results`. Se o servidor ficou vazio em qualquer fase, limpeza e `Waiting`.
- **Servidor com 1 jogador**: rodada normal (corrida contra o relógio); ganha pontos e vê o tempo.
- **Ninguém chegou**: termina no `TimeLimit`; resultado lista todos como "não chegou", ordenados por
  checkpoint; ninguém pontua.
- **Personagem recarregado durante a corrida** (morte inesperada): `CharacterAdded` → `task.defer` →
  `Respawn.fall(character, "Respawn")`, que o põe no checkpoint certo (preso, se ainda em `Countdown`).
- **Botão "Redefinir" do Roblox**: no cliente, `StarterGui:SetCore("ResetButtonCallback", bindable)`
  (com novas tentativas em `pcall`, porque falha se chamado cedo) e o `BindableEvent` chama
  `Respawn.fall(character, "Reset")`. Quem ficou preso volta ao checkpoint sem morrer.

### 1.1 Escolha do modo e do mapa

- `src/server/Round/ModeSelector.luau`: `chooseMode(): string` — **único ponto de decisão do modo**.
  Hoje devolve `Config.DEFAULT_MODE`. Amanhã pode virar votação, rodízio ou leitura de um atributo do
  servidor sem tocar no `RoundService`. Chamada no início do `Intermission`; o id passa por
  `Modes.get(id)` (id desconhecido → modo padrão com `warn`). O modo fica congelado até a limpeza.
- `src/server/Round/MapSelector.luau`: `chooseMap(): string`. Etapa 1: se `Config.FIXED_MAP ~= ""` e
  existe em `ServerStorage.Maps`, ele; senão o mapa de menor `Order ≥ 1`; senão o de `Order 0`.
  Etapa 2: votação (seção 6).

### 1.2 Carga do mapa (`src/server/Round/MapLoader.luau`)

`MapLoader.load(name): Model`:
1. `template = ServerStorage.Maps[name]`; `map = template:Clone()`.
2. `map:PivotTo(CFrame.new(Config.MAP_ORIGIN))` **antes** de pôr no Workspace (evita replicar duas vezes).
3. Pasta `Workspace.Arena` (criada uma vez pelo servidor se não existir); `map.Parent = Arena`.
4. `workspace.Gravity = map:GetAttribute("Gravity") or 196.2`.
5. Para cada `StartGate`: `CanCollide=true` (ficam como vieram).
6. `map:SetAttribute("RoundStart", workspace:GetServerTimeNow())`.
7. `Obstacles.start(map)` via o carregador opcional abaixo.
8. Lê e guarda: StartPad, checkpoints por `Index` (array 1..N), Finish, peças `Kill`, `KillY`,
   `TimeLimit`, `DisplayName`; monta as caixas de detecção (seção 2.1) e os pontos para a validação.

`MapLoader.unload(map)`: `Obstacles.stop(map)` (pcall) → `map:Destroy()` → `workspace.Gravity = 196.2`.

**Obstáculos ausentes não quebram nada**:
```lua
local function obstacles(): any?
	local mod = script.Parent.Parent:FindFirstChild("Obstacles") -- ServerScriptService.Server.Obstacles
	if not (mod and mod:IsA("ModuleScript")) then return nil end
	local ok, api = pcall(require, mod)
	if not ok then warn("[Gincana] Obstacles falhou ao carregar: " .. tostring(api)) return nil end
	return api
end
-- uso: local api = obstacles(); if api and api.start then local ok, e = pcall(api.start, map) ... end
```

### 1.3 Largada

Em `Loading`, depois de carregar o mapa e aplicar o modo (colisão, seção 3.1):
- `InRace=true` para todo jogador com personagem e `HumanoidRootPart` naquele instante (foto da largada);
  monta as inscrições (seção 3.2); `RoundState.Racers = #corredores`.
- Espera o `MapReady` de todos os corredores ou o timeout. Motivo: o servidor não pode pôr ninguém em
  cima de um StartPad que o cliente ainda não recebeu.
- Em `Countdown`: `StartGrid.slots(...)` dá as posições; sorteia a ordem dos corredores
  (Fisher-Yates com `rng`), membros de dupla em vagas vizinhas. Para cada um:
  `root.Anchored = true` e `character:PivotTo(pad.CFrame * CFrame.new(x, pad.Size.Y/2 + 3, z))` virado
  para +Z (`CFrame.lookAt(p, p + Vector3.zAxis)`). Prender a raiz segura o personagem mesmo que o chão
  ainda não tenha chegado ao cliente e funciona com ou sem `StartGate`.
- Na largada (`Racing`): `root.Anchored = false` em todos; cada `StartGate` fica `CanCollide=false`,
  `Transparency=1`; `RaceStartAt = workspace:GetServerTimeNow()`.

`StartGrid.slots(padX, padZ, count, spacing, margin)`: grade centrada em espaço local do StartPad, colunas
ao longo de X, linhas ao longo de Z, a primeira linha mais perto de +Z. Com `START_SPACING = 4` e
`margin = 2`, um pad de 40 × 24 dá 10 × 6 = 60 vagas. Se não couber `count`, reduz o espaçamento em passos
de 0,5 até `START_MIN_SPACING` (3); se ainda não couber, repete vagas (em modo sem colisão é inofensivo;
em modo com colisão a sobra é posta 4 studs acima da vaga e cai em cima — aceitável porque o contrato
garante 40 × 24, que dá 60 vagas com espaçamento 4).

### 1.4 Fim e limpeza

`Results`: `Race.ranking` → `Race.toRecord` → `Scoring` soma pontos (seção 3.4) →
`RaceResults:FireAllClients(payload)` → `RoundService.onRoundFinished` (ganchos, cada um em `pcall`).

**Registro da rodada** (ponto de extensão para ranking, estatística e dados salvos). `Race.toRecord(race,
meta)` devolve uma tabela pura, só números, strings e booleanos, sem `Player`:
```lua
type RoundRecord = { v: number (1), roundId: number, modeId: string, mapName: string,
	startedAt: number, endedAt: number, participants: number, -- inscrições na foto da largada
	entries: { { userIds: { number }, place: number (0 = não chegou), time: number (-1),
		finished: boolean, checkpoint: number, left: boolean } } }
```
`RoundService.onRoundFinished(callback: (record: RoundRecord) -> ())` registra consumidores (Etapa 3:
melhores tempos; futuro: ranking). O `Scoring` da Etapa 1 também lê só o registro. Quem sair no meio fica
no registro com `left = true` (o placar de tela o omite; um ranking pode querer puni-lo).
Limpeza: para cada jogador com personagem: `root.Anchored=false`, `PivotTo` para
`Workspace.Lobby.Spawn` (+ deslocamento aleatório de até ±8 studs em X/Z, 4 acima); zera atributos de
corrida; `MapLoader.unload`; `RoundState.MapName=""`.

## 2. Checkpoints, queda e retorno

### 2.1 Detecção: varredura de posições no servidor

`src/server/Round/RaceTracker.luau` roda em `RunService.Heartbeat` com acumulador, a `TRACK_HZ` (10)
vezes por segundo, só em `Racing`. Para cada corredor que não chegou: lê `root.Position`, converte com
`zone.cframe:PointToObjectSpace` e testa **o segmento entre a amostra anterior e a atual** contra as caixas
de todos os checkpoints com índice maior que o atual e da chegada (`Geometry.segmentHitsBox`, teste de
lajes — slab test). A caixa de cada zona é a peça estendida para cima: centro
`part.CFrame * CFrame.new(0, CHECKPOINT_ZONE_HEIGHT/2, 0)`, meia-altura `part.Size.Y/2 + ZONE_HEIGHT/2`.
O tempo do cruzamento é interpolado: `tPrev + frac * (tNow - tPrev)`, com `frac` devolvido pelo teste.

Por que assim: custo previsível (50 × ~11 caixas × 10 Hz ≈ 5.500 testes/s de poucas multiplicações),
não depende de física nem de `Touched`, já é a validação do servidor e o segmento pega quem passa voando
por trampolim. Não `Touched` no servidor: dispara de forma irregular com 50 corpos em pisos grandes, gera
evento por contato e perde quem passa rápido. Não "o cliente avisa": exigiria validar posição de qualquer
jogo, que é exatamente o que a varredura já faz.

### 2.2 Validação contra trapaça (pura, `Race`)

- Cruzar checkpoint `j > atual` vale se `t - tUltimo ≥ dist(pontoAtual, ponto j) / ANTI_CHEAT_MAX_SPEED -
  ANTI_CHEAT_LAG_SECONDS` (pontos: StartPad = 0, checkpoints 1..N, Finish = N+1; distância em linha reta,
  que é o mínimo possível). Pular checkpoint é permitido se o tempo for plausível: perder a detecção de um
  checkpoint nunca pode impedir um jogador honesto de chegar.
- Chegada vale pela mesma regra, partindo do último ponto aceito.
- Recusado → `"suspect"`: ignora a amostra e `warn` com nome e números. Sem punição. Como o jogador
  continua dentro da zona nas amostras seguintes (checkpoint ≥ 8 studs de fundo), um atraso de rede só
  adia a contagem. `MAX_SPEED = 60` (quase 4× a corrida) e 1 s de folga deixam folga ampla para o honesto.
- Nada conta fora de `Racing`. O servidor nunca usa tempo vindo do cliente.

### 2.3 `Respawn` (`src/shared/Respawn.luau`, servidor e cliente)

API:
```lua
Respawn.fall(character: Model, reason: string)       -- contrato; servidor ou cliente
Respawn.initServer()                                  -- coordenador chama no servidor
Respawn.initClient()                                  -- coordenador chama no cliente
Respawn.onFall(callback: (player: Player, reason: string) -> ())  -- só servidor; RaceTracker usa
Respawn.onLocalFall(callback: (reason: string) -> ()) -- só cliente; a tela usa para o efeito
Respawn.targetCFrame(player: Player): CFrame          -- mesma conta nos dois lados
```
`targetCFrame` lê só atributos do `Player` (escritos pelo servidor) e `Workspace.Arena`:
- `InRace=false` ou sem mapa → `Workspace.Lobby.Spawn` (4 acima, deslocamento aleatório).
- `Finished=true` → em cima do Finish.
- senão `RespawnIndex` (0 = StartPad, k = checkpoint k): topo da peça + 3, deslocamento aleatório em X
  local de até `±(Size.X/2 - 4)`, virado para o próximo ponto (checkpoint seguinte ou Finish) no plano XZ;
  o StartPad vira para +Z.

`fall` no **cliente**: ignora se `character ~= LocalPlayer.Character` ou se a última queda foi há menos de
`FALL_COOLDOWN_SECONDS` (1,0); ignora em `Countdown` (personagem preso). Senão: `humanoid.Sit=false`,
zera `AssemblyLinearVelocity` e `AssemblyAngularVelocity` da raiz, `character:PivotTo(targetCFrame)`,
`Remotes.Fell:FireServer(reason)`, dispara `onLocalFall`. Teleporte local é imediato (o cliente é dono
da física do próprio personagem e a posição replica normalmente).

`fall` no **servidor**: acha o `Player` (`Players:GetPlayerFromCharacter`; NPC → ignora), mesmo cooldown
por jogador, mesmo teleporte, `Remotes.Respawned:FireClient(player, reason)` (o cliente só toca o
efeito), dispara `onFall`. Nunca recarrega personagem, nunca mexe em `Health`.

`initClient` também liga as quedas do próprio jogador:
- Peças `Kill`: `CollectionService:GetInstanceAddedSignal("Kill")` + as já existentes; em cada uma,
  `Touched` filtrado para partes do próprio personagem → `fall(character, "Kill")`. Cliente porque é
  instantâneo e não pesa no servidor.
- `KillY`: a cada `Heartbeat`, se `root.Position.Y < StartPad.Position.Y + KillY` → `fall(c, "KillY")`.
- O botão "Redefinir" (seção 1).

Servidor (reserva, contra quem ignora a queda): na mesma varredura de 2.1, a cada 0,5 s, se a raiz está
abaixo do `KillY` ou dentro da caixa de uma peça `Kill` **em duas verificações seguidas** e a última queda
(inclusive avisada pelo cliente) foi há mais de 1 s → `Respawn.fall(character, "ServerCheck")`.

`Fell` recebido pelo servidor: valida (seção 4), marca `lastFall`, dispara `onFall`. Não teleporta de novo.
`onFall` no RaceTracker: `Falls += 1` e `Race.applyRespawn(userId, t)`, que dá ao jogador o crédito do
checkpoint para onde ele voltou (importa na regra de dupla em que se volta ao checkpoint do parceiro) e
reinicia o ponto de referência da validação.

## 3. Modos, inscrições, classificação e pontuação

### 3.1 Modo = conjunto nomeado de regras (`src/shared/Logic/Modes.luau`, puro)

```lua
export type Mode = {
	id: string, displayName: string,
	playersCollide: boolean,   -- jogadores colidem entre si
	duosAllowed: boolean,      -- inscrições de 2 valem nesta rodada
	duoFinish: string,         -- chave em DuoRule.finish
	duoRespawn: string,        -- chave em DuoRule.respawn
}
Modes.DEFAULT_ID = "Classico"
Modes.all: { [string]: Mode }   -- congelado
Modes.get(id: string): Mode     -- desconhecido → Modes.all[DEFAULT_ID]
```
Etapa 1: só `Classico = { displayName="Clássico", playersCollide=false, duosAllowed=false,
duoFinish="SecondArrives", duoRespawn="BestOfPair" }`. Regra nova = campo novo com valor padrão em
`Modes.get` (preenche o que faltar) + quem lê o campo; modo novo = uma entrada na tabela. O `RoundService`
só repassa o `Mode` para `Race.new`, `Collision.apply` e `RoundState`; não conhece regra nenhuma.

**Colisão entre jogadores por rodada** (`src/server/Players/Collision.luau`): dois grupos registrados
uma vez no início, `PlayersGhost` (não colide consigo) e `PlayersSolid` (colide consigo); entre si os dois
não colidem; ambos colidem com `Default` (pista e obstáculos). `Collision.apply(playersCollide)` grava o
grupo vigente e troca `CollisionGroup` de todas as `BasePart` de todos os personagens do servidor;
`CharacterAdded` e `DescendantAdded` (acessórios) usam o grupo vigente. Trocar a propriedade da peça é
replicação comum e confiável; não `CollisionGroupSetCollidable` em tempo de jogo, cujo efeito nos
clientes é menos previsível. **Quando**: só em `Loading`, antes de qualquer teleporte, com todos no lobby
(lobby de 160 × 160 comporta 50 se esbarrando). Nunca muda durante a corrida.
Largada com colisão: espaçamento 4 (pad mínimo dá 60 vagas, seção 1.3); personagens presos até a
largada; portão some no `Racing`. O empurra-empurra na saída é parte do modo, mas é um risco (seção 9).

### 3.2 Inscrição

```lua
type Member = { userId: number, checkpoint: number, checkpointTime: number, lastPoint: number,
	lastPointTime: number, finished: boolean, finishTime: number, left: boolean, falls: number }
type Entry = { id: number, members: { Member }, finished: boolean, finishTime: number, seq: number }
```
`Race.new({ entries = { { userIds = {number} } }, points = { {number} } (x,y,z de StartPad, CP1..N,
Finish), mode = Mode, duoRule = DuoRule, maxSpeed, lagSeconds, startAt })`. O servidor monta `entries`
com `Entries.build(userIds, pairs, duosAllowed)`: dupla só se os dois estão na foto da largada e o modo
permite; resto solo. Na Etapa 1 `pairs` é sempre vazio e tudo já passa por inscrições.

### 3.3 Regra da dupla isolada (`src/shared/Logic/DuoRule.luau`, puro)

```lua
DuoRule.finish[name](members: { {finished: boolean, finishTime: number, left: boolean} }): number?
DuoRule.respawn[name](own: number, partners: { number }): number   -- índice do checkpoint de volta
```
- `finish.SecondArrives` (proposta): ignora `left`; se todos os restantes chegaram, o maior tempo; senão `nil`.
- `finish.FirstArrives`: o menor tempo entre os que chegaram.
- `respawn.BestOfPair` (proposta): `max(own, partners...)` dos membros não saídos.
- `respawn.Own`: `own`.
Com 1 membro restante toda regra se reduz à regra solo. Trocar a regra da dupla = trocar o nome no
modo ou escrever uma função nova aqui; `Race` e `RoundService` não mudam. Restrição para quem escrever
regra nova: a inscrição só passa a "chegou" no instante em que a função devolve um tempo `≤ agora`.

### 3.4 Classificação, pontos, placar e desempate

- Colocação: inscrições que chegaram, por `finishTime`; empate exato → `seq` (ordem de detecção). Depois,
  as que não chegaram, por maior checkpoint de membro e menor tempo nele; essas aparecem com
  `place = 0` ("não chegou") e não pontuam.
- Pontos (`Scoring.pointsForPlace(place, Config.POINTS_BY_PLACE, Config.POINTS_ANY_FINISH)`):
  `{10, 8, 6, 5, 4, 3, 2, 1}`, depois 1 por chegar. Cada membro da dupla ganha os pontos da inscrição.
- Placar do servidor: `leaderstats` (Folder) com `IntValue` "Pontos" e "Vitórias" por jogador
  (`src/server/Players/Scoreboard.luau`) — técnica padrão, aparece na lista de jogadores do Roblox e o
  cliente lê sem RemoteEvent. Zera quando o jogador sai. Ordem: pontos ↓, vitórias ↓, nome ↑
  (`Scoring.sortBoard`).
- Durante a corrida `Place` do jogador = colocação provisória da inscrição quando ela chega.

### 3.5 Convite de dupla (Etapa 2; lógica pura `Logic/Duos.luau`, servidor `Players/Duos.luau`)

Estado: `pairs[userId] = parceiro`, `invites[from] = { to, expiresAt }`. Ações (todas pelo servidor):
- `invite(from, to, now)`: ok se `from ≠ to`, nenhum dos dois tem dupla, sem convite pendente de `from`,
  ≥ 2 s desde o último convite de `from`; expira em `DUO_INVITE_SECONDS` (30).
- `accept(to, from, now)`: ok se o convite existe e não expirou e nenhum dos dois tem dupla; forma a
  dupla e apaga todos os convites que envolvam os dois.
- `decline(to, from)`; `leave(userId)` desfaz a dupla; `removePlayer(userId)` = `leave` + apaga convites.
Valem em qualquer fase, mas só entram na corrida na próxima foto de largada. A dupla vale até um dos
dois sair ou desfazer. Em modo com `duosAllowed=false` a dupla continua formada, mas corre solo.

## 4. Rede

`src/shared/Net/Remotes.luau`: `initServer()` cria `ReplicatedStorage.Remotes` (Folder) com os
`RemoteEvent` abaixo; `get(name): RemoteEvent` no cliente usa `WaitForChild` (no servidor, `FindFirstChild`).
`src/shared/Net/State.luau` (puro): nomes de fases, atributos e tipos — é a interface entre Sonnet 1 e 2.

| Remote | Direção | Carga | Validação no servidor |
|---|---|---|---|
| `MapReady` | C→S | `mapName: string` | string ≤ 64 e igual ao mapa atual; fase `Loading`; 1 vez por rodada |
| `Fell` | C→S | `reason: string` | string ≤ 32; ≤ 1 a cada 0,5 s; jogador com personagem; só conta estatística |
| `Respawned` | S→C | `reason: string` | — |
| `RaceResults` | S→todos | `ResultsPayload` | — |
| `Vote` (E2) | C→S | `mapName` | fase `Intermission`; nome entre as opções; troca o voto anterior |
| `DuoRequest` (E2) | C→S | `{ action: "invite"/"accept"/"decline"/"leave", userId: number? }` | tipos; alvo no servidor; regras de 3.5; ≤ 4 por s |
| `DuoUpdate` (E2) | S→C | `{ kind: "invited"/"formed"/"declined"/"disbanded"/"error", userId: number, text: string }` | — |

Estado replicado por **atributos** (chega sozinho a quem entra depois e tem sinal de mudança):

`ReplicatedStorage.RoundState` (Folder): `Phase` (string), `PhaseEndsAt` (número, tempo do servidor;
0 = sem prazo), `RoundId` (número), `MapName`, `MapDisplayName` (string, "" no lobby), `CheckpointCount`,
`RaceStartAt`, `FirstFinishAt` (0 = ninguém), `Deadline` (recalculado quando alguém chega), `Racers`,
`FinishedCount`, `ModeId`, `ModeName` (string), `PlayersCollide`, `DuosAllowed` (bool). Etapa 2:
`VoteOptions` (nomes separados por vírgula) e `Votes_<mapName>` (número).

`Player` (atributos): `InRace` (bool), `Checkpoint`, `RespawnIndex` (número), `Finished` (bool),
`FinishTime` (s desde a largada, -1 = não), `Place` (0 = não), `Falls`, `PartnerUserId` (0 = sem dupla).

```lua
type ResultRow = { place: number, userIds: { number }, names: { string }, time: number,
	checkpoint: number, points: number }               -- time = -1 se não chegou
type ResultsPayload = { roundId: number, mapName: string, mapDisplayName: string, modeName: string,
	checkpointCount: number, rows: { ResultRow } }     -- até 50 linhas, alguns KB
```
`names` usa `DisplayName` do jogador. `State.luau` exporta esses tipos, `State.Phase` (as 6 fases),
`State.RoundAttr` e `State.PlayerAttr` (tabelas nome → string) e `State.Remote` (nomes dos remotes).

## 5. Tela do jogador (`src/client/UI/`)

Uma `ScreenGui` "GincanaHud", `ResetOnSpawn=false`, `IgnoreGuiInset=false`,
`ScreenInsets=DeviceSafeInsets`, criada por código. Tamanhos em escala com `UISizeConstraint` e
`UITextSizeConstraint` (texto mínimo 14, botões com no mínimo 44 px de altura); nada no canto superior
esquerdo (menu do Roblox) nem no inferior direito (botão de pulo no celular). Fonte `GothamBold`
(`Enum.Font`), painéis escuros com 30 % de transparência e `UICorner`. Um único `RenderStepped` atualiza
os relógios a partir de `PhaseEndsAt`/`RaceStartAt` e `workspace:GetServerTimeNow()`.

```
LOBBY / INTERVALO                         CONTAGEM
┌──────────────────────────────┐         ┌──────────────────────────────┐
│   Próxima rodada em 12 s     │ barra   │  Píer na praia · Clássico    │
│   Modo: Clássico             │         │             3                │ (enorme, some com "VAI!")
│              [Placar]        │         └──────────────────────────────┘
└──────────────────────────────┘
CORRIDA                                   CORRIDA (alguém chegou)
┌──────────────────────────────┐         ┌──────────────────────────────┐
│  1:23.4        Checkpoint 2/5│         │  Restam 0:32!   Checkpoint 4/5│ (vermelho)
│  Píer na praia               │         │  Fulano chegou em 1º!        │ (aviso 3 s)
└──────────────────────────────┘         └──────────────────────────────┘
VOCÊ CHEGOU                               QUEDA
│  Você chegou! 3º · 1:02.35   │         │ (tela pisca branco 0,3 s)     │
│  Aguardando os outros… 0:21  │         │  Voltando ao checkpoint 2     │ (1 s)
RESULTADO (painel central, rolável)       ENTROU NO MEIO
┌ Resultado — Píer na praia ───┐         │ Rodada em andamento —        │
│ 1º Fulano            0:58.10 +10│       │ você entra na próxima. 0:41  │
│ 2º Ana & Bia         1:01.02 +8 │
│ …  (até 50 linhas, a sua em amarelo)
│ –  Zé     não chegou · CP 3/5  │
│ Seu tempo: 1:02.35 (3º)        │
└───────────── fecha sozinho no intervalo ┘
```
- Resultado: `ScrollingFrame` (largura `min(90 %, 520 px)`, altura 70 % da tela) com `UIListLayout` e
  `AutomaticCanvasSize=Y`; linhas de 32 px criadas a cada `RaceResults` (50 linhas é leve); rola até a
  linha do jogador. Botão "Fechar" (44 px).
- Placar: botão "Placar" (canto superior direito) abre painel rolável com os `leaderstats` de todos,
  ordenado por `Scoring`-equivalente local (pontos, vitórias, nome); atualiza enquanto aberto.
- Textos de tempo e colocação vêm de `Logic/Format.luau` (puro): `time(s) → "1:02.35"`,
  `clock(s) → "0:32"` (arredonda para cima), `ordinal(n) → "3º"`, `names({...}) → "Ana & Bia"`.
- O efeito de queda escuta `Respawn.onLocalFall`.

## 6. Etapas 2 e 3 (resumo para não fechar portas)

- **Votação (E2)**: `Logic/Vote.luau`: `pickOptions(maps: {{name, order}}, last: string?, n, rng)` (sorteia
  n entre `Order ≥ 1`, sem repetir o último se houver opções), `tally(votes: {[userId]: name}, options,
  rng)` (empate → sorteio; sem votos → sorteio). Painel com 3 botões grandes e contagem.
  `MapSelector.chooseMap` passa a usar o resultado. Não mexe no `RoundService`.
- **Duplas (E2)**: seção 3.5 + painel "Dupla" no lobby (lista de jogadores com "Convidar"; convite
  recebido com "Aceitar"/"Recusar"; "Desfazer dupla") + liga `duosAllowed=true` no `Classico`. Exemplo de
  segundo modo para o dono escolher: `Empurra` (`playersCollide=true`).
- **Melhores tempos (E3)**: `src/server/Data/BestTimes.luau` + `Logic/BestTimes.luau` (fusão pura).
  DataStore `"PlayerData"`, chave `"u_<userId>"`, valor com versão e **indexado por modo**:
  `{ v = 1, modes = { [modeId] = { best = { [mapName] = segundos }, rounds = n } } }`. Leitura passa por
  `Logic/BestTimes.migrate(raw) -> dados v atual` (pura, testada), para um campo novo por modo (ex.:
  `rating`) entrar sem migração dolorosa. Consome o `RoundRecord` via `onRoundFinished`.
  Carrega no `PlayerAdded` com até 3 tentativas (1, 2, 4 s); se falhar, marca `dataOk=false` e **nunca
  grava** para esse jogador na sessão (não sobrescreve dados bons). Grava com `UpdateAsync` (fusão =
  menor tempo por mapa) quando o tempo melhora, no máximo 1 vez a cada 60 s por jogador, no
  `PlayerRemoving` e no `game:BindToClose` (orçamento: 60 + 10 × jogadores pedidos/min — 50 jogadores
  cabem). Tudo em `pcall`; falha nunca para a rodada. Atributo `PersonalBest` no jogador para a tela.
  No Studio exige "Enable Studio Access to API Services"; sem isso o jogo roda e só não salva.
- **Espectador (E3)**: só no cliente: depois de `Finished`, botões "◀ ▶" trocam
  `Camera.CameraSubject` entre humanoides de corredores com `InRace and not Finished`; "Voltar" devolve.
  Até lá quem chegou fica andando em cima do Finish.
- **Ranked (futuro, não confirmado)**: módulo puro `Logic/Ranked.luau` consome o `RoundRecord` por modo.
  Pontuação pela colocação relativa: `1 - (place - 1) / (participants - 1)` mapeada em ganho/perda
  (não chegou e saiu no meio = pior posição); a rodada só vale com `participants ≥ RANKED_MIN` (ex.: 4)
  e em modo marcado `ranked = true` em `Modes`. Guarda `modes[modeId].rating` nos dados do jogador e
  publica num `OrderedDataStore` `"Ranked_<modeId>"` (chave `userId`, valor inteiro) para o placar global,
  lido com `GetSortedAsync` a cada poucos minutos. Exige mais antitrapaça que a Etapa 1: recusas
  `"suspect"` passam a invalidar a rodada do jogador (não só a amostra), checagem de velocidade entre
  amostras e de altura (voo), chegada mínima por mapa medida pelos melhores tempos honestos, e o modo
  ranked só em servidores com duplas definidas antes da largada (sem trocar parceiro para farmar pontos).

## 7. Divisão do trabalho da Etapa 1

**Sonnet 1** (servidor e lógica):
`src/shared/Logic/Modes.luau`, `DuoRule.luau`, `Race.luau`, `Scoring.luau`, `StartGrid.luau`,
`Geometry.luau`, `Entries.luau`; `src/shared/Net/State.luau`, `Net/Remotes.luau`; `src/shared/Respawn.luau`;
`src/server/Round/RoundService.luau`, `ModeSelector.luau`, `MapSelector.luau`, `MapLoader.luau`,
`RaceTracker.luau`; `src/server/Players/Collision.luau`, `Scoreboard.luau`; testes
`tests/modes.spec.luau`, `duo-rule.spec.luau`, `race.spec.luau`, `scoring.spec.luau`,
`start-grid.spec.luau`, `geometry.spec.luau`, `entries.spec.luau`.

**Sonnet 2** (tela): `src/client/UI/Hud.luau` (`Hud.start()`; cria a ScreenGui e liga as peças),
`UI/Theme.luau`, `UI/TopBar.luau`, `UI/Countdown.luau`, `UI/RaceHud.luau`, `UI/Results.luau`,
`UI/Scoreboard.luau`, `UI/FallFlash.luau`, `UI/Banner.luau`; `src/shared/Logic/Format.luau`;
`tests/format.spec.luau`.

**Interface entre os dois**: só a seção 4 (nomes exatos em `State.luau`) e `Respawn.onLocalFall`. Sonnet 2
usa `require(ReplicatedStorage.Shared.Net.State)` e `Remotes.get(State.Remote.RaceResults)` contando que
existam com esses nomes; não lê nada de `src/server`. `State.luau` deve conter exatamente:
`State.Phase = { Waiting, Intermission, Loading, Countdown, Racing, Results }` (valor = o próprio nome),
`State.RoundAttr` com as chaves/valores iguais aos nomes da seção 4, idem `State.PlayerAttr`,
`State.Remote = { MapReady, Fell, Respawned, RaceResults }`, `State.ROUND_STATE_FOLDER = "RoundState"`,
`State.REMOTES_FOLDER = "Remotes"`, `State.ARENA_FOLDER = "Arena"`, e os tipos `ResultRow`/`ResultsPayload`.
`MapReady` é enviado por `Respawn.initClient` (Sonnet 1): quando `RoundState.Phase == "Loading"` e
`Arena` tem o modelo `MapName` com StartPad, Finish e os `CheckpointCount` checkpoints.

**Ordem**: Sonnet 1 — `State`/`Remotes` → módulos puros com testes → `Collision`/`Scoreboard` →
`MapLoader` → `RoundService` (sem corrida: ciclo de fases) → `RaceTracker` → `Respawn`.
Sonnet 2 — `Format` com testes → `Theme`/`Hud` → barra e contagem → HUD de corrida → resultado → placar
→ queda e aviso de "entrou no meio".

**Testes exigidos (casos mínimos)**:
- `Modes`: padrão existe e é `Classico`; id desconhecido → padrão; `get` preenche campo ausente;
  `all` congelado; todo modo aponta para regras existentes em `DuoRule` (checagem cruzada feita no teste,
  que pode requerer os dois módulos).
- `DuoRule`: SecondArrives (nenhum, um, dois chegaram; parceiro saiu → vale o que ficou); FirstArrives;
  BestOfPair (parceiro à frente, atrás, saiu); Own.
- `Race`: solo chega e ganha 1º; ordem de checkpoints; pular checkpoint com tempo plausível aceita;
  chegada rápida demais → `"suspect"` e depois aceita com tempo plausível; fora de `startAt` ignora;
  dupla SecondArrives classifica no segundo; `applyRespawn` dá crédito do checkpoint do parceiro;
  `leave` do único corredor → `isOver`; `deadline` = min(limite, primeira chegada + graça);
  `ranking` com chegados, não chegados por checkpoint, empate por `seq`, quem saiu fora da lista;
  `toRecord` com `participants`, `left = true` para quem saiu, `time = -1` para quem não chegou.
- `Scoring`: pontos 1º..8º, 9º+ = 1, `place 0` = 0; `sortBoard` com empates.
- `StartGrid`: 50 em 40 × 24 sem repetir e dentro da margem; pad grande centrado; pad pequeno reduz
  espaçamento; 1 jogador no centro da primeira linha.
- `Geometry`: segmento atravessa, fica fora, começa dentro, paralelo à face, `frac` correto;
  `distance`.
- `Entries`: sem pares → todos solo; par com os dois presentes → dupla; par com um ausente → solo;
  `duosAllowed=false` → solo; ids das inscrições estáveis.
- `Format`: 0, 59.999, 62.35, 3600+; `clock` arredonda para cima; ordinais; nomes de 1 e 2.

**Critérios de aceite (rodados aqui)**:
```sh
cd roblox-gincana
lune run tests/run.luau                    # tudo passa, inclusive os 9 testes atuais
./tools/build.sh                           # gera build/gincana.rbxlx sem erro
lune run tools/validate-maps.luau          # continua passando
grep -rnE 'game|workspace|script\b|require|Vector3|CFrame|task\.' src/shared/Logic src/shared/Net/State.luau  # vazio
grep -rL -- '--!strict' src/server/Round src/server/Players src/client/UI src/shared/Logic src/shared/Net src/shared/Respawn.luau  # vazio
```
E revisão minha: nenhum arquivo fora das pastas da Equipe 2 e dos testes novos foi tocado; nenhum
`while true do wait()`; todo acesso a outro time em `pcall`.

**Valores novos em `Config.luau`** (pedido ao coordenador; tabelas internas também congeladas):
`MIN_PLAYERS = 1`, `INTERMISSION_SECONDS = 20`, `MAP_READY_TIMEOUT = 6`, `COUNTDOWN_SECONDS = 3`,
`RESULTS_SECONDS = 10`, `TRACK_HZ = 10`, `CHECKPOINT_ZONE_HEIGHT = 14`, `FALL_COOLDOWN_SECONDS = 1`,
`ANTI_CHEAT_MAX_SPEED = 60`, `ANTI_CHEAT_LAG_SECONDS = 1`, `START_SPACING = 4`, `START_MIN_SPACING = 3`,
`POINTS_BY_PLACE = {10, 8, 6, 5, 4, 3, 2, 1}`, `POINTS_ANY_FINISH = 1`, `DEFAULT_MODE = "Classico"`,
`FIXED_MAP = ""`, `DUO_INVITE_SECONDS = 30`. Até o coordenador incluir, o código usa
`(Config :: any).NOME or valor` num único módulo `src/server/Round/Settings.luau` (Sonnet 1) que o resto lê;
a tela não precisa de nenhum deles.

**Chamadas que o coordenador acrescenta**:
```lua
-- src/server/init.server.luau, depois do print atual:
require(ReplicatedStorage.Shared.Net.Remotes).initServer()
require(script.Players.Collision).init()
require(script.Players.Scoreboard).init()
require(ReplicatedStorage.Shared.Respawn).initServer()
require(script.Round.RoundService).start()   -- não bloqueia (task.spawn interno)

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
   no arquivo e o valor fica por conta do Studio). Com streaming, o cliente pode não ter o mapa que está a
   4000 studs do lobby, nem checkpoints para o `Respawn` local. 1500 peças por mapa cabem sem streaming.
2. **CONTRATO §5**: "Jogadores colidem ou não entre si conforme o modo da rodada. A Equipe 2 põe os
   personagens nos grupos `PlayersGhost` ou `PlayersSolid`; ambos colidem com `Default`. Obstáculo que usar
   grupo próprio precisa colidir com os dois." A troca só acontece entre rodadas.
3. **CONTRATO §2, `Kill`**: "Peça `Kill` é `Part` de forma `Block` com `CanTouch = true`; a Equipe 2 usa
   a caixa da peça como área de queda (servidor) e `Touched` (cliente)." Forma não-bloco funciona no
   cliente, mas a reserva do servidor usa a caixa inteira.
4. **CONTRATO §2, checkpoints/chegada**: "Os 14 studs acima de cada `Checkpoint` e do `Finish` são a área
   de detecção; o jogador passa por ela para seguir." (o validador da Equipe 1 pode conferir que nada
   sólido tampa essa área.)
5. **CONTRATO §4**: "O mapa da rodada fica em `Workspace.Arena`" e "`RoundStart` é gravado no
   carregamento, alguns segundos antes da largada; o atributo `RaceStartAt` em
   `ReplicatedStorage.RoundState` dá o instante da largada". Gravidade (`workspace.Gravity`) vale para o
   servidor todo, lobby incluído, durante a rodada.
6. **CONTRATO §1**: a Equipe 2 pode criar `tests/<modulo>.spec.luau` para seus módulos puros (sem tocar
   em `tests/run.luau`).
7. **Config.luau**: os valores da seção 7. Observação: `Config` não carrega no Lune (usa `Vector3`); por
   isso os módulos puros recebem os números por parâmetro. Se um dia quiserem testar a própria Config,
   bastaria `MAP_ORIGIN` virar três números.

## 9. Riscos que só o teste no Studio revela (do mais grave ao menos)

1. **Personagem preso na contagem e solto na largada.** Prender a raiz (`Anchored`) pelo servidor tira a
   posse de rede; ao soltar, a posse volta ao cliente. Observar: no "VAI!" o personagem anda na hora, sem
   tranco nem voltar para trás. Plano B: não prender; `WalkSpeed=0` e `JumpHeight=0` na contagem e
   restaurar (16 e 7,2) na largada, com o portão segurando.
2. **Cair do StartPad ao ser teleportado** (mapa ainda não chegou ao cliente). Observar: ao carregar, o
   personagem aparece em cima do pad. Plano B: subir `MAP_READY_TIMEOUT` e teleportar 6 studs acima.
3. **Teleporte do servidor brigando com a física do cliente** (queda pela reserva do servidor, volta ao
   lobby). Observar: depois de cair na água, o personagem reaparece no checkpoint uma vez, sem "puxão" de
   volta. Plano B: o servidor só manda `Respawned` e o cliente faz o `PivotTo`.
4. **Detecção de checkpoint e chegada.** Observar: a tela marca "Checkpoint k/N" sempre ao pisar no
   checkpoint, inclusive pulando por cima; a chegada conta ao tocar o piso verde; o tempo bate com o
   relógio da tela (±0,2 s). Plano B: aumentar `CHECKPOINT_ZONE_HEIGHT` / `TRACK_HZ`.
5. **`Touched` em peça `Kill` sem colisão.** Observar: cair na água devolve em menos de meio segundo.
   Plano B: no cliente, `workspace:GetPartsInPart(root)` a cada quadro filtrando a etiqueta `Kill`.
6. **Laço de quedas** (checkpoint perto de obstáculo ou abaixo do `KillY`). Observar o contador de
   quedas no resultado; se subir sozinho, o mapa está errado (Equipe 1) ou o cooldown é curto.
7. **Tela no celular**: abrir o emulador de dispositivo do Studio (celular deitado) e conferir que nada
   fica sob o botão de pulo nem sob o menu, e que o resultado rola com o dedo.
8. **Botão "Redefinir"**: ao usá-lo, voltar ao checkpoint sem morrer.

Só com servidor cheio (Etapa 4 ou depois de publicar):
- Tempo de replicação de um mapa de 1500 peças para 50 clientes: vários vão estourar o `MAP_READY_TIMEOUT`;
  observar quem cai na largada. Plano B: timeout maior ou mapa carregado já no início do intervalo.
- Custo do `RaceTracker` e das quedas: no console de desenvolvedor (F9 → Scripts), o `RoundService`
  deve ficar abaixo de 2 % de atividade.
- Modo com colisão: 50 corpos empurrando na saída podem arremessar gente (física resolvida em vários
  clientes). Plano B: alargar o espaçamento na largada para 5 e soltar em duas levas de 0,5 s.
- 50 teleportes na mesma batida no início da contagem: se travar, espalhar em 5 lotes de 10 por quadro.
- DataStore no `BindToClose` com 50 jogadores (Etapa 3): conferir no log que todas as gravações saíram.
