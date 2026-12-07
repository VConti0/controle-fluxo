# Equipe 1 — Mapas 2 a 10 e construtores que faltam

Complementa `docs/equipe1-pista.md` (que continua valendo: catálogo §2, maplib §3, validador §4) e
`docs/CONTRATO.md`. O catálogo e o `Schema` **não mudam**: peças e atributos são os de lá. Nada foi
jogado ainda, então tudo aqui é conservador: vãos de 2 a 3 nos mapas fáceis e até 5 nos difíceis
(8 na gravidade baixa), subidas por rampa ou trampolim, parâmetros no meio das faixas.

Notação: `dz` = distância do início do trecho; um obstáculo "de lugar" recebe `at = trecho:at(dz, x)`.
Todo trecho tem a largura do mapa, salvo indicação. "F" = obstáculo com física no servidor.

---

## 1. Construtores dos 8 tipos novos

Regras comuns (iguais à Etapa 1): raiz `Model` `<Type>_<n>` em `Obstacles`, etiqueta `Obstacle`,
`ModelStreamingMode = Atomic`, **todos** os atributos do catálogo gravados explicitamente; tudo
`Anchored`; peças `Deco*` com `CanCollide = CanQuery = CanTouch = false`; peças exigidas com
`CanCollide = true`, `CanTouch = false` (exceto onde dito). O maplib nunca gira peça exigida em Y.
Construtor "de rota" cria passo(s) e avança o cursor; "de lugar" recebe `at` e não avança.

### 1.1 Assinaturas e padrões

| Construtor | Tipo | Assinatura (padrões) | Recusa (assert) |
|---|---|---|---|
| `m:conveyor{...}` | de rota | `length`, `width = m.width`, `speed = 8`, `dir = "back"` (`"back"`, `"forward"`, `"left"`, `"right"`), `rise = 0` | `back`: speed ≤ 10; `left/right`: speed ≤ 6; `forward`: ≤ 12 |
| `m:ice{...}` | de rota | `length`, `width = m.width`, `rise = 0` (≠ 0 = rampa de gelo), `accel = 12` | `\|rise\|/length ≤ 0.6`; `length ≥ 16²/(2·accel) + 2` |
| `m:logs{...}` | de rota | `count`, `diameter = 7`, `gap = 1.5`, `speed = 90`, `riseEach = 0`, `width = m.width` | velocidade de superfície `rad(\|speed\|)·d/2 ≤ 8`; `\|riseEach\| ≤ 1.5`; `6 ≤ d ≤ 8` |
| `m:discs{...}` | de rota | `count`, `diameter = 24`, `gap = 3`, `speeds = {30, ...}` (um por disco), `x = 0` | `d ≥ 24` (largura para 50); borda `rad(\|speed\|)·d/2 ≤ 12` |
| `m:fanLift{...}` | de rota (não avança) | `xs`, `width = 10`, `depth = 10`, `rise`, `strength = 40`, `accel = 120` | `6 ≤ rise ≤ 14`; trecho atual com comprimento ≥ `depth + 2`; o próximo chamado tem de ser `floor{rise = rise}` sem `gap` |
| `m:pendulum{...}` | de lugar | `at`, `width = m.width` (largura do trecho embaixo), `length = 14` (altura do pivô acima do piso), `angle = 45`, `period = 3`, `phase = 0`, `bob = Vector3(4,4,4)`, `frame = true` | `length ≥ bob.Y + 8`; alcance lateral `(length-1)·sin(angle) + bob.X/2 ≤ width/2` |
| `m:pushWall{...}` | de lugar | `at` (ponto no eixo da pista), `side = -1` (de que lado sai), `size = Vector3(4,6,10)`, `reach = 20`, `outSpeed = 20`, `backSpeed = 6`, `wait = 2`, `holdOut = 0.5`, `phase = 0` | `4 ≤ reach ≤ 30`; `reach ≤ m.width/2 + 6` (empurra até passar do meio, nunca para fora sozinho) |
| `m:laser{...}` | de lugar | `at`, `mode = "Blink"`, `height = 2.5` (centro do feixe acima do piso), `period = 3`, `onFraction = 0.5`, `offset = nil`, `phase = 0`, `span = m.width` | Sweep exige `offset`; `0.6 ≤ height ≤ 4` |

`sweeper` ganha `lift = 0` (§2.4). Os da Etapa 1 não mudam.

**Largura sob pêndulo.** O Bob só acerta quem está em pé enquanto o fundo dele fica abaixo de `T + 5`
(cabeça); mais alto, passa por cima. Com `length 14` e Bob 4 isso dá até ~10,5 studs do eixo (+1 de meio
corpo), qualquer que seja `angle`; com `length 18` e Bob 6, ~13,8. Numa pista de 36 sobravam faixas
livres de 7 nas bordas e o pêndulo virava enfeite. Por isso todo trecho com pêndulo é estreito (24 a
28; o barco, 32) e o pêndulo recebe o mesmo `width`.

### 1.2 Exatamente o que o maplib grava

`T` = topo do piso no ponto (`at.Y` ou `m.top + rise`); `z0` = início do trecho; `W` = largura.

