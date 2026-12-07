# Equipe 1 — Pista: especificação (obstáculos, mapas, validador)

Documento do projetista da Equipe 1. Vale junto com `docs/CONTRATO.md` (vinculante) e `docs/PLANO.md`.
Sonnet 1 = obstáculos (`src/*/Obstacles/`). Sonnet 2 = mapas (`tools/maplib/`, `maps/`). Quem não
encontrar uma resposta aqui segue a regra mais simples compatível com o texto e anota no fim do trabalho.

Regras gerais: Luau com `--!strict` em todo módulo que roda no Roblox e nos módulos puros; identificadores
em inglês; comentários em português. Nenhum obstáculo mata ou teleporta: quem derruba chama `Respawn.fall`.
Colisão entre jogadores **depende do modo da rodada** (Equipe 2): toda medida abaixo vale para até 50
jogadores que se atravessam **ou** se empurram. Nada de nome, fase ou visual copiado de jogo existente.

---

## 1. Arquitetura dos obstáculos

### 1.1 Três famílias, decididas por "o obstáculo carrega/empurra o personagem?"

| Família | Quem simula | Usada por | Por quê |
|---|---|---|---|
| **F — Física no servidor** | Peça solta (unanchored) movida por `HingeConstraint`/`PrismaticConstraint` no servidor, dona de rede = servidor | Sweeper, MovingPlatform, Pendulum, RollingLog, PushWall, RotatingDisc | Carregar e empurrar personagem é o que a física do Roblox faz de forma comprovada: o Humanoid acompanha a velocidade real do piso e recebe impulso real de colisão. Peça ancorada movida por CFrame não carrega nem empurra direito, e corrigir isso com script de "carona" é esperto demais para quem não pode testar. |
| **C — Animada no cliente pelo relógio** | Cada cliente calcula a pose/estado com `workspace:GetServerTimeNow() - RoundStart` e muda propriedades **localmente** | DisappearingFloor, Press, Laser, parte visual de FallingPlatform | Não carrega nem empurra: só some/aparece ou machuca. Custo zero no servidor e na rede, todos veem a mesma coisa porque o relógio é o mesmo, e o que o jogador vê é exatamente o que o atinge. |
| **P — Efeito no próprio personagem (cliente)** | O cliente aplica velocidade só no próprio `HumanoidRootPart` | Trampoline, Fan, Ice | O personagem é simulado pelo próprio cliente; velocidade aplicada pelo servidor num personagem de cliente é ignorada ou chega atrasada. |
| Estática | Ninguém (propriedade fixa) | Conveyor (velocidade de superfície ajustada uma vez no servidor), zona `Kill` | Técnica clássica de esteira: peça ancorada com `AssemblyLinearVelocity`. |

Por que não tudo no cliente: varredor e plataforma ancorados movidos por CFrame exigem script de carona e
de empurrão próprios — previsíveis no papel, imprevisíveis no jogo. Por que não tudo no servidor: piso que
some e prensa no servidor replicariam propriedades a 50 clientes toda hora e chegariam com atraso
(o jogador morreria por uma prensa que ainda via no alto).

Custo da família F com 50 jogadores: no máximo 40 montagens móveis por mapa (limite do contrato; o
`build()` do maplib recusa mais). Cada uma é uma peça (ou peça + solda), sem script por obstáculo: um
único laço `Heartbeat` no servidor atende todas e só escreve propriedade de constraint quando o alvo muda
(2 a 4 vezes por ciclo), nunca a cada quadro.

### 1.2 Regras de física (família F)

- No arquivo do mapa **tudo é Anchored** (o mapa fica em `ServerStorage` e é clonado; peça solta cairia
  antes de `start`). `start` cria attachments/constraints e só então solta as peças móveis.
- Ordem em `start` para cada peça móvel: criar constraints → `CustomPhysicalProperties =
  PhysicalProperties.new(Density, 0.5, 0, 1, 1)` com Density do tipo (padrão 3) → `Anchored = false` →
  `part:SetNetworkOwner(nil)` (em `pcall`). Sem `SetNetworkOwner(nil)` o Roblox dá a peça ao jogador mais
  próximo e ela treme e pode ser arremessada por ele: este passo é obrigatório.
- Força e torque "infinitos": `MotorMaxTorque`/`ServoMaxTorque`/`ServoMaxForce = 1e9`. Assim 10 jogadores
  em cima ou empurrando (modo com colisão) não freiam o obstáculo.
- Base fixa: quando o tipo não tem peça fixa própria, `start` cria `Anchor` (Part, Anchored, Size 0.2,
  Transparency 1, CanCollide/CanQuery/CanTouch = false) no CFrame da peça móvel, dentro do modelo do obstáculo.
- Attachments: posição e eixos sempre derivados do CFrame atual das peças (o mapa foi movido com `PivotTo`).
  Para eixo `axisW` (mundo): `att.Position = part.CFrame:PointToObjectSpace(pivotW)`,
  `att.Axis = part.CFrame:VectorToObjectSpace(axisW)`, `att.SecondaryAxis =` um vetor perpendicular, igual
  nos dois attachments (assim o ângulo/posição inicial é 0 e nada "pula" ao soltar).
- `NoCollisionConstraint` entre a peça fixa e a móvel quando se tocam (Hub/Arm, Pivot/Arm).
- Servo de vaivém: o alvo alterna entre dois valores segundo o relógio (`Motion`, §1.5); a velocidade do
  servo é tal que ele chega ~10% antes da troca (pequena pausa nas pontas).

### 1.3 Detecção de "encostou e caiu"

- Família F **nunca** derruba: empurra para a água/lava/vazio, e quem trata `Kill` e `KillY` é a Equipe 2.
- Família C que machuca (Press, Laser) detecta **no cliente, só para o próprio personagem**, por geometria
  pura (módulo `Hit`, testável), a cada quadro, com a mesma pose que o cliente acabou de desenhar. Não usa
  `Touched` (pouco confiável com peça ancorada movida por CFrame). Ao detectar: `Respawn.fall(character,
  Type)`, depois ignora qualquer outro perigo por 1,5 s (não repetir durante a volta ao checkpoint).
- `Respawn` é carregado na hora da chamada com `ReplicatedStorage.Shared:FindFirstChild("Respawn")`; se
  não existir, `warn` uma vez e segue (o módulo é da Equipe 2 e pode chegar depois).
