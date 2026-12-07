# Equipe 2 — Etapas 2 e 3: especificação

Continuação de `docs/equipe2-sistemas.md` (Etapa 1, já implementada e revisada). Tudo o que não for
dito aqui continua valendo de lá: convenções da seção 0, máquina de rodada, `Respawn`, rede.
Implementação: Sonnet 1 (servidor e lógica) e Sonnet 2 (tela), em paralelo, ao mesmo tempo.

## 0. Regra de ouro: tudo é aditivo

Nada foi jogado ainda. A partida solo da Etapa 1 tem de continuar funcionando **mesmo que todo o
código novo falhe**:
- Toda chamada do `RoundService` a módulo novo (`MapVote`, `Duos`, `PlayerData`, `MapCatalog`) passa por
  `pcall`; falha → `warn("[Gincana] ...")` e o comportamento da Etapa 1 (mapa pela regra antiga,
  variação padrão, todos solo, sem dados salvos).
- Na tela, cada painel novo entra na lista `builders` do `Hud` (já isola falhas por parte).
- Campos novos em tabelas de rede são opcionais para quem lê: o cliente trata ausência como
  "sem informação" (`type(x) == "number"` antes de usar).
- Nenhum nome existente de `State.luau` muda; só se acrescenta.

## 1. Votação no intervalo

### Regras
- No início do `Intermission`, o servidor sorteia até `Config.VOTE_OPTIONS` (3) **opções**. Cada opção é
  um par `(mapa, variação)`: mapa entre os válidos de `Order ≥ 1` (seção 6.1), sem repetir mapa entre
  as opções e sem o último mapa jogado quando houver mapas suficientes sem ele; variação sorteada
  **por opção**, independente, com peso `Config.VARIANT_WEIGHTS` (padrão Clássica 2, Empurra 1).
- Menos mapas válidos que 3 → menos opções (1 opção ainda aparece, sem precisar votar). Nenhum mapa
  de `Order ≥ 1` → sem votação (`VoteOptionCount = 0`) e vale a regra antiga (mapa `Order 0`).
- Só vota quem tem `Queued = true`. Pode trocar o voto até o fim do intervalo. Quem sai da fila ou do
  servidor perde o voto. Quem entra na fila no meio do intervalo pode votar.
- Fim do intervalo: mais votos vence; empate entre os mais votados ou zero votos → sorteio entre eles
  (zero votos = entre todas). O par vencedor define o mapa **e** a variação da rodada.
- `VariantSelector.chooseVariant()` continua sendo o único ponto de decisão da variação: passa a
  devolver `MapVote.result().variantId` se houver resultado válido, senão `Config.DEFAULT_VARIANT`.
  `MapSelector.chooseMap()` devolve o mapa vencedor se ainda for válido no catálogo, senão a regra
  antiga. Com `Config.FIXED_MAP ~= ""` não há votação (modo de teste): mapa fixo e variação padrão.

### Fluxo no `RoundService` (mudança mínima em `runCycle`)
1. Início do intervalo: `pcall(MapVote.open, lastMapName)` → publica as opções (atributos, seção 4).
2. `setPhase(Intermission, endsAt)`; espera como hoje.
3. Fim: `pcall(MapVote.close)` → `variantId = VariantSelector.chooseVariant()`,
   `mapName = MapSelector.chooseMap()`; **só então** `publishVariant(variant)` (antes era no início do
   intervalo; a tela mostra a variação por opção durante o intervalo).
4. `lastMapName = mapName` depois que a rodada carregou o mapa com sucesso.
Se a fila esvazia, `MapVote.cancel()` (limpa votos e atributos).

