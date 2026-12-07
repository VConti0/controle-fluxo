# Teste do jogo completo no Studio — 10 mapas, votação, duplas

Este roteiro continua o [TESTE-ETAPA1.md](TESTE-ETAPA1.md) (a primeira partida, no Píer). Faça
aquele antes: se a partida básica falhar, o resto não adianta.

O que já foi conferido aqui, sem o Studio, está em [TESTES.md](TESTES.md). O que só o motor do
Roblox mostra é física, aparência e comportamento com jogadores de verdade; é isso que este roteiro
cobre.

## Como testar um mapa específico

Com a votação ligada, o mapa de cada rodada sai dos cartões do intervalo. Para forçar um mapa:

1. No Explorer do Studio, abra `ReplicatedStorage > Shared > Config`.
2. Troque `FIXED_MAP = ""` pelo nome do mapa entre aspas e aperte Play.

| Ordem | Nome para o `FIXED_MAP` | Mapa | O que observar primeiro |
|---|---|---|---|
| 1 | `Pier` | Píer | Varredor, barcos, trampolins (roteiro da Etapa 1) |
| 2 | `Factory` | Fábrica | Se a esteira leva quem está parado; prensas sobre a esteira a favor |
| 3 | `Volcano` | Vulcão | Se o pêndulo derruba para a lava com força demais; peso das 40 tábuas que caem |
| 4 | `Glacier` | Geleira | Se o gelo trava o pulo ou "gruda" na rampa; se o gelo estreito com pêndulos ficou difícil demais |
| 5 | `Temple` | Templo | Se o tronco rolante faz tropeçar ou lança para cima |
| 6 | `Sky` | Nuvens | Se a corrente de ar sobe o personagem e solta bem no andar de cima |
| 7 | `Carnival` | Parque | Varredor em cima de disco girando; o barco-pêndulo |
| 8 | `Station` | Estação | Pulos longos com gravidade baixa; pular o laser que varre rente ao chão |
| 9 | `Castle` | Castelo | A onda de 5 machados no corredor estreito |
| 10 | `Finale` | Final | Quadros por segundo; a subida final pelas correntes de ar |

Volte o `FIXED_MAP` para `""` antes de testar a votação.

Em todos os mapas com pêndulo, veja se o peso treme ao trocar de lado. Em todos com parede que
empurra, o bloco recolhido fica flutuando fora da pista: diga se incomoda.

## Votação, duplas, variação e recorde

Vários passos precisam de 2 jogadores. No Studio: aba **Test** → em "Clients and Servers" escolha
**2 Players** → **Start**. Abrem 3 janelas (servidor e dois clientes); cada cliente é um jogador.

| # | O que fazer | O que deve acontecer |
|---|---|---|
| 1 | Entrar na gincana e esperar o intervalo (1 jogador) | Até 3 cartões "mapa · variação" com contagem; a barra do topo diz "Vote no próximo mapa" |
| 2 | Tocar num cartão, depois em outro | Borda dourada e "1 voto"; ao trocar, o voto muda de cartão |
| 3 | Esperar a largada | O mapa e a variação são os do cartão votado. Sem votar, sai um cartão sorteado. A rodada seguinte não repete o mapa |
| 4 | Com 2 jogadores, cada um vota num cartão | Empate: um dos dois vence. Quem está fora da fila vê os cartões e não consegue votar |
| 5 | A abre "Dupla" e convida B; B recusa; A convida de novo; B aceita | B vê "A quer fazer dupla com você" com relógio de 30 s; A vê "B recusou"; depois os dois veem "Dupla com … formada" |
| 6 | Os dois entram e correm | Aparece "Parceiro: B · CP k/N". Quando A chega primeiro: "Esperando B…". Quando B chega: uma linha "1º A & B" com os dois tempos embaixo |
| 7 | Na corrida em dupla, B cai depois de A passar um checkpoint à frente | B volta no checkpoint de A |
| 8 | Desfazer a dupla; depois fechar a janela de B com dupla formada | Os dois veem o aviso; A vê "B saiu do jogo" |
| 9 | Jogar até sair uma rodada "· Empurra" | Os dois se empurram na pista e não se atravessam; no lobby voltam a se atravessar |
| 10 | A chega antes de B e toca em "Assistir" | A câmera vai para B, "Assistindo: B"; quando B chega, a câmera volta para A sozinha |
| 11 | Deixar 3 rodadas seguidas rodarem sozinhas | Nenhuma linha vermelha na Output |

Para forçar a variação com colisão no passo 9, troque na Config `DEFAULT_VARIANT = "Classica"` por
`"Empurra"` junto com um `FIXED_MAP`.

### Recorde salvo

Só funciona com o jogo publicado: **File → Publish to Roblox**, depois **Game Settings → Security →
Enable Studio Access to API Services**. Sem isso o jogo roda normalmente e não salva.

| # | O que fazer | O que deve acontecer |
|---|---|---|
| 12 | Correr duas vezes o mesmo mapa e variação | Na segunda contagem aparece "Seu recorde: …"; se melhorar, o resultado diz "novo recorde! (antes …)" |
| 13 | Sair e entrar de novo | O recorde continua aparecendo na contagem |

## O que os revisores acham mais provável de dar errado

1. Na variação Empurra, personagens se arremessarem na largada.
2. A câmera do espectador não voltar para o próprio personagem.
3. Painéis de votação e de dupla cobrirem o direcional no celular (emulador de dispositivo, celular
   deitado).
4. A corrente de ar deixar o personagem oscilando no topo em vez de soltá-lo no andar de cima.
5. Gelo e tronco rolante se comportarem de forma estranha com o personagem.

## O que me mandar se algo falhar

- O mapa, o número do passo ou o nome do obstáculo, e o que apareceu no lugar do esperado.
- As linhas da Output que começam com `[Gincana]` ou `[Obstacles]` e todas as vermelhas, da janela
  do **servidor** e da do jogador envolvido.
- Se for física ou posição, um print ou um vídeo curto.