- `Respawn.fall` não faz nada para quem não tem `InRace = true` no `Player` (contrato §3/§5); a trava de 1,5 s
  só é armada se `LocalPlayer:GetAttribute("InRace")` for verdadeiro.
- FallingPlatform é disparada no **servidor** por `Touched` (filtrado por `Players:GetPlayerFromCharacter` e
  `InRace = true`, para quem não corre não derrubar tábuas),
  porque precisa ser uma só para todos.

### 1.4 Arquivos e despacho

```
src/shared/Obstacles/        (Folder no jogo: ReplicatedStorage.Shared.Obstacles; módulos PUROS, sem require,
  Schema.luau                 sem game:GetService, sem construtor global, sem require de Config/MapContract — rodam no Roblox e no Lune)
  Motion.luau                -- horários e curvas de movimento (números in, números/strings out)
  Hit.luau                   -- testes geométricos (recebe CFrame/Vector3, usa só métodos e aritmética)
src/server/Obstacles/
  init.luau                  -- Obstacles.start/stop, tabela KINDS, laço Heartbeat único
  Physics.luau               -- anchorFor, hinge, prismatic, release
  Theme.luau                 -- aplica/restaura iluminação do mapa (§3.4)
  Kinds/<Type>.luau          -- um módulo por tipo que tem lado servidor
src/client/Obstacles/
  init.luau                  -- Obstacles.init, tabela KINDS, laço PreSimulation único
  LocalCharacter.luau        -- personagem/raiz/humanoid atuais, fall(reason) com trava de 1,5 s
  Kinds/<Type>.luau          -- um módulo por tipo que tem lado cliente
```

Registro: explícito. Cada `init.luau` tem `local KINDS = { Sweeper = require(script.Kinds.Sweeper), ... }`.
Tipo sem lado servidor (ou cliente) simplesmente não aparece na tabela daquele lado; tipo que não existe
em nenhuma das duas tabelas gera `warn` uma vez por mapa. Interface comum:

```lua
export type Ctx = {
	root: Model,                         -- raiz etiquetada Obstacle
	params: { [string]: any },          -- Schema.read(root): atributos com padrão e faixa aplicados
	elapsed: () -> number?,              -- GetServerTimeNow() - RoundStart do mapa; nil se ainda não há RoundStart
	onStep: (fn: (dt: number) -> ()) -> (), -- servidor: Heartbeat; cliente: RunService.PreSimulation
	own: (thing: Instance | RBXScriptConnection | () -> ()) -> (), -- destruído/desconectado/chamado na limpeza
}
export type Kind = { start: (ctx: Ctx) -> () }   -- mesmo formato nos dois lados
```

- **Servidor `Obstacles.start(map)`**: se o mapa já está ativo, chama `stop(map)` antes. `Theme.apply(map)`.
  Para cada descendente de `map.Obstacles` com a etiqueta `Obstacle`: `Schema.validate(root)`; se houver
  problema, `warn` com o nome e pula esse obstáculo; senão `pcall(kind.start, ctx)` (erro em um não para
  os outros). O mapa é achado subindo pelos pais até o `Model` que tem atributo `Order`.
- **Servidor `Obstacles.stop(map)`**: chama todas as funções de limpeza registradas por `own` daquele mapa
  (desconecta, destrói constraints/Anchor criados), apaga o estado, `Theme.restore()`. Não destrói o mapa.
- **Cliente `Obstacles.init()`**: `CollectionService:GetTagged("Obstacle")` +
  `GetInstanceAddedSignal("Obstacle")`; só aceita raízes que são descendentes de `Workspace`. Espera até 5 s
  (`WaitForChild`) pelas peças exigidas no Schema; se faltar, `warn` e ignora. Limpeza em
  `GetInstanceRemovedSignal` e em `root.Destroying`. Um único `PreSimulation` percorre os obstáculos ativos.
  Antes de `RoundStart` existir, cada tipo fica na pose de repouso (a do arquivo). O mapa da rodada fica em
  `Workspace.Arena`; `RoundStart` é gravado no carregamento, alguns segundos antes da largada
  (`ReplicatedStorage.RoundState.RaceStartAt`): os obstáculos já se movem durante a contagem, de propósito
  (o jogador vê o ritmo antes de largar). Nenhum obstáculo lê `RaceStartAt`.
- Grupos de colisão: a Equipe 1 não cria nem troca grupos; toda peça de obstáculo fica em `Default`, que
  colide com `PlayersGhost`, `RacersGhost` e `RacersSolid` (contrato §5).
- Lado cliente guarda o CFrame/Transparency/CanCollide originais no `start` e os restaura na limpeza.

### 1.5 Módulos puros (contratos exatos — Sonnet 1 implementa, Sonnet 2 pode usar)

`Motion` (todos os tempos em segundos; `u` = fase normalizada em [0,1)):
- `cycle(t, period, phase) -> u` = `(t/period + phase) % 1`.
- `shuttleAtEnd(t, travel, wait, phase) -> boolean`: ciclo `C = 2*(travel+wait)`, `s = cycle(t,C,phase)*C`;
  verdadeiro (alvo = ponta B) se `wait <= s < 2*wait + travel`.
- `swingSign(t, period, phase) -> number`: `1` se `cycle < 0.5`, senão `-1`.
- `pressDrop(u) -> number` em [0,1] (0 = no alto): `u<0.15`: `(u/0.15)^2`; `u<0.35`: 1; `u<0.85`:
  `1-(u-0.35)/0.5`; senão 0. `pressDanger(u) -> boolean` = `u < 0.35`.
- `vanishState(t, period, slot, slots, onFraction, phase) -> "Solid"|"Warning"|"Gone"`:
  `w = (t/period + phase - slot/slots) % 1`; `warn = math.min(0.6/period, onFraction/2)`;
  `Solid` se `w < onFraction - warn`, `Warning` se `w < onFraction`, senão `Gone`.
- `fallingState(since: number?, delay, respawn) -> "Idle"|"Shaking"|"Fallen"`.
- `pushOut(t, p) -> boolean` (PushWall): ciclo = `Wait + Reach/OutSpeed + HoldOut + Reach/BackSpeed`; fora
  durante `[Wait, Wait + Reach/OutSpeed + HoldOut)`.