| Type | Filhos (classe, forma, tamanho, CFrame) | Atributos na raiz | Nos filhos |
|---|---|---|---|
| Conveyor | `Belt`: Part, Block, `(W, 1, length)`, `CFrame.new(x, T-0.5, z0+length/2)`, Material `DiamondPlate`, cor `trackAlt`. `DecoArrow`×2 por seta, a cada 8 studs no eixo: Part `(0.6, 0.1, 3)`, em `T+0.05`, girada ±40° em Y formando um "V" que aponta para onde a esteira leva, cor `edge` | `Type`, `Velocity` = (0,0,-speed) back, (0,0,speed) forward, (-speed,0,0) left, (speed,0,0) right | Belt: `RouteStep`, `RouteDrift` (= Velocity, no mundo) |
| Ice | `Surface`: Part, Block, Material `Ice`, cor `accent`; plano: `(W, 1, length)` em `(x, T-0.5, z0+length/2)`; rampa: inclinada como a rampa do núcleo (§2.1) | `Type`, `Accel` | Surface: `RouteStep`, `RouteSlippery = 16²/(2·accel) + 2` (12,7 com accel 12), e `RouteRamp = true` se `rise ≠ 0` |
| RollingLog | por tronco i (1..count), depois de `gap`: `Log`: Part, **Cylinder** (eixo próprio X = atravessa a pista, sem rotação), `(W, d, d)`, `CFrame.new(0, T_i - d/2, zc)` com `T_i = m.top + i·riseEach` (topo do tronco rente ao piso), Material `Wood`; `DecoAxle`×2: Part `(1, 1, 1)` no centro do tronco em `x = ±(W/2+1)`. Um tronco por raiz; vão final `gap` depois do último | `Type`, `Speed` | Log: `RouteStep` (um passo por tronco), `RouteDrift = (0, 0, -rad(Speed)·d/2)` |
| RotatingDisc | por disco, depois de `gap`: `Disc`: Part, **Cylinder**, `(1, d, d)`, `CFrame.new(x, m.top-0.5, zc) * CFrame.Angles(0, 0, π/2)` (eixo do cilindro vertical, topo = `m.top`), cores alternando `accent`/`hazard` | `Type`, `Speed` | Disc: `RouteStep` |
| Fan | por x em `xs`: `Zone`: Part, Block, `(width, rise+4, depth)`, base em `m.top`, z de `m.z-depth` a `m.z`, Transparency 0.9, cor branca, `CanCollide = CanQuery = CanTouch = false`; `DecoBlades`: Part `(width-1, 0.4, depth-1)` em `m.top+0.2`, Metal | `Type`, `Strength`, `Accel` | Zone: `RouteStep` (um passo para as zonas), `RouteVolume = true` |
| Pendulum | `Pivot`: Part `(2,2,2)` em `(at.X, T+length, at.Z)`, sem rotação (LookVector −Z ⇒ balança em X, atravessando a pista); `Bob`: Part `bob` com fundo em `T+1`; `Arm`: Part `(0.8, L, 0.8)` do centro do Pivot ao topo do Bob (`L = length - 1 - bob.Y`). Com `frame`: em `Geometry`, `DecoPendulumPost`×2 `1.5 × 1.5` em `x = ±(width/2+2)`, de `T+length+1` até 2 abaixo da superfície Kill (em `Void`, até `T-20`), e `DecoPendulumBeam` `(width+6, 1.5, 1.5)` em `T+length+1.5`, sem colisão | `Type`, `Angle`, `Period`, `Phase` | — (não é rota) |
| PushWall | `Block`: Part `size`, centro `(side·(W/2 + size.X/2 + 0.5), T + 0.25 + size.Y/2, at.Z)` (recolhido fora da pista, 0,25 acima do piso para não arrastar), Material `decorMaterial`, cor `hazard` | `Type`, `Offset = (-side·reach, 0, 0)`, `OutSpeed`, `BackSpeed`, `Wait`, `HoldOut`, `Phase` | — |
| Laser | `Beam`: Part `(span, 0.4, 0.4)` em `(at.X, T+height, at.Z)`, Material `Neon`, cor `hazard`, `CanCollide = CanQuery = CanTouch = false`; Blink: `DecoEmitter`×2, colunas `(1.5, height+0.75, 1.5)` em pé na borda do piso (`x = ±(span/2-0.75)`); Sweep: `DecoTrack`×2 `(0.5, 0.2, |offset|+1)` em cima da borda do piso (`x = ±(span/2-0.25)`) marcando o curso | `Type`, `Mode`, `Period`, `OnFraction`, `Phase`, e `Offset` só em Sweep | — |

Nenhum `Deco` toca peça que se move (o tronco gira; os `DecoAxle` ficam a 1 stud da ponta dele).
Contagem de física (≤ 40): Pendulum, RollingLog, PushWall, RotatingDisc contam; Conveyor, Ice, Fan e
Laser não.

### 1.3 O que o validador de travessia aprende

| Caso | Regra nova em `route-check.luau` | Teste em `tests/route-check.spec.luau` |
|---|---|---|
| Esteira / tronco (`RouteDrift`) | Ao saltar de `a` com deriva `D`: velocidade horizontal `vh = 16 + min(0, D·u)`, `u` = direção XZ do centro de `a` ao de `b`; `jump.maxGap` ganha o parâmetro `vh`. Andar: reprova se `D.Z < -10` ou `\|D.X\| > 6` ("esteira forte demais") | vão 3 de esteira contra a 6 passa; vão 5 de esteira contra a 8 falha; esteira a favor não alarga o vão |
| Gelo (`RouteSlippery`) | Se `b` tem `RouteSlippery = s`, a profundidade de `b` em Z tem de ser ≥ `s` ("pouso em gelo curto: X < s") | gelo de 10 depois de vão falha; de 16 passa |
| Ventilador (`RouteVolume`) | Já entra pela base; **sai sem pulo**: de um volume, `launch = 0` (só queda, `vh = 16`). Com o próximo piso 4 abaixo do topo da zona e encostado, passa | zona com topo = piso + 4 passa; zona mais baixa que o piso falha |
| Rampa inclinada | `RouteRamp`: entrada = `minY + Size.Y` (topo da ponta baixa), saída = `maxY` | rampa de 20 com subida 5 liga dois pisos |
| Pêndulo, parede, laser perto de checkpoint | **Regra 8 (reaparecer seguro):** o alcance de Sweeper, Pendulum (esfera), PushWall, Press (com a descida) e Laser (Beam ∪ Beam+Offset, mesmo sem colisão) fica a ≥ 6 studs em XZ da caixa de cada `Checkpoint` (Y de topo a topo+8) | pêndulo a 4 de um checkpoint falha; laser sobre o checkpoint falha |
| Disco como piso | nada novo: é peça de rota comum (AABB quadrada; o maplib só faz discos centrados, onde o vão no eixo é exato) | carrossel de 24 com vão 3 passa |
| Gravidade 80 | já existe; acrescentar o caso do mapa 8 | vão 8 passa com `Gravity = 80` e falha sem |

`largestGap` e `check.luau` passam a imprimir também a maior subida e o número de passos.

---

## 2. Mudanças no núcleo do maplib

