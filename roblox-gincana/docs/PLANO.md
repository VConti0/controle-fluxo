# Gincana de Travessia (Roblox) — plano em etapas

Este plano cobre o modo Gincana. A lista de todos os modos do jogo está em
[MODOS.md](MODOS.md).

Início: seg 07/12/2026. Prazo: seg 21/12/2026, com 10 mapas diferentes jogáveis.
A meta interna é ter os 10 mapas jogáveis em qua 16/12 e usar os últimos dias para ajuste.

## 1. O jogo

Uma gincana de travessia: os jogadores largam juntos e cruzam uma pista cheia de
obstáculos até a chegada. A cada rodada o servidor troca de mapa.

### Regras

Definido por você: de 1 a 50 jogadores por partida, todos contra todos, com dupla
opcional, e variações de regra. As demais linhas são decisões minhas, ainda
não confirmadas.

| Tema | Decisão | Por quê |
|---|---|---|
| Formato | Corrida todos contra todos, de 1 a 50 jogadores por partida (definido por você) | — |
| Duplas | Opcionais: no lobby, um jogador convida outro e ele aceita; a dupla vale até um dos dois sair ou desfazer (definido por você que é opcional; o convite é decisão minha) | Quem quer correr sozinho não é obrigado a nada |
| Variações | A gincana tem variações; uma variação é um conjunto de regras da rodada. Quais existem e como são escolhidas está em aberto, ver seção 6 | As regras abaixo marcadas "por variação" valem de um jeito em uma e de outro em outra |
| Como a dupla pontua | Por variação. Regra inicial: a dupla é classificada pela chegada do segundo integrante, e quem cai volta no checkpoint mais avançado dos dois | Um jogador melhor puxa um amigo, mas os dois precisam chegar |
| Jogar sozinho | Funciona: vira corrida contra o relógio, com melhor tempo pessoal | Você precisa conseguir testar sozinho no Studio |
| Jogadores se atravessam ou colidem | Por variação (você pediu para manter as duas opções): em uma se atravessam, em outra colidem. A inicial é a que se atravessam | Com 50 na pista, colisão muda muito a corrida; as pistas são dimensionadas para os dois casos |
| Cair | Volta ao último checkpoint, sem eliminação | Ninguém fica parado assistindo; mantém todo mundo jogando |
| Vitória | Ganha a rodada quem cruza a chegada primeiro; a colocação dá pontos que somam no placar do servidor | Dá motivo para jogar várias rodadas seguidas |
| Fim da rodada | Limite de tempo por mapa; quando o primeiro chega, os demais têm 40 s | Evita rodada travada esperando o último |
| Troca de mapa | Votação entre 3 mapas sorteados no intervalo | Mostra a variedade dos 10 mapas |

### Fora do escopo destas 2 semanas

- Loja, Robux, passes, skins, pets.
- Times maiores que dupla.
- Mapas modelados à mão ou com modelos 3D importados.
- Recriar qualquer jogo existente: os mapas e obstáculos são originais, só o gênero é o mesmo.

### O que faria isto falhar mesmo "funcionando"

- Dez mapas que são o mesmo mapa com outra cor. Cada mapa precisa de uma mistura
  própria de obstáculos, uma mecânica marcante só dele e um tema visual próprio.
- Um mapa impossível ou trivial de atravessar. Dificuldade só se acerta jogando.

## 2. Como será construído

### Caminhos considerados

- **A. Você monta os mapas à mão no Studio e eu só escrevo os scripts.** Fica mais
  bonito, mas montar 10 mapas em 2 semanas ficaria todo com você.
- **B. Mapas gerados só enquanto o jogo roda.** Mais simples para mim, mas você
  não vê nem ajusta os mapas ao abrir o arquivo no Studio.
- **C. Mapas descritos em código, gerados aqui e gravados dentro do arquivo do
  jogo; o comportamento dos obstáculos é ligado por etiquetas (tags).** Escolhido.
  Os 10 mapas saem daqui prontos, aparecem no Studio como modelos normais, e
  qualquer peça que você mover ou criar à mão com a mesma etiqueta funciona com
  os mesmos scripts.

### Peças

- **Biblioteca de obstáculos** (cerca de 15 tipos): varredor giratório, plataforma
  móvel, plataforma que cai, piso que some, pêndulo, esteira, trampolim, parede
  que empurra, tronco rolante, ventilador, gelo, laser, prensa, disco giratório,
  zona de queda (água/lava).
- **Mapas**: cada mapa é um arquivo de dados que lista os trechos da pista, o tema
  (cores, materiais, iluminação) e a mecânica marcante.
- **Sistemas da partida**: lobby, intervalo com votação, largada, checkpoints,
  cronômetro, chegada, pontuação, placar, tela do jogador, melhores tempos salvos.
- **Verificação sem Studio**: um validador automático confere se cada mapa tem
  largada, chegada e checkpoints em ordem e se nenhum vão é maior que um pulo;
  testes automáticos cobrem a lógica de rodada e pontuação; cada mapa ganha uma
  imagem de vista de cima para conferência.

### Os 10 mapas