- `laserOn(u, onFraction) -> boolean` = `u < onFraction`; `sweep(u) -> number` = `0.5 - 0.5*cos(2πu)`.

`Hit` (o personagem é amostrado em 3 pontos: pés `root - (0,2.5,0)`, `root`, cabeça `root + (0,2,0)`):
- `pointInBox(cf, size, p, margin) -> boolean` (p no espaço da caixa, `|x| <= size.X/2 + margin` etc.).
- `characterInBox(cf, size, rootPos, margin) -> boolean`: algum dos 3 pontos dentro.
- `pressCrushes(headCF, headSize, rootPos) -> boolean`: raiz dentro da projeção XZ da cabeça encolhida
  0,5 em cada lado **e** `rootPos.Y < fundoDaCabeça` **e** `fundoDaCabeça < rootPos.Y + 2.5`.
- `onPad(padCF, padSize, rootPos) -> boolean`: XZ dentro do topo (+0,5) e pés (`root.Y - 3`) entre
  `topo - 0.5` e `topo + 1.0`.

`Schema`: tabela `Schema.KINDS[Type] = { family = "F"|"C"|"P"|"S", parts = {nomes exigidos},
attributes = { [nome] = {kind = "number"|"string"|"Vector3", default = ?, min = ?, max = ?, required = bool,
oneOf = {...}?} } }` exatamente como o §2; `Schema.validate(root) -> {string}` (Type desconhecido, peça
exigida ausente ou não-BasePart, atributo de tipo errado, fora de faixa, obrigatório ausente) e
`Schema.read(root) -> params` (padrões aplicados, números limitados à faixa). Vector3 não tem padrão
(é sempre `required`, porque o Lune não tem `Vector3` global). Usa só `GetAttribute`, `FindFirstChild`,
`IsA`, `typeof`.

---

## 2. Catálogo (14 tipos + zona de queda)

Comum a todos: raiz é um `Model` em `map.Obstacles`, etiqueta `Obstacle`, atributo `Type`,
`ModelStreamingMode = Atomic`; peças com os nomes da coluna "Peças" como filhos diretos; tudo Anchored no
arquivo. `Phase` (number, padrão 0, faixa 0–1) existe em todo tipo cíclico. Peças decorativas extras
dentro do modelo têm nome começando com `Deco` e são ignoradas pelo código. Direções "locais" são no
espaço da peça citada; o maplib não gira peças em Y, então local = mapa.

| Type | Etapa | Fam. | Peças | Atributos (tipo, padrão, faixa) | Comportamento |
|---|---|---|---|---|---|
| `Sweeper` | 1 | F | `Hub` (eixo vertical passa pelo centro do Hub, direção UpVector do Hub), `Arm` (barra) | `Speed` (number, 90, -240..240, \|v\|≥20, graus/s, sinal = sentido) | Hinge Motor Hub→Arm; Arm solto. Velocidade na ponta (raio × rad/s) ≤ 35 studs/s (o maplib recusa mais). Arm: altura 2, fundo 0,75 acima do piso (pula-se por cima). |
| `MovingPlatform` | 1 | F | `Platform` | `Offset` (Vector3, obrigatório, \|v\| 4..80), `Speed` (8, 2..20), `Wait` (1, 0..5), `Phase` | Prismatic Servo Anchor→Platform no eixo `Offset.Unit`; alvo 0 ou \|Offset\| por `shuttleAtEnd(t, \|Offset\|/Speed, Wait, Phase)`. Topo mínimo 12×12 (cabem ~10 jogadores com colisão). Density 5. |
| `FallingPlatform` | 1 | S+C | `Tile` | `Delay` (0.8, 0.2..3), `Respawn` (4, 1..15) | Servidor: 1º `Touched` de personagem com estado Idle grava `TriggeredAt = GetServerTimeNow()`; após `Delay`, `Tile.CanCollide=false`; após `Delay+Respawn`, `CanCollide=true` e apaga `TriggeredAt`. Cliente: `fallingState`: Shaking = deslocamento local ±0,15 em X/Z (seno 20 Hz); Fallen = desce 6 studs em 1 s e Transparency→1, CanCollide=false local já no início de Fallen; Idle = original. Tile mínimo 8×8. |
| `DisappearingFloor` | 1 | C | 1+ `Tile` (cada um com atributo `Slot`, inteiro 0..Slots-1) | `Period` (4, 2..12), `Slots` (2, 1..6), `OnFraction` (0.65, 0.3..0.9; exige `OnFraction ≥ 1/Slots + 0.1`), `Phase` | Cliente por quadro: `vanishState`; Solid = original; Warning = pisca Transparency 0/0.5 a 6 Hz; Gone = Transparency 0.85 e CanCollide=false local. Só escreve propriedade quando muda. Servidor: nada. A regra do `OnFraction` garante que fileiras vizinhas ficam ambas sólidas por um tempo em cada ciclo. |
| `Trampoline` | 1 | P | `Pad` | `Power` (90, 50..160, velocidade vertical studs/s) | Cliente: se `Hit.onPad` e velocidade Y do root ≤ 1 e passou 0,4 s do último salto: `humanoid:ChangeState(Jumping)` e `root.AssemblyLinearVelocity = Vector3(v.X, Power, v.Z)`. Só vertical (impulso horizontal brigaria com o controle aéreo do Humanoid). Pad mínimo 8×8, cor de destaque. |
| `Press` | 1 | C | `Head` (no arquivo: posição ALTA) | `Drop` (8, 3..20), `Period` (3, 1.5..10), `Phase` | Cliente: `Head.CFrame = original - (0, Drop*pressDrop(u), 0)`; se `pressDanger(u)` e `Hit.pressCrushes` → fall("Press"). Head com CanCollide (vira parede quando embaixo). Altura do Head ≥ 8 (não dá para subir nele). Servidor: nada. |
| `Conveyor` | 2 | S | 1+ `Belt` | `Velocity` (Vector3, obrigatório, \|v\| ≤ 30, local ao Belt) | Servidor: `Belt.AssemblyLinearVelocity = Belt.CFrame:VectorToWorldSpace(Velocity)` no start, zero no stop. Visual: maplib põe faixas `Deco` em diagonal indicando o sentido. |
| `Pendulum` | 2 | F | `Pivot` (fixo), `Arm`, `Bob` | `Angle` (55, 10..80, graus), `Period` (3, 1.5..8), `Phase` | Hinge Servo Pivot→Arm, eixo = LookVector do Pivot (balança em X, atravessando a pista); `WeldConstraint` Arm–Bob criada no start; `TargetAngle = Angle*swingSign`; `AngularSpeed` (rad/s!) `= rad(2*Angle)/(Period/2)*1.1`. Bob Density 8. |
| `Ice` | 2 | P | 1+ `Surface` | `Accel` (12, 4..60, studs/s²) | Cliente: raio para baixo do root (4 studs, whitelist = Surfaces); sobre gelo, mantém `iceVel` horizontal que se aproxima de `MoveDirection*WalkSpeed` com aceleração `Accel`, aplicado por um `LinearVelocity` no `RootAttachment` (modo Plane, eixos X/Z do mundo, `ForceLimitMode.Magnitude`, `MaxForce = massa*400`), habilitado só sobre gelo. Surface com Material Ice. |
| `RollingLog` | 2 | F | `Log` (Cylinder, eixo X = atravessa a pista), `Deco*` suportes | `Speed` (120, -360..360, graus/s; positivo = topo anda para -Z, contra o avanço) | Hinge Motor Anchor→Log no eixo X local. Diâmetro 6–8: velocidade de superfície ≤ 10 studs/s. Density 5. |
| `PushWall` | 2 | F | `Block` | `Offset` (Vector3, obrigatório, \|v\| 4..30), `OutSpeed` (30, 5..60), `BackSpeed` (8, 2..30), `Wait` (1.5, 0..6), `HoldOut` (0.5, 0..3), `Phase` | Prismatic Servo; alvo por `pushOut`; ao trocar alvo troca também `Speed` (Out/Back). Block Density 10. Sempre empurra de lado para fora da pista ou para um vão. |
| `Fan` | 3 | P | `Zone` (invisível, CanCollide=false), `Deco*` hélice | `Strength` (40, 10..80), `Accel` (120, 30..400) | Cliente: se `characterInBox(Zone)`, componente vertical da velocidade do root aproxima-se de `Strength` com `Accel` (aceleração líquida: o passo devolve a gravidade, `Motion.fanVelocity`). Só vertical (UpVector do mundo). Cliente gira a peça `DecoBlades` se existir. |
| `Laser` | 3 | C | `Beam` (Neon, CanCollide=false, espessura ≤ 0,6) | `Mode` (string, "Blink", oneOf Blink/Sweep), `Period` (3, 1..10), `OnFraction` (0.5, 0.2..0.9), `Offset` (Vector3, obrigatório só em Sweep), `Phase` | Blink: visível e perigoso quando `laserOn`; desligado = Transparency 1. Sweep: sempre ligado, posição `original + Offset*sweep(u)`. Perigo: `characterInBox(Beam, margin 0.2)` → fall("Laser"). |
| `RotatingDisc` | 3 | F | `Disc` (Cylinder deitado: eixo do cilindro vertical) | `Speed` (30, -90..90, graus/s) | Hinge Motor Anchor→Disc eixo vertical. Borda ≤ 20 studs/s. Diâmetro ≥ 16. Density 5. |
| zona de queda | 1 | — | Part com etiqueta `Kill` em `KillZones` | — | Só maplib (contrato §3); sem código da Equipe 1. |