### Módulo puro `src/shared/Logic/Vote.luau` (Sonnet 1)
```lua
export type MapEntry = { name: string, order: number }
export type Weight = { id: string, weight: number }          -- lista ordenada por id
export type Option = { mapName: string, variantId: string }
Vote.weightList(weights: { [string]: number }, known: { [string]: boolean }): { Weight }
	-- ignora id desconhecido e peso ≤ 0; ordena por id (sorteio reprodutível); vazia → {}
Vote.pickVariant(weights: { Weight }, fallback: string, rng): string -- lista vazia → fallback
Vote.pickOptions(maps: { MapEntry }, last: string?, n: number, weights: { Weight },
	fallbackVariant: string, rng): { Option }
Vote.tally(votes: { [number]: number }, optionCount: number, rng): number -- userId → índice; devolve índice
Vote.counts(votes: { [number]: number }, optionCount: number): { number }
```
`rng(min, max)` inteiro, como na Etapa 1. Testes exigidos (`tests/vote.spec.luau`): `pickOptions` com
10 mapas não repete e não traz `last`; regra do `last`: é excluído só se sem ele ainda sobrarem ≥ n
mapas (com 3 mapas e `last` entre eles, traz os 3; com 4, traz os 3 outros); com 1 mapa traz 1;
`Order 0` nunca entra; `pickVariant` respeita pesos (rng fixo nos dois extremos) e cai no fallback com
lista vazia; `weightList` ignora desconhecidos; `tally` maioria, empate sorteia só entre empatados,
zero votos sorteia entre todos, voto fora de `1..optionCount` ignorado; `counts`.

### Servidor `src/server/Round/MapVote.luau` (Sonnet 1)
`init()` (liga o remote `Vote` e `Queue.onChanged`), `open(last: string?)`, `close()`, `cancel()`,
`result(): Option?`. Guarda `votes[userId]`. Recalcula `VoteCount{i}` a cada voto. Grava
`VotedOption` no jogador. `open` lê o catálogo (6.1) e `Config.VARIANT_WEIGHTS` via `Settings`.

## 2. Variações

`src/shared/Logic/Variants.luau`: `Classica` passa a `duosAllowed = true`; nova
`Empurra = { displayName = "Empurra", playersCollide = true, duosAllowed = true,
duoFinish = "SecondArrives", duoRespawn = "BestOfPair" }`. Nada mais muda: `Collision.apply` já troca
o grupo pelo `playersCollide`. Na largada com colisão o espaçamento 4 e o personagem preso já valem.
Teste: `Variants.all.Empurra.playersCollide == true`; as duas apontam para regras que existem.

## 3. Duplas

### Regras (as da seção 3.5 da Etapa 1, agora detalhadas)
- Estado no servidor: `partner[userId]`, `invites[from] = { to, expiresAt }`, `lastInviteAt[from]`.
- `invite(from, to)`: recusa com código se `from == to` (`"self"`), algum já tem dupla
  (`"busy_from"`/`"busy_to"`), `from` já tem convite pendente (`"pending"`), menos de
  `DUO_INVITE_COOLDOWN` (2 s) desde o último convite de `from` (`"cooldown"`). Expira em
  `DUO_INVITE_SECONDS` (30).
- `accept(to, from)`: convite existe e não expirou (`"no_invite"`/`"expired"`), ninguém com dupla →
  forma a dupla e apaga **todos** os convites que envolvem um dos dois. `decline(to, from)`.
- `leave(id)` desfaz a dupla (avisa o parceiro). `removePlayer(id)` = `leave` + apaga convites dele.
- Vale em qualquer fase; entra na corrida na próxima foto de largada. Durante a corrida, desfazer ou
  formar dupla não muda a inscrição corrente. Os dois precisam estar na fila; se só um está, corre solo.
- Regra de chegada e de retorno: a da variação (`SecondArrives` + `BestOfPair`), **ainda não
  confirmada pelo dono**: continua isolada em `DuoRule`, trocável pelo nome na variação.
- **Correção necessária da Etapa 1**: o `RoundService` lia `PartnerUserId` para montar as inscrições,
  mas esse atributo é zerado por `resetRaceAttributes`. Agora há dois atributos:
  `DuoPartnerId` = dupla formada no lobby (escrito só por `Duos`); `PartnerUserId` = parceiro **desta
  corrida** (escrito só pelo `RoundService`, como hoje). O `RoundService` monta os pares com
  `pcall(Duos.snapshot)` (`{ [userId]: partnerId }`; falha → `{}` = todos solo).