1. **Rampa sem `WedgePart`.** A orientação da cunha não dá para conferir aqui. A rampa passa a ser
   uma `Part` inclinada: tamanho `(width, 1, sqrt(L² + rise²))`, `CFrame.new(x, T + rise/2 - 0.5·cos(a),
   z0 + L/2 + 0.5·sin(a)) * CFrame.Angles(-a, 0, 0)` com `a = atan2(rise, L)` (o centro desce meia
   espessura na perpendicular da face). Ganha o parâmetro `x`. As arestas de cima ficam exatamente em
   `(z0, T)` e `(z0+L, T+rise)`; só as arestas de baixo passam `sin(a)` das pontas, abaixo do topo, por
   dentro da laje vizinha. Por isso a rampa encosta num checkpoint sem invadir os 14 studs acima dele
   (sem degrauzinhos de folga). Testes: arestas exatas e nenhum canto acima do piso vizinho fora das
   pontas. O validador arredonda os cantos ao milésimo (o `Vector3` do Lune é float32).
2. **`Section:at(dz, dx)` em rampa** devolve a altura interpolada naquele `dz` (pêndulo sobre a rampa
   de gelo do mapa 4).
3. **Andares (mapa 6 e 10):** nada de novo além de `fanLift` + `floor{rise}` e `trampolines` +
   `gap` + `floor{rise}`. O validador já recusa piso inteiro embaixo do próximo.
4. **`sweeper{lift = 0}`**: sobe Hub e Arm `lift` studs (0,2 sobre disco: o Hub fica ancorado sem
   raspar no disco que gira). `at` de um varredor sobre disco = `disco:at()` no centro.
5. **Tema sem neblina quando há `Atmosphere`:** o Roblox ignora `FogStart/FogEnd/FogColor` com
   `Atmosphere`. Tirar esses três de todos os temas que têm `atmosphere` (hoje, os 10) e fazer
   `_buildTheme` recusar a combinação. A névoa passa a ser só `Atmosphere.Density/Haze`.
6. **Temas:** os 10 de `themes.luau` servem como estão (cores e luz conferidas). Ajustes: `Station`
   e `Carnival` precisam de `accent` bem saturado (lasers e discos à noite); `Glacier.accent` azul-gelo
   claro (é a cor do gelo). Kill: `Sky` e `Station` são `Void` (só KillY -40).
7. **`check.luau`**: imprime por mapa `comprimento, checkpoints, obstáculos, físicos, maior vão, maior
   subida, topo mais alto` numa linha, para conferir contra a tabela do §4.

Nada mais muda no núcleo: o cursor continua reto em +Z (os 10 mapas não precisam de curva).

---

## 3. Mapas 2 a 10

Todos: `posts = true` (exceto `Sky` e `Station`, que flutuam), primeiro piso com largura 48 (como o
Píer, para a largada não afunilar na água). Checkpoints de 12 × largura do mapa (≥ 40 via padrão do
`checkpoint`), chegada de 16. Espaçamento entre checkpoints de 80 a 120 e nenhum perigo a menos de
6 studs de um checkpoint — conferido na montagem destas tabelas. Os comprimentos ficaram maiores que
os da ficha do §5 da especificação (o espaçamento obrigatório pede); os tempos foram ajustados.

### Mapa 2 — Fábrica (`maps/02_factory.luau`, `name = "Factory"`)
Largura 36. Order 2, TimeLimit 210, Difficulty 2, KillY -40, tema `Factory` (óleo `Goo`). Marcante: linha de montagem — esteira a favor que leva para baixo das prensas, depois esteiras contra. Ritmo: aperta em T4 e T12 (prensas), descansa em T5 e nas esteiras de saída. **Totais:** 507 studs (z -14..493), 4 checkpoints, 20 obstáculos, 7 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Pátio de carga | 14..44 | `floor{30, width 48}` | |
| T2 | Varredor da doca | 44..92 | `floor{48}` + `sweeper{dz 24, radius 16, speed 60}` | ponta 16,8 studs/s |
| T3 | CP1 | 95..107 | `gap(3)`, `checkpoint{12}` | |
| T4 | Linha de montagem | 107..155 | `conveyor{48, speed 8, dir "forward"}` + 3 `press{dz 24, x -12/0/12, size 11×8×11, drop 8, period 3, phase 0/0.33/0.66}` sobre a esteira | a esteira leva para baixo das prensas; contra ela anda-se a 8 |
| T5 | Patamar | 155..167 | `floor{12}` | |
| T6 | Pistões | 167..211 | `floor{44}` + 3 `pushWall{dz 10/22/34, side -1/1/-1, reach 22, outSpeed 20, backSpeed 6, wait 2, holdOut 0.5, phase 0/0.33/0.66}` | empurram para o outro lado, não para fora |
| T7 | CP2 | 214..226 | `gap(3)`, `checkpoint{12}` | |
| T8 | Esteira contrária 1 | 226..252 | `conveyor{26, speed 6, dir "back"}` | anda-se a 10 |
| T9 | Esteira contrária 2 | 255..281 | `gap(3)`, `conveyor{26, speed 6, dir "back"}` | vão 3 ≤ 4,06 (decolagem a 10) |
| T10 | Varredores cruzados | 284..324 | `gap(3)`, `floor{40}` + `sweeper{dz 10, x -9, radius 8, speed 80}` + `sweeper{dz 28, x 9, radius 8, speed -80}` | ponta 11,2 |
| T11 | CP3 | 327..339 | `gap(3)`, `checkpoint{12}` | |
| T12 | Estampagem | 339..399 | `floor{60}` + 6 `press` (2 fileiras em dz 16 e 40, x -12/0/12, size 11×8×11, period 2.5, phases 0/0.5/0.25 e 0.5/0/0.75) | |
| T13 | Esteira de saída | 402..422 | `gap(3)`, `conveyor{20, speed 8, dir "forward"}` | |
| T14 | CP4 | 422..434 | `checkpoint{12}` | |
| T15 | Doca final | 434..474 | `floor{40}` + `sweeper{dz 22, radius 16, speed 60}` | |
| T16 | Chegada | 477..493 | `gap(3)`, `finish{16}` | |