Etapa 1 (6): Sweeper e MovingPlatform (física: empurrar e carregar), DisappearingFloor e Press (relógio no
cliente, incluindo a morte detectada no cliente), Trampoline (velocidade no próprio personagem),
FallingPlatform (estado disparado no servidor + animação no cliente). O primeiro teste exercita as quatro
técnicas. Etapa 2 (+5): Conveyor, Pendulum, Ice, RollingLog, PushWall. Etapa 3 (+3): Fan, Laser, RotatingDisc.

---

## 3. Formato de mapa e `tools/maplib/`

O arquivo de mapa continua devolvendo `function(): Model`. Ele usa um construtor com **cursor** que anda
em +Z: cada trecho começa onde o anterior terminou. Unidades em studs. A construção é determinística
(sem `math.random`; para variação use `maplib.rng(seed)`, LCG com semente fixa).

### 3.1 API

```lua
local maplib = require("../tools/maplib")
return function()
	local m = maplib.new({ name = "Pier", displayName = "Píer", order = 1, timeLimit = 180,
		difficulty = 1, killY = -40, gravity = nil, theme = maplib.themes.Pier, width = 40 })
	m:startPad({ width = 48, depth = 28 })        -- StartPad centrado em (0,0,0), topo 0.5, StartGate em z = depth/2
	local deck = m:floor({ length = 40 })         -- devolve Section
	m:sweeper({ at = deck:at(20), radius = 18, speed = 70 })
	m:gap(4)
	m:checkpoint({ length = 12 })                 -- Index automático 1, 2, 3...
	...
	m:finish({ length = 16 })
	return m:build()
end
```

Estado do cursor: `m.z` (próximo Z livre), `m.top` (altura do topo do último trecho), `m.step` (passo de rota).
`Section` = `{ part(s), z0, z1, top, width, step, at: (self, dz, dx?) -> Vector3 }` (`at` = ponto no topo, a
`dz` do início do trecho).

| Função | Efeito |
|---|---|
| `startPad{width=48, depth=28, gate=true}` | StartPad (tag, PrimaryPart) + StartGate; passo 0 |
| `floor{length, width=m.width, x=0, rise=0, thickness=1, material?, color?}` | laje de `m.z` a `m.z+length`, topo `m.top+rise`; novo passo |
| `gap(length)` | só avança `m.z` |
| `ramp{length, rise, width?}` | `WedgePart`; `|rise|/length ≤ 0.6`; atributo `RouteRamp=true`; novo passo |
| `row{ {x, width, length, rise=0, zOffset=0}, ... }` | várias peças paralelas no mesmo passo (vigas, pedras); `m.top` = maior topo |
| `beams{count, beamWidth=3, length, spacing}` | açúcar de `row` centrado em x=0 |
| `stones{rows, cols, size=8, gapZ=3, gapX=2}` | uma `row` por fileira, cada fileira um passo |
| `checkpoint{length=12, width=max(m.width,40)}` | Checkpoint em `Checkpoints`, `Index` automático; novo passo |
| `finish{length=16, width=max(m.width,40)}` | Finish direto no modelo; novo passo |
| `part{size, cframe, color?, material?, collide=true}` | decoração/parede em `Geometry`, fora da rota |
| obstáculos de rota: `shuttles`, `fallingTiles`, `vanishingTiles`, `trampolines`, `fanLift`, `logs` | criam o obstáculo **e** o passo de rota (avançam o cursor) |
| obstáculos de lugar: `sweeper`, `press`, `pendulum`, `pushWall`, `laser`, `disc`, `conveyor`, `ice` | recebem `at` (Vector3) e não avançam o cursor |
| `build()` | cria `KillZones` pelo tema, `Theme`, confere limites (≤1500 peças, ≤40 família F, StartPad/Finish presentes) e devolve o Model |