### Módulo puro `src/shared/Logic/Duos.luau` (Sonnet 1)
```lua
export type DuoState = { partner: { [number]: number }, invites: { [number]: { to: number, expiresAt: number } },
	lastInviteAt: { [number]: number } }
Duos.new(): DuoState
Duos.invite(s, from, to, now, expireSeconds, cooldown): (boolean, string)   -- código "ok" ou motivo
Duos.accept(s, to, from, now): (boolean, string)
Duos.decline(s, to, from): (boolean, string)
Duos.leave(s, id): number?                -- ex-parceiro
Duos.removePlayer(s, id): (number?, { { from: number, to: number } })  -- ex-parceiro, convites apagados
Duos.expire(s, now): { { from: number, to: number } }
Duos.incoming(s, to, now): { { from: number, expiresAt: number } }       -- ordenado por expiresAt
Duos.snapshot(s): { [number]: number }
```
Testes (`tests/duos.spec.luau`): cada código de recusa; aceitar forma e limpa convites cruzados (A→B,
C→B, B→D: B aceita A → os outros somem); convite expirado não aceita; `expire` devolve só vencidos;
`leave` simétrico; `removePlayer` com convites pendentes nos dois sentidos; `snapshot` tem as duas
direções; cooldown conta a partir do último convite.

### Servidor `src/server/Players/Duos.luau` (Sonnet 1)
`init()` liga `DuoRequest`, `PlayerRemoving` e um laço de 1 s para `expire`. `snapshot()`. Mantém
`DuoPartnerId` nos dois jogadores. Mensagens em `DuoUpdate` (seção 4), textos prontos em pt-BR:
"Ana quer fazer dupla com você", "Convite enviado para Bia", "Bia recusou", "Dupla com Bia formada",
"Bia desfez a dupla", "Bia saiu do jogo", "O convite expirou", "Bia já está em uma dupla",
"Espere um pouco para convidar de novo".

### Corrida em dupla (sem mudança de regra, só exibição)
- `Race.toRecord` e o `ResultRow` ganham `memberTimes: { number }` (mesma ordem de `userIds`; -1 =
  não chegou). Aditivo; testes de `Race` acrescentam esse campo.
- O cliente acha o parceiro pelo atributo `PartnerUserId` e lê os atributos replicados dele
  (`Checkpoint`, `Finished`, `FinishTime`) — sem remote novo.

## 4. Rede: acréscimos em `State.luau` (Sonnet 1 escreve; Sonnet 2 usa estes nomes)

```lua
State.RoundAttr.VoteOptionCount = "VoteOptionCount" -- 0 = sem votação
State.voteAttr(kind: string, index: number): string  -- função pura: kind ∈ Map, MapName, Variant,
	-- VariantName, Count → "VoteMap1", "VoteMapName1", "VoteVariant1", "VoteVariantName1", "VoteCount1"
State.PlayerAttr.VotedOption = "VotedOption"   -- 0 = não votou
State.PlayerAttr.DuoPartnerId = "DuoPartnerId" -- 0 = sem dupla formada
State.PlayerAttr.PersonalBest = "PersonalBest" -- s, -1 = sem recorde (mapa+variação da rodada)
State.PlayerAttr.PreviousBest = "PreviousBest" -- recorde antes desta rodada, -1 = não havia
State.PlayerAttr.NewRecord = "NewRecord"       -- bool, vale da fase Results até o próximo Loading
State.PlayerAttr.DataStatus = "DataStatus"     -- "loading" | "ok" | "off"
State.Remote.Vote = "Vote"; State.Remote.DuoRequest = "DuoRequest"; State.Remote.DuoUpdate = "DuoUpdate"
-- ResultRow ganha: memberTimes: { number }?
export type DuoUpdate = { kind: string, userId: number, text: string, expiresAt: number? }
```

| Remote | Direção | Carga | Validação no servidor |
|---|---|---|---|
| `Vote` | C→S | `index: number` | inteiro em `1..VoteOptionCount`; fase `Intermission`; `Queued`; ≤ 4 por s |
| `DuoRequest` | C→S | `{ action: "invite"/"accept"/"decline"/"leave", userId: number? }` | tabela; `action` conhecida; `userId` inteiro de jogador no servidor (exceto `leave`); ≤ 4 por s |
| `DuoUpdate` | S→C | `DuoUpdate` | — |