### Mapa 3 — Vulcão (`maps/03_volcano.luau`, `"Volcano"`)
Largura 36. Order 3, TimeLimit 210, Difficulty 3, KillY -40, tema `Volcano` (`Lava`). Marcante: campos de rocha que desaba (51 obstáculos, 40 tábuas). Ritmo: desabamento → rio de lava (barcos, pausa) → caçambas; repetido mais rápido. **Totais:** 488 studs (z -14..474), 4 checkpoints, 51 obstáculos, 10 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Borda da cratera | 14..44 | `floor{30, width 48}` | |
| T2 | Rocha que desaba 1 | 44..74 | `fallingTiles{rows 3, cols 4, tile 8, gapZ 2, gapX 2, delay 0.8, respawn 5}` | |
| T3 | Rocha firme | 76..92 | `gap(2)`, `floor{16}` | |
| T4 | CP1 | 94..106 | `gap(2)`, `checkpoint{12}` | |
| T5 | Rio de lava 1 | 106..136 | `shuttles{length 30, size 12, xs -12/0/12, speed 6, wait 1.5, phases 0/0.33/0.66}` | |
| T6 | Margem | 136..148 | `floor{12}` | |
| T7 | Caçambas | 148..196 | `floor{48, width 28}` + 2 `pendulum{dz 14/30, width 28, length 14, angle 40, period 3.5, phase 0/0.5}` | ponte de 28: o Bob acerta até ~10,5 do eixo; sobra só a beirada |
| T8 | CP2 | 199..211 | `gap(3)`, `checkpoint{12}` | |
| T9 | Crosta | 211..251 | `vanishingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2, period 4, slots 2, onFraction 0.65}` | |
| T10 | Ilhota | 253..263 | `gap(2)`, `floor{10}` | |
| T11 | Rocha que desaba 2 | 263..303 | `fallingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2, delay 0.7, respawn 5}` | |
| T12 | CP3 | 305..317 | `gap(2)`, `checkpoint{12}` | |
| T13 | Rio de lava 2 | 317..351 | `shuttles{length 34, size 12, xs -12/0/12, speed 7, wait 1.5, phases 0/0.5/0.25}` | |
| T14 | Margem | 351..363 | `floor{12}` | |
| T15 | Ponte das caçambas | 363..411 | `floor{48, width 28}` + 2 `pendulum{dz 14/30, width 28, length 14, angle 45, period 3, phase 0/0.5}` | ponte de 28 |
| T16 | CP4 | 414..426 | `gap(3)`, `checkpoint{12}` | |
| T17 | Último desabamento | 426..456 | `fallingTiles{rows 3, cols 4, tile 8, gapZ 2, gapX 2, delay 0.6, respawn 5}` | |
| T18 | Chegada | 458..474 | `gap(2)`, `finish{16}` | |

### Mapa 4 — Geleira (`maps/04_glacier.luau`, `"Glacier"`)
Largura 36. Order 4, TimeLimit 240, Difficulty 3, KillY -40, tema `Glacier`. Marcante: gelo sem freio com pêndulos atravessando — escolhe-se a hora **antes** de entrar. Rampas de neve sobem, tobogãs de gelo descem. **Totais:** 518 studs (z -14..504), 4 checkpoints, 14 obstáculos, 6 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Acampamento | 14..34 | `floor{20, width 48}` | |
| T2 | Subida de neve | 34..50 | `ramp{16, rise 4}` | topo 4,5 |
| T3 | Tobogã | 50..80 | `ice{30, rise -4, accel 12, width 28}` | rampa de gelo; topo 0,5; já na largura do lago |
| T4 | Lago com pêndulos | 80..116 | `ice{36, accel 12, width 28}` + 2 `pendulum{dz 12/26, width 28, length 14, angle 40, period 3, phase 0/0.5}` | sem freio: escolha a hora antes de entrar |
| T5 | Parada | 116..128 | `floor{12}` | |
| T6 | CP1 | 128..140 | `checkpoint{12}` | |
| T7 | Gelo fino | 140..180 | `vanishingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2, period 5, slots 2, onFraction 0.65}` | |
| T8 | Margem | 182..194 | `gap(2)`, `floor{12}` | |
| T9 | Lago do varredor | 194..234 | `ice{40, accel 12}` + `sweeper{dz 20, radius 14, speed 50}` | ponta 12,2 |
| T10 | Margem | 234..244 | `floor{10}` | |
| T11 | CP2 | 244..256 | `checkpoint{12}` | |
| T12 | Subida | 256..276 | `ramp{20, rise 5}` | topo 5,5 |
| T13 | Descida vigiada | 276..312 | `ice{36, rise -5, width 28}` + `pendulum{dz 18, width 28, length 14, angle 45, period 3}` | |
| T14 | Planície | 312..332 | `ice{20}` | |
| T15 | Parada | 332..344 | `floor{12}` | |
| T16 | CP3 | 344..356 | `checkpoint{12}` | |
| T17 | Ponte de gelo | 359..383 | `gap(3)`, `beams{count 5, beamWidth 3, length 24, spacing 8}` | neve, não gelo |
| T18 | Patamar | 386..398 | `gap(3)`, `floor{12}` | |
| T19 | Corredor gelado | 398..428 | `ice{30, width 28}` + 2 `pendulum{dz 8/22, width 28, length 14, angle 45, period 3, phase 0/0.5}` | |
| T20 | Margem | 428..444 | `floor{16}` | |
| T21 | CP4 | 444..456 | `checkpoint{12}` | |
| T22 | Último gelo fino | 456..486 | `vanishingTiles{rows 3, cols 4, tile 8, gapZ 2, gapX 2, period 4, slots 3, onFraction 0.5}` | |
| T23 | Chegada | 488..504 | `gap(2)`, `finish{16}` | |