Assinaturas dos construtores de obstáculo da Etapa 1 (todos gravam **todos** os atributos do §2
explicitamente, mesmo os iguais ao padrão):
- `m:sweeper{at, radius, speed=90, armHeight=2}` → Hub 2×(armHeight+1.5)×2 com fundo no topo do piso; Arm
  `(2*radius) × armHeight × 1.5`, fundo a 0,75 do piso, centro no eixo do Hub.
- `m:shuttles{length, size=12, xs={...}, speed=6, wait=1.5, phases={...}}` → um MovingPlatform por x:
  Platform `size×1×size`, topo = `m.top`, borda próxima a 1 stud do trecho anterior, `Offset =
  (0,0,length-size-2)`; avança `length`; um passo; cada Platform com `RouteSweep = Offset`.
- `m:fallingTiles{rows, cols, tile=8, gapZ=2, gapX=2, delay=0.8, respawn=4}` → um FallingPlatform por
  ladrilho; uma fileira por passo; começa com vão `gapZ`.
- `m:vanishingTiles{rows, cols, tile=8, gapZ=2, gapX=2, period=4, slots=2, onFraction=0.65}` → um único
  DisappearingFloor; `Slot = fileira % slots`; uma fileira por passo.
- `m:trampolines{xs, size=8, power=90}` → Pads 1 stud de espessura apoiados no trecho atual, na faixa final
  `[m.z - size - 1, m.z - 1]`; um passo com `RouteLaunch = power`; não avança `m.z` (o autor põe `gap` e o
  trecho alto em seguida).
- `m:press{at, size=Vector3(12,8,12), drop=8, period=3, phase=0}` → Head com fundo em `at.Y + drop`.

### 3.2 Atributos de rota (lidos pelo validador, ignorados no jogo)

Em toda peça caminhável da rota: `RouteStep` (inteiro ≥ 0). Opcionais: `RouteSweep` (Vector3, deslocamento
máximo da peça, mundo), `RouteLaunch` (number, velocidade vertical de saída), `RouteRamp` (bool),
`RouteVolume` (bool: Zone de Fan, conta como volume onde se flutua; topo = topo da zona). StartPad passo 0,
Finish o último passo.

### 3.3 Tema (`tools/maplib/themes.luau`)

`Theme = { track, trackAlt, edge, checkpoint, finish, start, hazard, accent, decor: Color3;
trackMaterial, decorMaterial: Enum.Material; kill = {kind = "Water"|"Lava"|"Goo"|"Void", color, material,
transparency, top = -8}; lighting = {ClockTime, Brightness, Ambient, OutdoorAmbient, FogColor, FogStart,
FogEnd, ColorShift_Top}; atmosphere = {Density, Offset, Color, Decay, Glare, Haze}? }`. `Void` não cria peça
Kill (só KillY). Peça Kill: `Part` com `Shape = Block`, `CanTouch = true`, `CanCollide = false`, Anchored, 2 de
espessura, cobrindo a caixa da pista + 150 de margem (se passar de 2048 em X ou Z, divide em blocos).
O maplib (Lune) não requer `MapContract`/`Config` (usam `Vector2`/`Vector3` globais e não carregam no Lune):
escreve os nomes de etiqueta/atributo/pasta como texto, iguais aos do contrato.
Cada mapa tem tema próprio (10 temas); o mapa pode sobrescrever campos.

### 3.4 Como a iluminação viaja com o mapa

O `build()` cria no modelo um `Configuration` chamado `Theme` com os atributos de `lighting` (mesmos nomes
das propriedades de `Lighting`) e, se houver, um filho `Atmosphere`. No jogo, `Obstacles.start` (servidor)
chama `Theme.apply(map)`: guarda os valores atuais de `Lighting` e as `Atmosphere` existentes (tira-as de
`Lighting`, sem destruir), aplica os atributos e clona a `Atmosphere`. `Obstacles.stop` restaura. Sem
`Theme` no mapa, nada muda. Pedido de registro no contrato no §7.

---

## 4. Validador de travessia

Arquivos (Sonnet 2): `tools/maplib/jump.luau` (puro), `tools/maplib/route-check.luau`
(`check(map: Model) -> {string}`), `tools/maplib/check.luau` (linha de comando: para cada
`build/maps/*.rbxm` roda `route-check` e `Schema.validate` em cada obstáculo; mapa com `Order = 0` e sem
`RouteStep` é "pulado"; sai com código 1 se algo falhar).

Números (`jump.luau`): `WALK_SPEED = 16`, `JUMP_HEIGHT = 7.2`, `GRAVITY = 196.2` — os padrões do Roblox
(Humanoid.WalkSpeed, Humanoid.JumpHeight, Workspace.Gravity) e do contrato §5. `g` = atributo `Gravity` do
mapa se houver; a altura do pulo continua 7,2 (com `JumpHeight`, o Roblox recalcula a velocidade pela
gravidade; gravidade baixa = pulo mais longo, não mais alto). `v0 = sqrt(2*g*7.2)` (53,15 a 196,2).
Alcance até cair a uma altura `dh` acima da partida: `reach(dh) = vh * (v0 + sqrt(v0² - 2*g*dh)) / g`.
**Margem: vale `gap ≤ 0.75 * reach(dh)` e `dh ≤ 0.7 * v0²/(2g)`** (subida máx. 5,0 studs a g normal). A
folga cobre reação humana, pulo atrasado e o tamanho do pé (ignorado, a favor da segurança).