| # | Tema | Mecânica marcante |
|---|---|---|
| 1 | Píer na praia | Introdução: plataformas e vigas sobre a água |
| 2 | Fábrica | Esteiras e prensas |
| 3 | Vulcão | Plataformas que caem sobre lava |
| 4 | Geleira | Piso escorregadio e pêndulos |
| 5 | Templo na selva | Troncos rolantes e pisos que somem |
| 6 | Ilhas nas nuvens | Trampolins e ventiladores |
| 7 | Parque de diversões | Varredores e discos giratórios |
| 8 | Estação espacial | Gravidade baixa e lasers |
| 9 | Castelo | Paredes que empurram e pêndulos em sequência |
| 10 | Gincana final | Pista longa que mistura tudo |

## 3. Equipes

Eu coordeno: integro o trabalho das duas equipes, rodo as verificações e publico o
resultado. Em cada equipe o Opus projeta e revisa, e os dois Sonnets implementam.

| Equipe | Área | Opus | Sonnet 1 | Sonnet 2 |
|---|---|---|---|---|
| 1 — Pista | Obstáculos e mapas | Desenha os mapas, define cada obstáculo, revisa | Obstáculos | Mapas e temas |
| 2 — Sistemas | Partida e tela | Arquitetura da rodada, revisa | Rodada, checkpoints, pontuação, duplas | Tela do jogador, placar, dados salvos |

O combinado entre as duas equipes é o formato do mapa: onde ficam largada, chegada,
checkpoints numerados e zonas de queda. Ele é fechado na Etapa 0, antes de as
equipes trabalharem em paralelo.

## 4. Etapas

Cada etapa termina com um teste seu no Studio (15 a 20 minutos). As datas são o
limite de cada etapa; o código de uma etapa sai em horas de sessão, então o que
dita o calendário é a volta dos seus testes.

| Etapa | Até | Entrega | Seu teste |
|---|---|---|---|
| 0. Fundação | ter 08/12 | Projeto montado, arquivo do jogo gerado aqui, lobby vazio, formato de mapa fechado | Abrir o arquivo no Studio e confirmar que carrega |
| 1. Primeiro jogável | qui 10/12 | Partida completa em 1 mapa (Píer): largada, checkpoints, queda, chegada, placar; 6 obstáculos | Jogar uma partida inteira |
| 2. Cinco mapas | dom 13/12 | Mapas 2 a 5, mais 5 obstáculos, votação de mapa, pontuação por colocação, duplas | Jogar os 5 e dizer o que está difícil, fácil ou quebrado; testar dupla com um amigo |
| 3. Dez mapas | qua 16/12 | Mapas 6 a 10, obstáculos restantes, melhores tempos salvos, sons | Jogar os 10 |
| 4. Ajuste | sáb 19/12 | Dificuldade acertada pelo seu retorno, correções, tela final, teste com mais jogadores | Partida com amigos; publicar pelo Studio |
| Folga | seg 21/12 | Reserva para o que escorregar | — |

Situação em 07/12: os 10 mapas e os sistemas das Etapas 1 a 3 (rodada, votação, duplas, variação
com colisão, tempos salvos, espectador) estão implementados e passam em todas as verificações que
rodam sem o Studio (lista em [TESTES.md](TESTES.md)). Falta da Etapa 3: sons. Nada rodou ainda no
motor do Roblox, então física e aparência não foram vistas: os roteiros de teste são
[TESTE-ETAPA1.md](TESTE-ETAPA1.md) (primeira partida) e [TESTE-JOGO.md](TESTE-JOGO.md) (10 mapas,
votação, duplas). A Etapa 4 (ajuste de dificuldade) depende do que esses testes mostrarem.

### Critério de "jogável" para cada mapa

1. Dá para ir da largada à chegada sem travar nem atravessar o chão.
2. Cair leva ao último checkpoint.
3. O tempo e a colocação aparecem no fim.
4. Passou no validador automático e em um teste seu.

## 5. Riscos

| Risco | Efeito | O que faço |
|---|---|---|
| Não consigo abrir nem jogar o jogo daqui | Erros de física e de dificuldade só aparecem no seu teste | Validador, testes automáticos e imagens dos mapas; quatro testes seus no calendário |
| Testes seus atrasam | O prazo escorrega junto, porque o ajuste depende deles | Meta interna de 10 mapas em 16/12, com 5 dias de reserva |
| Não dá para testar com 50 jogadores antes de publicar | Lentidão ou largada apertada só aparecem com servidor cheio | Largada e pista largas para 50, obstáculos leves para o servidor, simulação de jogadores falsos na Etapa 4 |
| Visual feito só de blocos | Aparência simples | Tema forte por mapa; modelos melhores ficam para depois do prazo |
| Repositório do jogo ainda não existe | O trabalho fica estacionado num branch do `controle-fluxo` | Mudo tudo para `roblox-gincana` assim que você criar |

## 6. O que preciso de você

1. Responder as perguntas em aberto de [MODOS.md](MODOS.md), seção 4.
2. Confirmar ou corrigir as outras regras da seção 1.
3. Roblox Studio instalado e um horário para cada um dos quatro testes.
4. Criar o repositório privado `roblox-gincana` quando puder.