### Mapa 5 — Templo (`maps/05_temple.luau`, `"Temple"`)
Largura 32. Order 5, TimeLimit 240, Difficulty 3, KillY -40, tema `Temple` (`Goo` pântano). Marcante: escadas de troncos rolantes. Sobe ao terraço por trampolim e desce por rampa. **Totais:** 510.5 studs (z -14..496.5), 4 checkpoints, 22 obstáculos, 17 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Escadaria | 14..38 | `floor{24, width 48}` | |
| T2 | Pátio | 38..58 | `floor{20}` | |
| T3 | Troncos 1 | 58..93.5 | `logs{count 4, diameter 7, gap 1.5, speed 90, riseEach 1}` | superfície 5,5 contra; topo final 4,5 |
| T4 | Altar | 93.5..107.5 | `floor{14}` | |
| T5 | CP1 | 107.5..119.5 | `checkpoint{12}` | |
| T6 | Pedras que afundam | 119.5..163.5 | `vanishingTiles{rows 4, cols 3, tile 9, gapZ 2, gapX 2, period 4.5, slots 3, onFraction 0.5}` | |
| T7 | Patamar | 165.5..177.5 | `gap(2)`, `floor{12}` | |
| T8 | Blocos de pedra | 177.5..221.5 | `floor{44}` + 3 `pushWall{dz 10/22/34, side -1/1/-1, size 4×6×8, reach 18, outSpeed 18, backSpeed 6, wait 2, holdOut 0.5, phase 0/0.33/0.66}` | |
| T9 | CP2 | 224.5..236.5 | `gap(3)`, `checkpoint{12}` | |
| T10 | Troncos 2 | 236.5..280.5 | `logs{count 5, diameter 7, gap 1.5, speed 120}` | superfície 7,3 |
| T11 | Pátio dos trampolins | 280.5..294.5 | `floor{14}` + `trampolines{xs -10/0/10, size 8, power 90}` | |
| T12 | Terraço | 298.5..318.5 | `gap(4)`, `floor{20, rise 9}` | topo 13,5 |
| T13 | CP3 | 318.5..330.5 | `checkpoint{12}` | |
| T14 | Terraço dos blocos | 330.5..370.5 | `floor{40}` + 2 `pushWall{dz 10/24, side 1/-1, size 4×6×8, reach 18, ...}` | |
| T15 | Escada abaixo | 370.5..394.5 | `ramp{24, rise -9}` | topo 4,5 |
| T16 | Troncos 3 | 394.5..421.5 | `logs{count 3, diameter 7, gap 1.5, speed 120}` | |
| T17 | Patamar | 421.5..433.5 | `floor{12}` | |
| T18 | CP4 | 433.5..445.5 | `checkpoint{12}` | |
| T19 | Santuário | 445.5..478.5 | `vanishingTiles{rows 3, cols 3, tile 9, gapZ 2, gapX 2, period 4.5, slots 3, onFraction 0.5}` | |
| T20 | Chegada | 480.5..496.5 | `gap(2)`, `finish{16}` | |

### Mapa 6 — Nuvens (`maps/06_sky.luau`, `"Sky"`)
Largura 36. Order 6, TimeLimit 270, Difficulty 3, KillY -40, tema `Sky` (`Void`). Marcante: subida vertical de 0,5 a 52,5 por trampolins e correntes de ar; cada ilha é um andar. **Totais:** 556 studs (z -14..542), 5 checkpoints, 55 obstáculos, 6 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Nuvem de partida | 14..38 | `floor{24, width 48}` | |
| T2 | Pula-pula 1 | 38..54 | `floor{16}` + `trampolines{xs -12/0/12, size 8, power 90}` | |
| T3 | Ilha 1 | 58..78 | `gap(4)`, `floor{20, rise 9}` | topo 9,5 |
| T4 | Nuvens que somem | 78..108 | `fallingTiles{rows 3, cols 4, tile 8, gapZ 2, gapX 2, delay 0.8, respawn 4}` | |
| T5 | CP1 | 110..122 | `gap(2)`, `checkpoint{12}` | |
| T6 | Corrente de ar 1 | 122..138 | `floor{16}` + `fanLift{xs -12/0/12, width 10, depth 10, rise 12, strength 40, accel 120}` | zonas nos últimos 10 studs |
| T7 | Ilha 2 | 138..162 | `floor{24, rise 12}` | topo 21,5 |
| T8 | Balsas de nuvem | 162..192 | `shuttles{length 30, size 12, xs -12/0/12, speed 6, wait 1.5, phases 0/0.33/0.66}` | |
| T9 | Pula-pula 2 | 192..206 | `floor{14}` + `trampolines{xs -12/0/12, size 8, power 90}` | |
| T10 | Ilha 3 | 210..226 | `gap(4)`, `floor{16, rise 9}` | topo 30,5 |
| T11 | CP2 | 226..238 | `checkpoint{12}` | |
| T12 | Nuvens que somem 2 | 238..268 | `fallingTiles{rows 3, cols 4, ...}` | |
| T13 | Corrente de ar 2 | 270..286 | `gap(2)`, `floor{16}` + `fanLift{xs -12/0/12, rise 12}` | |
| T14 | Ilha 4 | 286..306 | `floor{20, rise 12}` | topo 42,5 |
| T15 | CP3 | 306..318 | `checkpoint{12}` | |
| T16 | Céu que pisca | 318..358 | `vanishingTiles{rows 4, cols 4, tile 8, gapZ 2, gapX 2, period 4, slots 2, onFraction 0.65}` | |
| T17 | Ilhota | 360..372 | `gap(2)`, `floor{12}` | |
| T18 | Balsas 2 | 372..402 | `shuttles{length 30, size 12, xs -12/0/12, speed 7, wait 1.5}` | |
| T19 | CP4 | 402..414 | `checkpoint{12}` | |
| T20 | Fios de nuvem | 414..438 | `beams{count 4, beamWidth 3, length 24, spacing 9}` | |
| T21 | Corrente de ar 3 | 438..450 | `floor{12}` + `fanLift{xs -10/0/10, rise 10}` | |
| T22 | Ilha do topo | 450..470 | `floor{20, rise 10}` | topo 52,5 |
| T23 | Nuvens finais | 470..490 | `fallingTiles{rows 2, cols 4, ...}` | |
| T24 | CP5 | 492..504 | `gap(2)`, `checkpoint{12}` | |
| T25 | Mirante | 504..524 | `vanishingTiles{rows 2, cols 4, tile 8, period 4, slots 2, onFraction 0.65}` | |
| T26 | Chegada | 526..542 | `gap(2)`, `finish{16}` | |