| dh (studs) | -10 | -5 | 0 | +2 | +3 | +4 | +5 |
|---|---|---|---|---|---|---|---|
| vão máx. g=196,2 | 8,3 | 7,5 | **6,5** | 6,0 | 5,7 | 5,4 | 5,0 |
| vão máx. g=80 | 13,0 | 11,7 | 10,2 | 9,4 | 9,0 | 8,5 | 7,9 |

Trampolim: `v0 = RouteLaunch`, `vh = 16`; com Power 90: subida máx. 14,4, vão plano 11,0.

Algoritmo de `route-check`:
1. Agrupa peças com `RouteStep`; passos têm de ser 0..M sem buraco; passo 0 contém só o StartPad; passo M
   só o Finish; todo Checkpoint tem `RouteStep` e `RouteStep(Index k) < RouteStep(Index k+1)`.
2. Caixa de cada peça: AABB no mundo; topo = maxY (Ramp: entrada = minY, saída = maxY; Volume: entrada
   = minY, saída = maxY). `RouteSweep`: avalia 11 posições `rest + s*sweep`, s = 0, 0.1..1, e vale a melhor.
3. `canJump(a, b)`: `gap` = distância entre os retângulos XZ (0 se encostam/sobrepõem); `dh = entrada(b) -
   saída(a)`; passa se `gap ≤ 0.75*reach(dh)` e `dh ≤ subida máx.` (usando `RouteLaunch` de `a` se houver).
4. Passo k→k+1: toda peça de k+1 é alcançável de alguma de k, e toda peça de k alcança alguma de k+1
   (sem peça inútil nem beco).
5. Largura para 50 com colisão: em cada passo, a união dos intervalos X ≥ 24 **ou** (≥ 3 peças e extensão
   X ≥ 24). Checkpoint e Finish: largura ≥ 40 e profundidade ≥ 12 (mais que o contrato, para reaparecer
   com colisão).
6. Todo topo de rota fica ≥ 10 acima de `KillY`; plano Kill abaixo de todo topo de rota.
7. Área de detecção (contrato §2): a caixa com a projeção XZ de cada `Checkpoint` e do `Finish`, do topo até
   14 studs acima, não pode cruzar nenhuma peça com `CanCollide = true` (AABB, contando `RouteSweep` e o
   raio de `Sweeper`/`Pendulum`/`PushWall`), exceto a própria peça. Por isso nenhum obstáculo fica sobre
   checkpoint ou chegada.
Mensagens em português, citando o nome da peça e os números (`"vão de 7.2 entre TrechoB e Beam3 (máx 6.5)"`).

Testes (`tests/route-check.spec.luau`, mapas sintéticos feitos com o próprio maplib): passa
vão 6; falha vão 7 plano; falha subida 6; passa subida 9 a partir de trampolim; MovingPlatform cobre vão de
20 por `RouteSweep`; falha checkpoint fora de ordem; falha beco sem saída; falha passo estreito (uma viga
só); falha passo com buraco na numeração; falha peça sólida a 10 studs acima de um checkpoint. `tests/jump.spec.luau` confere a tabela acima (±0,05).

---

## 5. Os 10 mapas

| # | Mapa (`name`) | Tema visual | Mecânica marcante (só dele) | Mistura | Compr. | CPs | Tempo | Dif. | Gravidade/Kill |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Pier | madeira clara, cordas, água turquesa, meio-dia | barcos que vão e voltam + bate-estacas | Sweeper, MovingPlatform, Press, FallingPlatform, Trampoline, DisappearingFloor | 425 | 3 | 180 | 1 | normal / Water |
| 2 | Factory | aço, amarelo-e-preto, luz alaranjada interna | linha de montagem: esteiras que levam para baixo das prensas | Conveyor, Press, PushWall, Sweeper | 450 | 4 | 210 | 2 | normal / Goo (óleo) |
| 3 | Volcano | basalto escuro, lava neon, céu vermelho | campos de rocha que desaba sobre lava | FallingPlatform, MovingPlatform, Pendulum, DisappearingFloor | 420 | 4 | 210 | 3 | normal / Lava |
| 4 | Glacier | gelo azul, neve, neblina branca | rampas de gelo escorregadias com pêndulos atravessando | Ice, Pendulum, DisappearingFloor (gelo fino), Sweeper | 430 | 4 | 210 | 3 | normal / Water fria |
| 5 | Temple | pedra musgo, ouro velho, névoa verde | troncos rolantes em escada | RollingLog, DisappearingFloor, PushWall, Trampoline | 460 | 4 | 240 | 3 | normal / Goo (pântano) |
| 6 | Sky | branco e pastel, céu aberto | subida vertical por trampolins e correntes de ar | Trampoline, Fan, MovingPlatform, FallingPlatform | 480 | 5 | 240 | 3 | normal / Void |
| 7 | Carnival | listras vermelho/branco, neon, noite | carrosséis com varredores em cima | RotatingDisc, Sweeper, Pendulum (barco), Trampoline | 450 | 4 | 240 | 4 | normal / Water colorida |
| 8 | Station | metal branco, neon ciano, noite escura | gravidade baixa (80) com vãos longos e lasers | Laser, MovingPlatform, RotatingDisc, DisappearingFloor | 500 | 5 | 240 | 4 | 80 / Void |
| 9 | Castle | pedra cinza, bandeiras roxas, entardecer nublado | corredor de pêndulos em sequência + paredes que empurram | Pendulum, PushWall, Press (grade), DisappearingFloor (alçapões) | 480 | 5 | 270 | 4 | normal / Water escura (fosso) |
| 10 | Finale | arena branca e dourada, faixas de todas as cores | percurso longo com subida final por ventiladores | todos os 14 | 800 | 7 | 360 | 5 | normal / Water |

Mapas 2–5 usam só tipos das Etapas 1–2; mapas 6–10 podem usar os da Etapa 3. Vãos: mapas de dificuldade
1–2 usam no máximo 4; 3–4 até 5,5; 5 até o limite do validador. Todo trecho estreito tem alternativa lado a
lado. O mapa de teste `00_teste` continua (é usado em `tests/`), com `Order 0`.

### 5.1 Mapa 1 — Píer (detalhe; z = início→fim, topo em studs; x = centro)