`DuoUpdate.kind`: `invited` (para quem recebe; `userId` = quem convidou; `expiresAt` em tempo do
servidor), `sent`, `formed`, `declined`, `disbanded`, `expired`, `cancelled` (o convite sumiu porque
um dos dois formou outra dupla ou saiu), `error`. O cliente mostra `text` como aviso de 3 s e usa
`kind`/`userId` para manter a lista de convites recebidos.

## 5. Melhores tempos salvos (`PlayerData`)

### Formato (DataStore **por modo**: `Config.DATA_STORE_NAME = "Gincana"`, chave `"u_<userId>"`)
```lua
{ v = 1, variants = { [variantId] = { best = { [mapName] = segundos }, rounds = n, finishes = n } } }
```
Recorde é **por mapa e variação** (com colisão o tempo é outro). `rating` por variação fica reservado
(campo futuro dentro de `variants[id]`; ranked não confirmado: **não implementar**). `migrate` é o único
caminho de leitura; versão maior que a conhecida → dados preservados e **somente leitura** na sessão.

### Módulo puro `src/shared/Logic/PlayerData.luau` (Sonnet 1)
```lua
PlayerData.VERSION = 1
PlayerData.empty(): Data
PlayerData.migrate(raw: any): (Data, boolean)  -- (dados saneados, podeGravar); nil/lixo → empty, true;
	-- tempos não numéricos, ≤ 0 ou NaN descartados; v > VERSION → (raw saneado, false)
PlayerData.applyRecord(data: Data, pending: Data, record: RoundRecord, userId: number, minSeconds: number)
	: { mapName: string, variantId: string, time: number, previous: number? }?  -- novo recorde ou nil
	-- soma rounds/finishes em data e em pending (pending guarda só a diferença ainda não gravada)
PlayerData.merge(stored: Data, pending: Data): Data -- best = menor; rounds/finishes = soma
PlayerData.bestFor(data: Data, variantId: string, mapName: string): number?
```
`applyRecord` usa o **tempo do próprio membro** (`memberTimes`), não o da inscrição; ignora tempo
`< minSeconds` (`DATA_MIN_RECORD_SECONDS = 5`, sanidade) e entradas `left`.
Testes (`tests/player-data.spec.luau`): `migrate` de nil, de string, de v=1 válido, de v=1 com lixo, de
v=2 (somente leitura); `applyRecord` solo melhora/não melhora/primeiro tempo, dupla usa o tempo do
membro, não chegou só conta `rounds`; `merge` de dois lados com mapas diferentes e iguais; `bestFor`.

### Servidor `src/server/Data/PlayerData.luau` (Sonnet 1)
- `init()`: `PlayerAdded` (e os já presentes) → `task.spawn(load)`; `PlayerRemoving` → `save(final)`;
  `game:BindToClose` → salva todos em paralelo e espera até 25 s; laço de 15 s que salva quem está
  "sujo" há ≥ `DATA_SAVE_INTERVAL` (60 s). Também escuta `RoundState.Phase`: ao entrar em `Loading`,
  grava em cada corredor `PersonalBest = bestFor(variante, mapa) or -1`, `PreviousBest = -1`,
  `NewRecord = false`.
- `load`: `DataStoreService:GetDataStore(name)` e `GetAsync` em `pcall`, até `DATA_LOAD_RETRIES` (3)
  tentativas (espera 1, 2, 4 s). Sucesso → `DataStatus = "ok"`. Falha → `"off"`, **nunca grava esse
  jogador na sessão**, um `warn` por servidor (não um por jogador). No Studio sem acesso à API, o
  primeiro erro já desliga o DataStore para o servidor inteiro (sem novas tentativas).
- `onRoundRecord(record)` (gancho do `RoundService`, **síncrono, sem yield**): para cada corredor com
  dados carregados, `applyRecord`; se novo recorde → `PreviousBest = previous or -1`,
  `PersonalBest = time`, `NewRecord = true`; marca sujo.
- `save(player)`: só se `DataStatus == "ok"`, gravável e `pending` não vazio; confere
  `DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync) > 0`
  (senão adia); troca `pending` por um vazio **antes** do `UpdateAsync`; a função de atualização faz
  `merge(migrate(old), enviado)` e devolve `nil` (cancela) se o `old` for de versão maior; se falhar,
  junta o enviado de volta ao `pending`. Tudo em `pcall`.