### Mapa 7 — Parque (`maps/07_carnival.luau`, `"Carnival"`)
Largura 36. Order 7, TimeLimit 240, Difficulty 4, KillY -40, tema `Carnival`. Marcante: carrosséis (discos que giram) com varredor em cima girando ao contrário; barco-pêndulo gigante. **Totais:** 514 studs (z -14..500), 4 checkpoints, 18 obstáculos, 15 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Bilheteria | 14..38 | `floor{24, width 48}` | |
| T2 | Xícaras | 38..94 | `floor{56}` + `sweeper{dz 18, x -9, radius 9, speed 80}` + `sweeper{dz 38, x 9, radius 9, speed -80}` | ponta 12,6 |
| T3 | CP1 | 97..109 | `gap(3)`, `checkpoint{12}` | |
| T4 | Carrosséis | 111..165 | `gap(2)`, `discs{count 2, diameter 24, gap 3, speeds 30/-30}` + em cada disco `sweeper{at = centro do disco, radius 10, speed -60/60, lift 0.2}` | borda 6,3; ponta 10,5 |
| T5 | Barco | 168..212 | `gap(3)`, `floor{44, width 32}` + `pendulum{dz 22, width 32, length 18, bob 6×6×6, angle 48, period 4}` | acerta até ~13,8 do eixo; sobra a beirada de 2,2 |
| T6 | CP2 | 215..227 | `gap(3)`, `checkpoint{12}` | |
| T7 | Rodas | 227..308 | `discs{count 3, diameter 24, gap 3, speeds 30/-40/30}` | |
| T8 | Plataforma | 311..323 | `gap(3)`, `floor{12}` | |
| T9 | CP3 | 323..335 | `checkpoint{12}` | |
| T10 | Pula-pula | 335..349 | `floor{14}` + `trampolines{xs -12/0/12, size 8, power 90}` | |
| T11 | Montanha | 353..393 | `gap(4)`, `floor{40, rise 9}` + `sweeper{dz 20, radius 16, speed 60}` | topo 9,5 |
| T12 | Descida | 393..413 | `ramp{20, rise -9}` | |
| T13 | CP4 | 413..425 | `checkpoint{12}` | |
| T14 | Carrosséis finais | 427..481 | `gap(2)`, `discs{count 2, diameter 24, gap 3, speeds -40/40}` + sweeper em cada (radius 10, speed 70/-70, lift 0.2) | ponta 12,2 |
| T15 | Chegada | 484..500 | `gap(3)`, `finish{16}` | |

### Mapa 8 — Estação (`maps/08_station.luau`, `"Station"`)
Largura 36. Order 8, TimeLimit 270, Difficulty 4, KillY -40, **Gravity 80**, tema `Station` (`Void`). Marcante: vãos longos de gravidade baixa (7–8; limite 10,2) e lasers que piscam ou varrem rente ao chão. Sem trampolim nem ventilador (a gravidade baixa já é a mecânica). **Totais:** 618 studs (z -14..604), 5 checkpoints, 16 obstáculos, 8 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Hangar | 14..38 | `floor{24, width 48}` | |
| T2 | Placas flutuantes | 38..89 | `stones{rows 3, cols 3, size 10, gapZ 7, gapX 3}` | vão 7 (máx 10,2 a g=80) |
| T3 | CP1 | 96..108 | `gap(7)`, `checkpoint{12}` | |
| T4 | Corredor de lasers | 108..156 | `floor{48}` + 3 `laser{dz 10/22/34, mode "Blink", height 2.5, period 3, onFraction 0.5, phase 0/0.33/0.66}` | |
| T5 | Varredura baixa | 163..203 | `gap(7)`, `floor{40}` + 2 `laser{dz 8/24, mode "Sweep", height 0.8, offset (0,0,12), period 4, phase 0/0.5}` | pula-se o feixe |
| T6 | CP2 | 210..222 | `gap(7)`, `checkpoint{12}` | |
| T7 | Eclusa | 222..256 | `shuttles{length 34, size 12, xs -12/0/12, speed 7, wait 1.5, phases 0/0.33/0.66}` | |
| T8 | Anéis | 256..318 | `discs{count 2, diameter 24, gap 7, speeds 30/-30}` | do barco em B ao 1º anel: 8 (máx 10,2) |
| T9 | CP3 | 325..337 | `gap(7)`, `checkpoint{12}` | |
| T10 | Painéis | 337..405 | `vanishingTiles{rows 4, cols 3, tile 10, gapZ 7, gapX 3, period 4, slots 2, onFraction 0.65}` | |
| T11 | Plataforma | 412..424 | `gap(7)`, `floor{12}` | |
| T12 | CP4 | 424..436 | `checkpoint{12}` | |
| T13 | Placas 2 | 436..487 | `stones{rows 3, cols 3, size 10, gapZ 7, gapX 3}` | |
| T14 | Última varredura | 495..535 | `gap(8)`, `floor{40}` + `laser{dz 8, Sweep, height 0.8, offset (0,0,14)}` + `laser{dz 32, Blink, height 2.5}` | |
| T15 | CP5 | 542..554 | `gap(7)`, `checkpoint{12}` | |
| T16 | Eclusa final | 554..588 | `shuttles{length 34, size 12, xs -12/0/12, speed 7}` | |
| T17 | Chegada | 588..604 | `finish{16}` | |

