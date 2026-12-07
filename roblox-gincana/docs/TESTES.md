# O que é testado aqui, sem o Roblox Studio

Não há Roblox Studio neste ambiente (é um contêiner Linux). Tudo abaixo roda com
`./tools/check.sh` e precisa terminar com "Tudo certo.".

| Verificação | O que confere | O que não confere |
|---|---|---|
| Mapas (`tools/validate-maps.luau`, `tools/maplib/check.luau`) | Cada mapa contra o contrato (peças obrigatórias, checkpoints, limites) e a travessia: vãos, subidas, largura, corredor livre sob obstáculo, reaparecer seguro, atributos de cada obstáculo | Se o obstáculo é divertido, difícil demais ou fácil demais |
| Testes (`tests/*.spec.luau`) | Regras puras: classificação, pontuação, duplas, largada, geometria, movimento e acerto dos obstáculos, e os números de cada mapa | Qualquer coisa que dependa do motor do Roblox |
| Sintaxe (`tools/check-syntax.luau`) | Todos os arquivos compilam | — |
| Tipos (`tools/typecheck/`) | Todo o código de `src/` contra a API real do Roblox: nome de propriedade, método e enum, número e tipo dos argumentos | Não roda nada |
| Simulador (`tools/sim/`) | O código real do servidor e do jogador em 18 partidas roteirizadas: fases da rodada, fila, largada, checkpoints, quedas, chegada, resultado, pontos, placar, votação, duplas, variação com colisão (grupos), recordes com um armazenamento em memória, espectador, textos e tamanhos da tela (inclusive celular), início e fim dos obstáculos em todos os mapas, uma corrida completa em cada um dos 10 mapas, e o jogo básico seguindo de pé com votação, duplas e dados quebrados de propósito | Física, colisão, aparência, latência de rede, o armazenamento de verdade |

## O que só o motor do Roblox mostra

- **Física**: varredor, plataformas, esteira, tronco, disco, pêndulo e parede são montados com
  dobradiças e trilhos do motor; aqui eles são criados e desfeitos, mas não se mexem.
- **Efeitos no personagem**: trampolim, gelo e corrente de ar foram conferidos por conta (a corrente
  de ar tem um teste que simula a gravidade), não no personagem de verdade.
- **Aparência e toque**: cores, luz, texto que não cabe, botões no celular.
- **Carga**: 50 jogadores, quadros por segundo no mapa Final.

A lista do que observar em cada mapa está no fim de [equipe1-mapas.md](equipe1-mapas.md), e o
roteiro da primeira partida em [TESTE-ETAPA1.md](TESTE-ETAPA1.md); o do jogo completo, em
[TESTE-JOGO.md](TESTE-JOGO.md).

## Defeitos que os testes daqui já pegaram

| Defeito | Quem pegou |
|---|---|
| Laser não acertava quem passava por um feixe fino entre os pés e o tronco | Revisão; hoje há teste |
| Corrente de ar não vencia a gravidade: os mapas Nuvens e Final não tinham como ser terminados | Revisão dos mapas; hoje há teste |
| Pêndulo só alcançava o meio da pista e sobravam faixas livres nas bordas | Revisão dos mapas; trechos estreitados |
| Varredor do Píer a 2 studs do checkpoint (quem reaparecia era varrido) | Regra nova do validador |
| Lobby recebia um resultado vazio por 10 s quando o último corredor saía | Simulador |
| Corredor ficava 10 s sem o botão da fila depois de fechar o resultado | Simulador |
| Com a votação quebrada, a tela ainda mostrava cartões que não recebiam voto | Simulador |
| Com as duplas quebradas, o botão "Dupla" aparecia e não fazia nada | Simulador |