- Ordem no fim da rodada (mudança no `RoundService.runResults`): `Race.toRecord` → ganchos
  `onRoundFinished` (já em `pcall`) → `setPhase(Results)` → `RaceResults:FireAllClients`. Assim o
  `NewRecord` já está gravado quando o resultado chega.

## 6. Dez mapas em sequência sem intervenção

### 6.1 Catálogo de mapas (`src/server/Round/MapCatalog.luau` + puro `src/shared/Logic/MapCheck.luau`)
- No `RoundService.start`, `MapCatalog.scan()` percorre `ServerStorage.Maps` e monta, para cada modelo,
  um resumo `{ name, isModel, hasPrimary, finishCount, checkpointIndexes: {number}, timeLimit: any,
  killY: any, order: any, gravity: any }`; `MapCheck.check(summary): (boolean, { string })` decide.
  Inválido → fora do catálogo com um `warn` listando os problemas.
- `MapCatalog.list(): { MapEntry }` (válidos), `isValid(name)`, `markBad(name, motivo)`: quando
  `MapLoader.load` falha numa rodada, o mapa sai do catálogo até o fim da sessão e a próxima rodada
  vota sem ele.
- `MapCheck.timeLimit(raw: any, min, max, default): number`: limita o `TimeLimit` a
  `[MAP_TIME_LIMIT_MIN, MAP_TIME_LIMIT_MAX]` (30, 900); fora disso usa o limite e avisa. `MapLoader`
  passa a usar essa função.
- Testes (`tests/map-check.spec.luau`): resumo válido; sem PrimaryPart; 0 ou 2 Finish; checkpoints com
  buraco ou repetidos; `TimeLimit` não numérico, 0, 5000; `Order` fora de 0..10; `Gravity ≤ 0`.
- Nenhum mapa válido de `Order ≥ 1` nem `Order 0` → fase `Waiting` com aviso a cada 60 s (não laço de
  erro a cada 5 s).

### 6.2 Gravidade (mapa 8): **mantém** `workspace.Gravity` global
Alternativa considerada: gravidade só no corredor com `VectorForce` em cada personagem. Recusada: mexe
na física de 50 personagens de dono-cliente, é a técnica menos previsível sem Studio e muda o pulo
calculado pela Equipe 1. A global é propriedade replicada simples; o lobby é um piso plano e o modo 2
(cartas) não tem física, então pular mais alto no lobby durante o mapa 8 é inofensivo. Reforços:
`workspace.Gravity = 196.2` também no caminho de erro do `mainLoop` e no início de todo `Loading`
(antes de aplicar a do mapa).

### 6.3 Reforços que dão para fazer sem o Studio (Sonnet 1)
1. **Varredura da Arena**: no início de cada `Loading` e no caminho de erro, `Arena:ClearAllChildren()`
   depois de `pcall(Obstacles.stop)` em cada modelo que sobrou.
2. **Plano B da largada por configuração**: `Config.START_FREEZE = "Anchor"` (atual) ou `"WalkSpeed"`
   (`WalkSpeed = 0`, `JumpHeight = 0` na contagem; restaura os valores de `StarterPlayer` na largada e na
   limpeza). O dono troca uma linha se o risco 1 da Etapa 1 aparecer.
3. **Reserva de queda na água no cliente**: além do `Touched`, a cada `Heartbeat` em `Racing`,
   `workspace:GetPartBoundsInRadius(root.Position, 2.5, params)` com `OverlapParams` em modo `Include`
   só com as peças `Kill` do mapa (lista refeita quando `MapName` muda). Custo de uma consulta por quadro
   no próprio cliente; cobre o risco 5 da Etapa 1.
4. **`lastMapName` e `markBad`** (6.1) para não repetir o mesmo mapa quebrado em laço.

## 7. Espectador (Sonnet 2, só cliente)

- Quem pode assistir: em `Racing`, o jogador com `InRace and Finished`, **e também** quem está fora da
  corrida (no lobby). Alvos: jogadores com `InRace and not Finished` e `Humanoid` vivo.
