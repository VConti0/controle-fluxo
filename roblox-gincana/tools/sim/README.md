# Simulador da gincana

`lune run tools/sim/run.luau` (na pasta `roblox-gincana`, depois de `./tools/build.sh`) roda o código
**real** do jogo numa partida roteirizada, sem o Roblox Studio. Uns 2 min e meio para todos os cenários;
`lune run tools/sim/run.luau solo quedas` roda só os cenários cujo nome contém esses trechos. Sai
com código 1 se alguma verificação falhar.

## O que ele executa de verdade

- Carrega `build/gincana.rbxlx` com `roblox.deserializePlace` (a árvore inteira, mapas de
  `ServerStorage.Maps` incluídos) e compila o `Source` de cada script com `luau.load`.
- Roda o `Script` de `ServerScriptService` no lado do servidor e, para cada jogador falso, copia
  `StarterPlayerScripts` para `Player.PlayerScripts` e roda o `LocalScript` no lado daquele cliente.
  Cada lado tem ambiente próprio (`game`, `workspace`, `script`, `require`, `task`, `print`, `warn`,
  `typeof`, `Instance`, `Vector3`, `CFrame`, `Enum`, `os.clock` virtual…) e cache de `require`
  próprio: o `ReplicatedStorage.Shared.Respawn` do servidor e o de cada cliente são instâncias
  diferentes do módulo, como no Roblox.
- Relógio virtual em quadros de 1/60 s. Ordem do quadro: acorda `task.wait`/`task.delay`, entrega
  remotes do quadro anterior, `RenderStepped` (só clientes), `Stepped`/`PreSimulation`, caminhada do
  roteiro, toques (`Touched`), `PostSimulation`/`Heartbeat`. Sinais rodam adiados (como
  `SignalBehavior = Deferred`), cada conexão no lado de quem conectou.
- Remotes: `FireServer` só no cliente, chega como `OnServerEvent(player, …)`; `FireClient`/
  `FireAllClients` só no servidor, chegam só no cliente certo; argumentos copiados; evento sem
  ninguém ouvindo fica guardado até a primeira conexão.
- `RunService:IsServer/IsClient`, `Players.LocalPlayer`, `StarterGui:SetCore`, `RenderStepped`,
  `SetNetworkOwner`, `PhysicsService` respeitam o lado e dão erro no lado errado.
- Personagens: modelo R6 simples (HumanoidRootPart 2×2×1, raiz 3 studs acima do piso), `Humanoid`
  com `Health`/`Died`, renascer depois de `Players.RespawnTime`, botão Redefinir (`pressReset`) que
  usa o que o jogo passou a `SetCore("ResetButtonCallback")`.
- Câmera: `workspace.CurrentCamera` (uma por cliente; no servidor é nil) com `CameraSubject` (padrão: o
  próprio Humanoid, reatado a cada renascimento) e `CameraType` (padrão Custom). Só o que o jogo
  escolhe é registrado (`w:cameraOf(jogador)`); não há movimento nem visão de câmera.
- Tela: `AbsoluteSize`/`AbsolutePosition` calculados de `Size`/`Position`/`AnchorPoint` e
  `UISizeConstraint` (tela 1280×720 ou a do jogador, ex.: celular 667×375); `AbsoluteCanvasSize`
  de `ScrollingFrame` com `AutomaticCanvasSize`. O roteiro toca em botões (`Activated`) só se eles
  estão desenhados (Visible em toda a cadeia, ScreenGui ligada).

## Fidelidade

- Propriedade, classe ou enum que não existe no Roblox dá erro (banco de reflexão do Lune).
  Atribuir propriedade somente leitura dá erro.
- Métodos, eventos e propriedades calculadas que o simulador implementa estão **todos** em
  `lib/Members.luau`, por classe. Qualquer outro membro dá
  `não implementado no simulador: Classe.Membro`. O motor confere na partida que a lista e as
  implementações batem.
- Propriedades que o banco do Lune conhece mas sem valor padrão recebem o padrão do Roblox
  (`NATIVE_DEFAULTS` em `lib/World.luau`); as que não estão lá dão
  `propriedade sem valor no simulador: Classe.Membro`.
- O cenário 0 (`fidelidade`) confere essas regras.
- Contorno de defeito de outra equipe aparece como `CONTORNO NO SIMULADOR:` na saída. Hoje: nenhum.