### Mapa 9 — Castelo (`maps/09_castle.luau`, `"Castle"`)
Largura 32. Order 9, TimeLimit 270, Difficulty 4, KillY -40, tema `Castle`. Marcante: corredor de 5 machados em onda (fases 0,2 de diferença) e salão de aríetes alternados. **Totais:** 582 studs (z -14..568), 5 checkpoints, 21 obstáculos, 12 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Ponte levadiça | 14..38 | `floor{24, width 48}` | |
| T2 | Grades | 38..82 | `floor{44}` + 3 `press{dz 14, x -11/0/11, size 10×8×10, drop 8, period 2.5, phase 0/0.33/0.66}` | |
| T3 | Alçapões | 82..104 | `vanishingTiles{rows 2, cols 3, tile 9, gapZ 2, gapX 2, period 4, slots 2, onFraction 0.65}` | |
| T4 | CP1 | 106..118 | `gap(2)`, `checkpoint{12}` | |
| T5 | Corredor dos machados | 118..206 | `floor{88, width 24}` + 5 `pendulum{dz 20/32/44/56/68, width 24, length 14, angle 50, period 2.5, phase 0/0.2/0.4/0.6/0.8}` | em sequência, fases em onda |
| T6 | CP2 | 209..221 | `gap(3)`, `checkpoint{12}` | |
| T7 | Salão dos aríetes | 221..273 | `floor{52}` + 4 `pushWall{dz 11/23/35/47, side -1/1/-1/1, size 4×6×8, reach 18, outSpeed 22, backSpeed 6, wait 1.5, holdOut 0.5, phase 0/0.25/0.5/0.75}` | |
| T8 | Alçapões 2 | 273..306 | `vanishingTiles{rows 3, cols 3, tile 9, gapZ 2, gapX 2, period 4.5, slots 3, onFraction 0.5}` | |
| T9 | CP3 | 308..320 | `gap(2)`, `checkpoint{12}` | |
| T10 | Escada da torre | 320..340 | `ramp{20, rise 5}` | topo 5,5 |
| T11 | Grades da torre | 340..384 | `floor{44}` + 3 `press{dz 22, x -11/0/11, size 10×8×10, period 2.5}` | |
| T12 | Descida | 384..404 | `ramp{20, rise -5}` | |
| T13 | CP4 | 404..416 | `checkpoint{12}` | |
| T14 | Ameias | 419..443 | `gap(3)`, `beams{count 4, beamWidth 3, length 24, spacing 8}` | |
| T15 | Ponte dos machados | 446..502 | `gap(3)`, `floor{56, width 26}` + 3 `pendulum{dz 14/26/38, width 26, length 14, angle 55, period 2.5, phase 0/0.33/0.66}` | |
| T16 | CP5 | 505..517 | `gap(3)`, `checkpoint{12}` | |
| T17 | Sala do trono | 517..550 | `vanishingTiles{rows 3, cols 3, tile 9, period 4, slots 3, onFraction 0.5}` | |
| T18 | Chegada | 552..568 | `gap(2)`, `finish{16}` | |

### Mapa 10 — Final (`maps/10_finale.luau`, `"Finale"`)
Largura 40. Order 10, TimeLimit 360, Difficulty 5, KillY -40, tema `Finale`. Marcante: os 14 tipos em sequência, um trecho de cada mapa, e subida final de dois andares por correntes de ar até a chegada no alto (33,5). **Totais:** 793 studs (z -14..779), 7 checkpoints, 55 obstáculos, 15 com física.

| # | Trecho | z | Construção | Notas |
|---|---|---|---|---|
| T0 | Largada | -14..14 | `startPad{48, 28}` | gate em z=14,5 |
| T1 | Arena | 14..38 | `floor{24, width 48}` | |
| T2 | Esteira de entrada | 38..68 | `conveyor{30, speed 8, dir "forward"}` | |
| T3 | Varredor | 68..104 | `floor{36}` + `sweeper{dz 16, radius 16, speed 60}` | |
| T4 | CP1 | 107..119 | `gap(3)`, `checkpoint{12}` | |
| T5 | Barcos | 119..149 | `shuttles{length 30, size 12, xs -14/0/14, speed 6, wait 1.5}` | |
| T6 | Patamar | 149..161 | `floor{12}` | |
| T7 | Tábuas | 161..191 | `fallingTiles{rows 3, cols 4, tile 8}` | |
| T8 | Patamar | 193..205 | `gap(2)`, `floor{12}` | |
| T9 | CP2 | 207..219 | `gap(2)`, `checkpoint{12}` | |
| T10 | Prensas | 219..259 | `floor{40}` + 6 `press` (fileiras em dz 14 e 30, x -13/0/13, size 12×8×12, period 3) | |
| T11 | Troncos | 259..286 | `logs{count 3, diameter 7, gap 1.5, speed 120}` | |
| T12 | Patamar | 286..298 | `floor{12}` | |
| T13 | CP3 | 298..310 | `checkpoint{12}` | |
| T14 | Gelo e pêndulos | 310..358 | `ice{48, width 24}` + 2 `pendulum{dz 20/34, width 24, length 14, angle 45, period 3, phase 0/0.5}` | |
| T15 | Margem | 358..370 | `floor{12}` | |
| T16 | Piso que some | 370..400 | `vanishingTiles{rows 3, cols 4, tile 8, period 4, slots 2, onFraction 0.65}` | |
| T17 | CP4 | 402..414 | `gap(2)`, `checkpoint{12}` | |
| T18 | Aríetes | 414..454 | `floor{40}` + 3 `pushWall{dz 12/23/34, side -1/1/-1, reach 22, ...}` | |
| T19 | Carrosséis | 454..510 | `discs{count 2, diameter 24, gap 4, speeds 30/-30}` | sem varredor; vãos de 4 (antes, 6 até o 1º disco) |
| T20 | CP5 | 514..526 | `gap(4)`, `checkpoint{12}` | |
| T21 | Lasers | 526..566 | `floor{40}` + 2 `laser{dz 10/28, Blink, height 2.5, period 3, phase 0/0.5}` | |
| T22 | Pula-pula | 566..580 | `floor{14}` + `trampolines{xs -14/0/14, size 8, power 90}` | |
| T23 | Plataforma alta | 584..604 | `gap(4)`, `floor{20, rise 9}` | topo 9,5 |
| T24 | CP6 | 604..616 | `checkpoint{12}` | |
| T25 | Corrente 1 | 616..632 | `floor{16}` + `fanLift{xs -14/0/14, rise 12}` | |
| T26 | Andar 2 | 632..652 | `floor{20, rise 12}` | topo 21,5 |
| T27 | Tábuas altas | 652..672 | `fallingTiles{rows 2, cols 4, tile 8}` | |
| T28 | Corrente 2 | 674..688 | `gap(2)`, `floor{14}` + `fanLift{xs -14/0/14, rise 12}` | |
| T29 | Andar 3 | 688..708 | `floor{20, rise 12}` | topo 33,5 |
| T30 | CP7 | 708..720 | `checkpoint{12}` | |
| T31 | Varredor final | 720..760 | `floor{40}` + `sweeper{dz 22, radius 16, speed 70}` | ponta 19,5 |
| T32 | Chegada | 763..779 | `gap(3)`, `finish{16}` | |


---

## 4. Divisão do trabalho e aceite

### Rodada A — um Sonnet (núcleo, construtores, validador, mapas 2 e 3)