Largura padrão 40, topo 0,5. Tema Pier: tábuas `WoodPlanks` (track `#C9A26B`, trackAlt `#A97F4F`), postes
`Wood` saindo de cada laje até a água (decoração, 2×10×2, a cada 12 studs nas bordas), água `#2FB5B5`
`Glass` transparência 0,25 com topo em -8, KillY -40. Luz: ClockTime 13, Brightness 3, FogEnd 1200,
Atmosphere Density 0,25, Haze 1.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` + gate em z=14.5 | 50 jogadores |
| T1 | Cais de entrada | 14..54 | `floor{40}` | grades `Deco` nas laterais só neste trecho |
| T2 | Pontões | 57..69, 73..85 | `gap(3)`, `floor{12}`, `gap(4)`, `floor{12}` | ensina o pulo |
| T3 | CP1 | 89..101 | `gap(4)`, `checkpoint{12}` | |
| T4 | Varredor | 101..141 | `floor{40}` + `sweeper{at=(0,_,121), radius 18, speed 70}` | ponta 22 studs/s; sem grade: quem é varrido cai na água |
| T5 | Bate-estacas | 141..181 | `floor{40}` + 3 `press` em x=-13,0,13, z=161, `size 12×8×12`, `drop 8`, `period 3`, phases 0, 0.33, 0.66 | estrutura `Deco` (pórtico) acima |
| T6 | CP2 | 181..193 | `checkpoint{12}` | |
| T7 | Vigas | 193..223 | `beams{count 5, beamWidth 3, length 30, spacing 8}` (x=-16,-8,0,8,16) | 5 caminhos paralelos |
| T8 | Patamar | 223..235 | `floor{12}` | descanso antes dos barcos |
| T9 | Barcos | 235..265 | `shuttles{length 30, size 12, xs -14,0,14, speed 6, wait 1.5, phases 0,0.33,0.66}` | Offset (0,0,16); vão 1 nas duas pontas |
| T10 | CP3 | 265..277 | `checkpoint{12}` | |
| T11 | Tábuas podres | 279..317 | `fallingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2}` (x=-15,-5,5,15) | |
| T11b | Tábuas que afundam | 319..357 | `vanishingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2, period 4, slots 2, onFraction 0.65}` | fileiras alternam |
| T12 | Plataforma dos trampolins | 359..371 | `gap(2)`, `floor{12}` + `trampolines{xs -12,0,12, size 8, power 90}` | |
| T13 | Píer alto | 375..395 | `gap(4)`, `floor{20, rise 9}` (topo 9.5) | só se chega pelo trampolim: do piso, subida 9 > 5; do Pad (topo 1.5), subida 8 e vão 5 ≤ 9,8 |
| T14 | Farol (chegada) | 395..411 | `finish{16}` topo 9.5 | farol `Deco` ao lado |

Totais: ~425 studs, 4 físicos (1 Sweeper + 3 MovingPlatform), 27 obstáculos, ~350 peças. Vãos de 2 a 4
(máx. 6,5): fácil de propósito. O varredor (raio 18) deixa 2 studs livres em cada borda: é intencional.

---

## 6. Divisão do trabalho da Etapa 1

### Sonnet 1 — obstáculos

Arquivos: `src/shared/Obstacles/{Schema,Motion,Hit}.luau`; `src/server/Obstacles/{init,Physics,Theme}.luau`;
`src/server/Obstacles/Kinds/{Sweeper,MovingPlatform,FallingPlatform}.luau`;
`src/client/Obstacles/{init,LocalCharacter}.luau`;
`src/client/Obstacles/Kinds/{FallingPlatform,DisappearingFloor,Press,Trampoline}.luau`;
`tests/obstacles-schema.spec.luau`, `tests/obstacles-motion.spec.luau`, `tests/obstacles-hit.spec.luau`.
Ordem: (1) `Schema` com os **14** tipos do §2 (Sonnet 2 depende dele); (2) `Motion`, `Hit` + specs;
(3) servidor init/Physics/Theme + 3 Kinds; (4) cliente init/LocalCharacter + 4 Kinds.
Os specs fazem `require("../src/shared/Obstacles/Schema")` etc. e usam `@lune/roblox` para CFrame/Vector3.
Testes exigidos: cada função de `Motion` nas bordas de fase (incluindo `phase` e `t` negativo);
`vanishState` nunca deixa duas fileiras vizinhas sem janela comum quando `OnFraction ≥ 1/Slots+0.1`;
`Hit.pressCrushes` (embaixo = sim, em cima da cabeça = não, ao lado = não); `Hit.onPad`; `Schema.validate`
acusa Type desconhecido, peça faltando, número fora da faixa, Vector3 obrigatório ausente; `Schema.read`
aplica padrão.

### Sonnet 2 — maplib, validador e Píer

Arquivos: `tools/maplib/{init,themes,obstacles,jump,route-check,check,topview,rng}.luau`;
`tests/maplib.spec.luau`, `tests/route-check.spec.luau`, `tests/jump.spec.luau`, `tests/pier.spec.luau`;
`maps/01_pier.luau`.
Ordem: (1) `jump` + spec; (2) maplib núcleo (`new`, `startPad`, `floor`, `gap`, `row`, `beams`,
`checkpoint`, `finish`, `part`, `build`, temas); (3) `route-check` + spec; (4) construtores dos 6 obstáculos;
(5) `01_pier.luau`; (6) `check.luau` e `topview.luau` (SVG com vista de cima XZ e de lado ZY de cada mapa em
`build/views/<Nome>.svg`: retângulo por peça, cor da peça, obstáculos contornados em vermelho).
Nada em `build/maps` além de `.rbxm` (o Rojo inclui essa pasta no jogo).

### Interface entre os dois (Etapa 1) — exatamente o que o maplib grava

| Type | Raiz (Model) | Filhos | Atributos na raiz | Atributos nos filhos |
|---|---|---|---|---|
| Sweeper | `Sweeper_<n>` | `Hub` (Part Cylinder em pé), `Arm` (Part) | Type, Speed | — |
| MovingPlatform | `MovingPlatform_<n>` | `Platform` | Type, Offset, Speed, Wait, Phase | Platform: RouteStep, RouteSweep |
| FallingPlatform | `FallingPlatform_<n>` | `Tile` | Type, Delay, Respawn | Tile: RouteStep |
| DisappearingFloor | `DisappearingFloor_<n>` | N × `Tile` | Type, Period, Slots, OnFraction, Phase | Tile: Slot, RouteStep |
| Trampoline | `Trampoline_<n>` | `Pad` | Type, Power | Pad: RouteStep, RouteLaunch |
| Press | `Press_<n>` | `Head`, `Deco*` | Type, Drop, Period, Phase | — |

Toda raiz: etiqueta `Obstacle`, `ModelStreamingMode = Atomic`, em `map.Obstacles`. Tudo Anchored.
Peças de obstáculo com colisão, `CanTouch = true` só em `Tile` de FallingPlatform; `Deco*` com
`CanQuery = CanTouch = false`. Runtime grava só `TriggeredAt` (FallingPlatform) — o maplib nunca grava.
`<n>` = contador por tipo no mapa, a partir de 1.

### Critérios de aceite (rodados aqui, todos precisam passar)

```sh
./tools/build.sh                          # gera Pier.rbxm e Teste.rbxm e o .rbxlx
lune run tools/validate-maps.luau         # 2 de 2 passam (contrato)
lune run tools/maplib/check.luau          # Pier: rota e Schema ok; Teste: pulado
lune run tests/run.luau                   # specs da Equipe 1 e dos outros passam
lune run tools/maplib/topview.luau        # cria build/views/Pier.svg
lune run tools/check-syntax.luau          # todo .luau compila (pega erro de sintaxe do código do Roblox)
```
Mais: `rg -n "Health *=|BreakJoints|:Kill\(|TakeDamage" src/*/Obstacles` vazio; `rg -n "\.CFrame *=" src/*/Obstacles`
não aparece aplicado a personagem; todo arquivo em `src/*/Obstacles` começa com `--!strict`; `Pier` tem
`Order 1`, 3 checkpoints, ≤ 40 físicos. Revisão minha antes do teste do dono.

---

## 7. Pedidos de mudança no combinado (para o coordenador)

1. **`RoundStart` em `MapContract.MapAttributes`**: o texto do contrato (§4) já o cita, a tabela de
   constantes não. Ambos os lados leem esse nome.
2. **Filho opcional `Theme` (Configuration) no modelo do mapa** (§3.4): atributos com nomes de propriedades
   de `Lighting` e filho opcional `Atmosphere`; aplicado e restaurado pela Equipe 1 em `Obstacles.start/stop`.
   Registrar no §2 do contrato para a Equipe 2 não mexer em `Lighting` durante a rodada (ou avisar se mexe).
3. **Atributos `Route*` nas peças** (§3.2): informativos, a Equipe 2 os ignora. Registrar para ninguém os
   remover ou usar.
4. **Fixar no contrato §5 que o pulo é por altura**: `StarterPlayer.CharacterUseJumpPower = false`,
   `CharacterJumpHeight = 7.2`, `CharacterWalkSpeed = 16`. Com `JumpHeight`, a gravidade baixa deixa o pulo
   mais longo e não mais alto, que é o que o validador calcula; se fosse `JumpPower`, mudariam todos os vãos.
5. **Ferramentas**: `tools/validate-maps.luau` chamar `tools/maplib/route-check.luau` e `Schema.validate`
   (ou `tools/build.sh` rodar `tools/maplib/check.luau`), e `build.sh` rodar `topview.luau`. Até lá rodamos
   os comandos do §6.
6. **Mapa de teste**: manter `maps/00_teste.luau` (usado por `tests/contract-check.spec.luau`); quando o
   coordenador trocar o spec para o Píer, a Equipe 1 o remove.

---

## 8. Riscos que só o Studio revela (ordem de gravidade) e o que observar no 1º teste

1. **Personagem não acompanha a plataforma móvel (barcos, T9)** — escorrega, treme ou é arremessado na
   chegada às pontas. Observar: ficar parado em cima por 3 vaivéns; pular em cima dela em movimento. Plano B:
   reduzir `Speed` a 4 e `Wait` 2; plano C: plataforma ancorada movida pelo servidor por CFrame a cada
   Heartbeat **com** `AssemblyLinearVelocity` igual à velocidade (o Humanoid usa a velocidade do piso).
2. **Varredor arremessa longe demais ou fica preso no jogador** (T4). Observar: ser atingido parado, pulando e
   encostado no Hub; ver se a barra perde velocidade. Plano B: `speed` 45, Density 10; plano C: barra com
   `CanCollide=false` + empurrão por script no cliente (velocidade horizontal de 40 ao tocar).
3. **Dono de rede**: obstáculo treme ou atrasa quando alguém encosta (sinal de que `SetNetworkOwner(nil)`
   falhou). Observar em Play Solo e, se possível, em servidor com 2 jogadores. A saída do servidor mostra
   `warn` se o `pcall` falhou.
4. **Morte injusta ou ausente na prensa** (T5): morrer ao lado da cabeça ou sobreviver embaixo. Plano B:
   ajustar a encolhida (0,5) e a altura (2,5) em `Hit.pressCrushes` — são números, o teste diz quais.
5. **Trampolim não lança ou lança fraco** (T12): o Humanoid no chão pode anular a velocidade. Observar: 10
   pulos seguidos; chegar ao píer alto. Plano B: aplicar a velocidade por 3 quadros seguidos; plano C:
   `Power` 110.
6. **Piso que some / tábua que cai fora de sincronia** entre jogadores ou com o servidor (outro jogador "em
   pé no ar"). Observar com 2 clientes. Esperado: diferença menor que ~0,1 s.
7. **Com colisão entre jogadores ligada**: fila nas vigas (T7) e nos trampolins, jogadores empurrando outros
   para fora de barcos e tábuas, aglomeração ao reaparecer no checkpoint, gente presa sob a prensa quando um
   grupo empurra. Observar no teste com amigos (Etapa 4) e, antes, em "Start Server" com 3–4 jogadores locais.
   Ajustes previstos: mais vigas (7), barcos 14×14, checkpoints 16 de fundo.
8. **Dificuldade**: tempo de 180 s e vãos de 3–4 no Píer são palpite; o dono diz se está fácil/difícil.
9. **Iluminação**: o `Theme` aplicado pelo servidor deve aparecer ao entrar no mapa e sumir no lobby.

Etapa 2 em diante (já sabidos): gelo (`LinearVelocity` pode travar o pulo — plano B: só sobrescrever a
velocidade horizontal no `PreSimulation`), tronco rolante (pode arremessar para cima; plano B: `Speed` 60),
ventilador (o Humanoid pode alternar estados; plano B: aplicar só quando em Freefall).