## O que ele NÃO cobre

- **Física**: nada cai, nada empurra. Gravidade, constraints (dobradiças, prismáticos,
  `LinearVelocity`), esteiras, varredor e pêndulos são criados e desfeitos, mas não se mexem. A
  velocidade que o jogo grava (trampolim, ventilador) é só registrada. Quedas são provocadas pelo
  roteiro (teleporte abaixo do KillY, para dentro da água, Redefinir).
- **Colisão**: grupos de colisão são registrados e conferidos, mas ninguém colide com nada; o
  personagem anda no ar pela rota do roteiro. `Touched` é sobreposição de caixas alinhadas aos
  eixos (peças giradas viram a caixa que as contém), só entre peças do personagem e peças com
  `Touched` conectado.
- **Renderização**: não há imagem. Texto que não cabe, `TextScaled`, `UIListLayout` (posição das
  linhas), `UIPadding`, `ZIndex`, sobreposição e cores não são verificados; só tamanhos e posições
  absolutos de cada caixa.
- **Replicação de verdade**: servidor e clientes enxergam a mesma árvore, na hora. O que um cliente
  muda (cabeça da prensa, piso que some) o servidor também "vê". Não há filtragem do que o cliente
  pode mudar, nem `ServerStorage` escondido (só `CollectionService` esconde o servidor do cliente).
  Atributos chegam antes dos remotes enviados no mesmo quadro.
- **Latência**: remotes levam exatamente um quadro; não há perda, atraso variável nem ordem trocada.
- `DataStoreService` é um armazenamento em memória (`world.dataStores`, `world.dataStoreFailures` para
  provocar falhas); fora: `TeleportService`, `MarketplaceService`, entrada
  (teclado/toque), som, `StreamingEnabled`, CoreGui (lista de jogadores, menu), carregamento de
  aparência, `RemoteFunction`, Parallel Luau.

## Arquivos

- `run.luau` — lista de cenários e resumo.
- `scenarios/` — um arquivo por cenário (0 fidelidade, 1 solo, 2 quedas, 3 ninguém chega,
  4 dois jogadores, 5 interface, 6 obstáculos, 7 multidão, 8 bordas, 9 votação, 10 duplas, 11 Empurra,
  12 dados salvos, 13 mapas em sequência, 14 telas das etapas 2 e 3, 15 percurso de cada mapa,
  16 regra de ouro, 17 doze corredores com duas duplas e Empurra pelo voto).
- `lib/World.luau` — o motor (proxies, lados, sinais, remotes, personagens, tela, raycast, DataStore).
- `lib/Members.luau` — lista explícita do que o motor implementa.
- `lib/Scheduler.luau`, `lib/Signal.luau` — relógio virtual, linhas por lado e sinais.
- `lib/Harness.luau` — linha do tempo, verificações e relatório de cada cenário; `config` troca valores
  de `Config.luau` antes de o jogo subir (ex.: `Harness.PIER` = mapa fixo, sem votação).
- `lib/Pier.luau` — rota do mapa Píer (coordenadas do arquivo do mapa).
- `lib/Route.luau` — percurso de qualquer mapa: linha reta pelos checkpoints, vários jogadores ao mesmo
  tempo, nova tentativa (e "pulo") depois de queda.

Apoios de roteiro: `w:clientRequests(remote)` (o que os clientes mandaram), `w:clickGui(jogador,
instância)` para tocar em botão sem nome único, `w:cameraOf(jogador)`, `h:fire(jogador, remote, ...)`
(o cliente dispara o remote) e `h:duoUpdates(jogador)`. `w:serverRemote`, `w:setRoundAttr`,
`w:setPlayerAttr` e `w:fireClient` fingem o servidor; nenhum cenário os usa hoje (o 14 passou a usar o
servidor de verdade) e ficam para estados que o jogo não consegue provocar.

Para um cenário novo: copie um de `scenarios/`, use `Harness.new`, `h:joinQueue`, `h:waitPhase`,
`h:walkMap`, `w:teleport`, `w:click`, `w:pressReset`, `h:check`, e registre em `run.luau`. Aviso do
jogo que o cenário provoca de propósito vai em `h:expectWarn(padrão, motivo)`; qualquer outro aviso
ou erro de script reprova o cenário.