Arquivos: `tools/maplib/{init,obstacles,themes,route-check,jump,check}.luau`,
`tests/{maplib,route-check,jump}.spec.luau` (acrescentar casos), `maps/02_factory.luau`,
`maps/03_volcano.luau`, `tests/factory.spec.luau`, `tests/volcano.spec.luau`.
Ordem: (1) núcleo do §2 (rampa inclinada + teste das alturas; `Section:at` em rampa; `sweeper.lift`;
temas sem neblina) — o Píer continua passando sem mudar nenhum número; (2) os 8 construtores do §1
com testes de "o que grava" (uma asserção por linha da tabela 1.2: nomes, classe, forma, tamanho,
posição, atributos, `Route*`) e `Schema.validate` vazio para cada um; (3) as regras do §1.3 com seus
testes; (4) mapas 2 e 3 com specs. Os construtores de **todos** os 8 tipos ficam prontos nesta
rodada: a rodada B não toca em arquivo comum.

### Rodada B — dois Sonnets em paralelo, só arquivos de mapa

- Sonnet X: `maps/04_glacier.luau`, `05_temple.luau`, `06_sky.luau`, `07_carnival.luau` e
  `tests/{glacier,temple,sky,carnival}.spec.luau`.
- Sonnet Y: `maps/08_station.luau`, `09_castle.luau`, `10_finale.luau` e
  `tests/{station,castle,finale}.spec.luau`.
- Se faltar algo no maplib, **não** editar: anotar e me avisar; a construção usa só a API do §1 e
  `m:part` para decoração. Decoração com colisão só fora da pista.

### Spec por mapa (molde `tests/pier.spec.luau`)

Cada `tests/<nome>.spec.luau` confere: atributos do contrato (Order, TimeLimit, Difficulty, KillY,
Gravity); `contract-check` vazio; `route-check` vazio; `Schema.validate` vazio em todo obstáculo;
números da tabela abaixo; z de início/fim de cada checkpoint e da chegada iguais aos do §3; ≤ 1500
peças; e uma asserção da mecânica marcante (ex.: Factory tem 4 `Conveyor`, 2 contra e 2 a favor;
Sky só alcança `topo 52,5` passando pelas zonas — retirar `RouteVolume` faz a rota falhar; Station
falha a rota se `Gravity` for removido).

| Mapa | Comprimento (z) | CPs | Obstáculos | Físicos | Maior vão (validador) | Topo mais alto | TimeLimit / Dif. |
|---|---|---|---|---|---|---|---|
| Factory | -14..493 | 4 | 20 | 7 | 3 | 0,5 | 210 / 2 |
| Volcano | -14..474 | 4 | 51 | 10 | 3 (barcos: 1) | 0,5 | 210 / 3 |
| Glacier | -14..504 | 4 | 14 | 6 | 3 | 5,5 | 240 / 3 |
| Temple | -14..496,5 | 4 | 22 | 17 | 5 (saída do trampolim) | 13,5 | 240 / 3 |
| Sky | -14..542 | 5 | 55 | 6 | 5 (saída do trampolim) | 52,5 | 270 / 3 |
| Carnival | -14..500 | 4 | 18 | 15 | 5 (para o 1º carrossel) | 9,5 | 240 / 4 |
| Station | -14..604 | 5 | 16 | 8 | 8 | 0,5 | 270 / 4 |
| Castle | -14..568 | 5 | 21 | 12 | 3 | 5,5 | 270 / 4 |
| Finale | -14..779 | 7 | 55 | 15 | 5 (saída do trampolim) | 33,5 | 360 / 5 |

Depois de trampolim o maior vão é `gap + 1`: o pad fica 1 stud antes do fim do piso (como no Píer); é
um pulo lançado, folgado. O Factory tem 4 esteiras (T4 e T13 a favor, T8 e T9 contra).

O "maior vão" é o que `largestGap` deve mostrar; se o número sair diferente, a construção está fora da
tabela do §3 — corrigir o mapa, não o teste.

### Critério de aceite (cada rodada)

```sh
./tools/check.sh          # inteiro: build, contrato, rota+Schema de todos os mapas, vistas, testes, sintaxe
```
Saída esperada ao fim da rodada B: `11 de 11 mapa(s) passaram` no contrato; `10 de 10 mapa(s)
conferidos (1 pulado)` na rota; uma vista `build/views/<Nome>.svg` por mapa; todos os testes
passando. Revisão minha antes do teste do dono.

---

## 5. Riscos novos que só o Studio revela (um por linha)

- **Factory:** esteira com `AssemblyLinearVelocity` pode não carregar quem pula nela parado → reduzir para 6, ou trocar por esteira física.
- **Volcano:** 40 `Touched` de tábuas com 50 jogadores podem pesar no servidor → disparo por consulta de região a cada 0,1 s.
- **Glacier:** o `LinearVelocity` do gelo pode travar o pulo ou "grudar" na rampa → plano B: sobrescrever só a velocidade horizontal a cada quadro.
- **Temple:** tronco girando pode lançar para cima ou fazer o personagem tropeçar no cilindro → `speed` 60 ou trocar o cilindro por bloco largo com `AssemblyLinearVelocity` (esteira).
- **Sky:** o personagem pode oscilar sem conseguir sair da corrente de ar no topo → `Strength` 30, ou zona 2 studs mais alta. (`Accel` é aceleração líquida: o cliente devolve a gravidade a cada passo, `Motion.fanVelocity`; sem isso, com 120 < 196, ninguém subia.)
- **Carnival:** varredor ancorado sobre disco que gira pode arremessar quem fica preso entre o Hub e a borda → `lift` maior e Hub mais fino.
- **Station:** gravidade 80 muda o pulo de todo mundo no lobby também (contrato §4); lasers que piscam a 3 s podem parecer injustos com latência → `OnFraction` 0,4.
- **Castle:** cinco pêndulos com servo em sequência podem perder o sincronismo da onda → aceitável (o validador não depende da fase).
- **Finale:** 15 físicos + 55 obstáculos no cliente num mapa de 800 studs: medir quadros por segundo no cliente.
- **Todos:** com colisão entre jogadores, filas nos carrosséis, nas zonas de vento e nos trampolins — observar no teste com amigos.