- `src/shared/Logic/Spectate.luau` (puro, Sonnet 2): `Spectate.step(targets: { number }, current:
  number?, direction: number): number?` — lista ordenada de userIds; anda circularmente; atual sumiu →
  o mais próximo seguinte; vazia → nil. Testes: avanço, volta, volta circular, alvo sumiu, lista vazia.
- `UI/Spectate.luau`: botão "Assistir" (fundo central); ao assistir, `Camera.CameraSubject = humanoid`
  do alvo e barra "◀  Assistindo: Zé (CP 3/5)  ▶   [Voltar]". Alvo chegou ou saiu → próximo; sem alvos
  ou fase ≠ `Racing` → volta sozinho para o próprio `Humanoid`. Ao voltar sempre restaurar
  `CameraType = Custom` e o próprio humanoide (também se o próprio personagem renascer).

## 8. Telas novas (Sonnet 2)

Todas com as regras da Etapa 1 (escala, botões ≥ 44 px, nada no canto superior esquerdo nem no
inferior direito, textos pelo `Format`). Posição em celular deitado:

```
VOTAÇÃO (Intermission, só quem está na fila; abaixo da barra do topo, largura min(90 %, 600 px))
┌──────────────┐ ┌──────────────┐ ┌──────────────┐
│ Vulcão       │ │ Fábrica      │ │ Geleira      │   card = TextButton, altura 72 px
│ Clássica     │ │ Empurra      │ │ Clássica     │   o votado tem borda dourada (UIStroke)
│ 2 votos      │ │ 0 votos      │ │ 1 voto       │
└──────────────┘ └──────────────┘ └──────────────┘
Fora da fila: os mesmos cards sem botão, com "Entre na gincana para votar".

DUPLA (botão "Dupla" logo abaixo do botão da fila, borda esquerda; painel central rolável)
┌ Dupla ─────────────────────────────────┐
│ Sua dupla: Bia            [Desfazer]   │  ou "Você está sem dupla"
│ ─ Jogadores ─                           │
│ Ana                       [Convidar]   │  botão some se a pessoa já tem dupla ("em dupla")
│ Zé              convite enviado (0:24) │
│ Os dois precisam estar na gincana.      │
│                        [Fechar]         │
└─────────────────────────────────────────┘
CONVITE RECEBIDO (cartão abaixo da barra do topo, um por vez, some ao expirar)
│ Ana quer fazer dupla com você (0:27)  [Aceitar] [Recusar] │
AVISO (3 s, abaixo da barra): texto de DuoUpdate.

PARCEIRO NA CORRIDA (linha abaixo do "Checkpoint k/N")
│ Parceiro: Bia · CP 3/5 │  ou "Bia chegou · 0:58.10"  ou "Bia saiu"
Quem chegou primeiro em SecondArrives: "Você chegou! Esperando Bia… 0:21" (Place ainda 0).

CONTAGEM: abaixo do número, "Seu recorde: 1:02.35" (se PersonalBest ≥ 0).

RESULTADO: linha de dupla com 52 px e sublinha menor e apagada "Ana 0:58.10 · Bia 1:01.02"
(de memberTimes); rodapé do próprio jogador: "Seu tempo: 1:01.10 · novo recorde! (antes 1:02.35)"
em dourado quando NewRecord; sem recorde: "Seu tempo: 1:01.10 · recorde: 0:59.80".

ESPECTADOR: barra no centro inferior, acima da área do pulo/direcional.
```
`DataStatus == "off"`: nada de recorde na tela (nem "Seu recorde"), sem aviso de erro ao jogador.
Barra do topo no intervalo para quem está na fila: "Vote no próximo mapa · 0:12".

## 9. Divisão do trabalho

**Sonnet 1** (servidor e lógica; arquivos novos marcados +):
`src/shared/Logic/` + `Vote.luau`, + `Duos.luau`, + `PlayerData.luau`, + `MapCheck.luau`, `Variants.luau`,
`Race.luau` (`memberTimes`); `src/shared/Net/State.luau` (seção 4); `src/shared/Respawn.luau` (6.3.3);
`src/server/Round/` + `MapVote.luau`, + `MapCatalog.luau`, `MapSelector.luau`, `VariantSelector.luau`,
`MapLoader.luau`, `RoundService.luau`, `Settings.luau`; `src/server/Players/` + `Duos.luau`;
`src/server/Data/` + `PlayerData.luau`; testes + `vote`, + `duos`, + `player-data`, + `map-check`,
`variants`, `race` (`.spec.luau`).

