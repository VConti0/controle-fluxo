# Modos de jogo

O jogo é um lugar só com vários modos. Um modo é um jogo completo com regras
próprias; o jogador escolhe o que quer jogar a partir do lobby. Por enquanto são
dois, definidos por você. O que está marcado como "decisão minha" ainda não foi
confirmado.

| # | Modo | Tipo | Jogadores | Situação |
|---|---|---|---|---|
| 1 | Gincana | Corrida de obstáculos | 1 a 50 na mesma pista | 10 mapas e sistemas prontos; aguarda teste no Studio |
| 2 | Reinado (nome provisório) | Decisões por cartas | Cada jogador governa o seu reino | Só descrito, ainda não planejado |

## 1. Gincana

Travessia de pistas com obstáculos, todos contra todos, com dupla opcional e 10
mapas. O detalhe está em [PLANO.md](PLANO.md).

A gincana tem **variações** de regra, que não são modos novos. Hoje são duas: **Clássica** (os
jogadores se atravessam) e **Empurra** (os jogadores colidem). A dupla é opcional nas duas. A
variação de cada rodada vem junto com o mapa no cartão da votação; a Clássica sai com o dobro da
frequência da Empurra.

## 2. Reinado

Definido por você: uma simulação de escolha de cartas em que o jogador é o rei de
um governo e precisa equilibrar quatro medidores: **dinheiro**, **popularidade**,
**violência** e **amizades com políticos**.

Decisões minhas sobre como isso funciona:

- **Uma carta por vez.** Cada carta traz um personagem (um ministro, uma general,
  um comerciante, alguém do povo) com um pedido ou um problema, e o rei escolhe
  entre duas respostas.
- **Cada resposta mexe nos medidores.** Quase toda escolha ajuda um e prejudica
  outro, e o efeito exato não é mostrado antes, só quais medidores serão afetados.
- **Os dois extremos acabam o reinado.** "Equilibrar" quer dizer que zerar ou
  estourar qualquer medidor encerra o jogo, cada um com seu final:

  | Medidor | Zerou | Estourou |
  |---|---|---|
  | Dinheiro | O reino quebra | A corte rica e corrupta derruba o rei |
  | Popularidade | Revolta popular | O povo exige o impossível e o rei não governa mais |
  | Violência | Reino indefeso é invadido | Guerra civil |
  | Amizades com políticos | Conspiração derruba o rei | O rei vira fantoche dos políticos |

- **Pontuação é o tempo de reinado.** Cada carta vale um período; o objetivo é
  durar o máximo de anos.
- **Cartas encadeadas.** Algumas escolhas abrem histórias que voltam depois
  (uma dívida cobrada, um aliado traído), para cada reinado ser diferente.
- **Cada jogador joga o seu.** É um modo individual, jogado numa tela própria a
  partir do lobby, inclusive enquanto se espera a próxima corrida.
- **Conteúdo original.** Personagens, cartas e finais são escritos para este
  jogo; não é a recriação de nenhum jogo existente.

Minha leitura de "violência", para você corrigir: é o quanto o reino usa a força
(exército, repressão, guerras). Pouca demais deixa o reino indefeso; demais leva
à guerra civil.

Este modo não tem física nem pista, então quase toda a regra pode ser testada
aqui, sem o Studio. O que só o seu teste mostra é a tela e o ritmo.

## 3. O que os modos compartilham

- **Lobby**: onde o jogador escolhe o modo. Decisão minha: um lugar só, sem
  troca de servidor; quem não entrou na gincana não é levado para a pista.
- **Ranking por modo** (em avaliação, ainda não está no plano): na gincana, pela
  colocação nas corridas; no Reinado, pelo reinado mais longo.

## 4. Em aberto

1. O prazo de 21/12 vale para os dois modos ou só para a gincana?
2. O ranking por modo entra no plano?
3. A proporção entre Clássica e Empurra (hoje 2 para 1) e a regra da dupla (vale o tempo do
   segundo a chegar) estão boas?