**Sonnet 2** (tela): `src/client/UI/` + `VotePanel.luau`, + `DuoPanel.luau` (botão, painel, convite
recebido, avisos), + `PartnerHud.luau`, + `Spectate.luau`, `Countdown.luau` (recorde), `Results.luau`
(dupla, recorde), `TopBar.luau` (texto de voto e "Esperando parceiro"), `Hud.luau` (novos builders);
`src/shared/Logic/` + `Spectate.luau`, `Format.luau` (se precisar de algo novo); testes + `spectate`,
`format`.

**Interface entre os dois** (escrevem ao mesmo tempo, cada um contra este texto, não contra o código
do outro): a seção 4 inteira (nomes exatos), o formato de `ResultRow.memberTimes`, os textos e `kind`
de `DuoUpdate`, e o comportamento dos atributos da seção 5 (quando cada um é gravado). Sonnet 2 lê
atributos com as leituras tolerantes do `Theme.Context` e nunca lê `src/server`.

**Ordem**. Sonnet 1: `State` → `Variants` → `Vote`/`Duos`/`PlayerData`/`MapCheck` com testes →
`MapCatalog` + `MapVote` + seletores → `Duos` servidor + correção do `PartnerUserId` → `RoundService`
(intervalo, ordem do resultado, varredura, gravidade) → `PlayerData` servidor → `Respawn` (6.3.3) →
`START_FREEZE`. Sonnet 2: `Spectate` puro com testes → `VotePanel` → `DuoPanel` → `PartnerHud` →
contagem e resultado → `Spectate` tela → barra do topo.

## 10. Critérios de aceite (rodados aqui)

```sh
lune run tests/run.luau            # tudo passa, inclusive os testes da Etapa 1
lune run tools/check-syntax.luau   # sem erro
./tools/check.sh                   # se falhar só em tools/maplib (Equipe 1), ignorar
grep -rnwE 'game|workspace|script|require|Vector3|CFrame|task' src/shared/Logic   # vazio
grep -rn "PartnerUserId" src/server/Round/RoundService.luau  # só escrita, nenhuma leitura para montar pares
```
Revisão minha: cada chamada nova no `RoundService` em `pcall` com caminho de volta para a Etapa 1;
nenhum yield dentro de `onRoundRecord`; nenhum `SetAsync` (só `UpdateAsync`); nenhum nome antigo de
`State` alterado; `FIXED_MAP` não vazio desliga a votação.

## 11. Pedidos ao coordenador

**`Config.luau`** (novos): `VARIANT_WEIGHTS = table.freeze({ Classica = 2, Empurra = 1 })`,
`DUO_INVITE_COOLDOWN = 2`, `DATA_STORE_NAME = "Gincana"`, `DATA_SAVE_INTERVAL = 60`,
`DATA_LOAD_RETRIES = 3`, `DATA_MIN_RECORD_SECONDS = 5`, `MAP_TIME_LIMIT_MIN = 30`,
`MAP_TIME_LIMIT_MAX = 900`, `START_FREEZE = "Anchor"`. Já existentes e usados: `VOTE_OPTIONS`,
`DUO_INVITE_SECONDS`, `FIXED_MAP`, `DEFAULT_VARIANT`. (`Settings.luau` ganha os mesmos padrões.)

**`src/server/init.server.luau`** — trocar a última linha por:
```lua
local function optional(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then warn(`[Gincana] {label} desligado: {err}`) end
end
local RoundService = require(script.Round.RoundService)
optional("Duplas", function() require(script.Players.Duos).init() end)
optional("Votação", function() require(script.Round.MapVote).init() end)
optional("Dados salvos", function()
	local PlayerData = require(script.Data.PlayerData)
	PlayerData.init()
	RoundService.onRoundFinished(PlayerData.onRoundRecord)
end)
RoundService.start()
```
**`src/client/init.client.luau`**: nenhuma mudança (os painéis entram pelo `Hud`).
**Contrato**: nada novo. Só lembrar à Equipe 1 que o mapa 8 usa o atributo `Gravity` (contrato §2) e
que o validador deles deve continuar barrando `TimeLimit` fora de 30..900.

## 12. Riscos que só o Studio revela, e roteiro de teste

Riscos, do mais grave ao menos:
1. **Empurra com 2+ jogadores**: personagens colidindo arremessam um ao outro na largada ou ao soltar.
   Observar com 2 jogadores no StartPad. Plano B: espaçamento 5 (`START_SPACING`) e `START_FREEZE`.
2. **Câmera do espectador** não volta ao próprio personagem (tela presa olhando outro). Plano B: botão
   "Voltar" e a volta automática chamam a mesma função; se falhar, `CameraType = Custom` de novo.
3. **DataStore no Studio**: sem o lugar publicado e sem a opção de acesso, `DataStatus` fica `"off"`
   (esperado). Com tudo ligado, observar que o recorde sobrevive a sair e entrar.
4. **Painéis no celular**: votação e dupla podem cobrir o direcional; conferir no emulador.
5. **`GetPartBoundsInRadius`** derrubando quem passa **perto** da água sem tocar (raio 2,5): se
   acontecer, reduzir para 1,5.

Como rodar com 2 jogadores: no Studio, aba **Test** → em "Clients and Servers" escolher **2 Players** →
**Start**. Abrem 3 janelas (servidor e dois clientes); cada cliente é um jogador. A Output de cada
janela é separada: copiar a do **servidor** e a do cliente que falhou.

Para o DataStore funcionar no Studio: publicar o lugar (File → Publish to Roblox), depois
**Game Settings → Security → "Enable Studio Access to API Services"** ligado. Sem isso o jogo roda sem
salvar.

Roteiro (cada passo diz o que deve aparecer):
1. **Votação (1 jogador)**: entrar na gincana; no intervalo aparecem até 3 cards "mapa · variação" com
   contagem. Tocar num card → borda dourada, "1 voto". Trocar de card → o voto muda. Na largada, o
   mapa e a variação são os do card votado. Sem votar → um card sorteado. Rodada seguinte não repete
   o mapa anterior (com 3+ mapas).
2. **Votação (2 jogadores)**: cada um vota num card diferente → empate → um dos dois vence. Um jogador
   fora da fila vê os cards sem poder votar.
3. **Dupla (2 jogadores)**: A abre "Dupla" e convida B → B vê "A quer fazer dupla com você (0:30)";
   Recusar → A vê "B recusou". Convidar de novo → Aceitar → os dois veem "Dupla com … formada" e "Sua
   dupla: …". Os dois entram na gincana; na corrida aparece "Parceiro: B · CP k/N". A chega primeiro →
   "Esperando B…". B chega → resultado com uma linha "1º A & B" e a sublinha com os dois tempos. B cai
   depois de A passar um checkpoint à frente → B volta no checkpoint de A. Desfazer → os dois veem o
   aviso. Fechar a janela de B → A vê "B saiu do jogo".
4. **Empurra (2 jogadores)**: repetir até uma rodada "· Empurra" (ou `FIXED_MAP` + `DEFAULT_VARIANT =
   "Empurra"` na Config); os dois se empurram na pista e não se atravessam; no lobby voltam a se
   atravessar.
5. **Recorde** (lugar publicado e acesso ligado): correr duas vezes o mesmo mapa e variação. Na 2ª
   contagem aparece "Seu recorde: …"; se melhorar, o resultado diz "novo recorde! (antes …)". Sair,
   entrar de novo: o recorde continua na contagem.
6. **Espectador (2 jogadores)**: A chega; aparece "Assistir"; tocar → câmera em B, "Assistindo: B";
   B chega → câmera volta para A sozinha. Um jogador fora da fila também consegue assistir.
7. **Sequência**: deixar 3 rodadas seguidas rodarem sozinhas; nenhuma linha vermelha na Output.

Se falhar, mandar: passo, o que apareceu, todas as linhas `[Gincana]`/`[Obstacles]` e vermelhas da
Output do **servidor** e do cliente envolvido, e os erros da Script Analysis.
