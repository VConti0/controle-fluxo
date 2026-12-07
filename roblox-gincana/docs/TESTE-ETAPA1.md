# Teste da Etapa 1 — primeira partida no Píer

Este código nunca rodou no motor do Roblox. Aqui ele passa por testes, conferência de tipos e um
simulador de partidas (veja [TESTES.md](TESTES.md)), mas física e aparência só aparecem no Studio.
O teste abaixo é a primeira execução de verdade; o que importa é você me mandar o que viu.

## Antes de começar

1. Abra `gincana.rbxlx` no Roblox Studio.
2. No menu View, abra as janelas **Output** e **Script Analysis**.
3. Aperte **Play**.

## Roteiro da partida

| # | O que fazer | O que deve acontecer |
|---|---|---|
| 1 | Entrar no jogo | Output mostra `[Gincana] servidor no ar: 11 mapa(s), até 50 jogadores` e `[Gincana] cliente no ar`. Na tela: barra no topo "Ninguém na gincana — aperte Entrar", botão "Entrar na gincana" no meio da borda esquerda e "Placar" no meio da borda direita |
| 2 | Apertar "Entrar na gincana" | O botão vira "Sair da gincana". A barra mostra "Próxima rodada em 0:20 · Clássica", contando |
| 3 | Esperar o intervalo acabar | Em menos de 6 s o personagem aparece parado na largada amarela do Píer, com um portão vermelho à frente. Número grande 3, 2, 1 e depois "VAI!" |
| 4 | Correr | O portão some e o personagem anda na hora, sem tranco. Relógio no topo e "Checkpoint 0/3"; o contador sobe ao pisar em cada checkpoint amarelo |
| 5 | Cair na água de propósito | A tela pisca e aparece "Voltando ao checkpoint". O personagem reaparece em cima do último checkpoint em menos de meio segundo, uma vez só |
| 6 | Esc → Redefinir personagem | Volta ao checkpoint **sem morrer** |
| 7 | Cruzar a chegada verde | Abre o painel "Resultado — Píer · Clássica" com a sua linha em amarelo, "1º", o tempo e "+10". O tempo bate com o relógio |
| 8 | Esperar 10 s | Volta ao lobby, o painel fecha e começa outro intervalo. "Placar" mostra 10 pontos e 1 vitória |
| 9 | Apertar "Sair da gincana" no intervalo | A barra volta a "Ninguém na gincana — aperte Entrar" e nenhuma rodada começa |

## Obstáculos do Píer, na ordem em que aparecem

| Obstáculo | O que testar | O que deve acontecer |
|---|---|---|
| Varredor (barra giratória) | Ser atingido parado, pular por cima, encostar no eixo | A barra não perde velocidade; quem é varrido cai na água e volta ao checkpoint, sem ser arremessado para muito longe |
| Bate-estacas (3 prensas) | Passar no tempo certo; ficar embaixo de propósito; ficar ao lado | Só derruba quem está embaixo. Não dá para subir na cabeça da prensa |
| Vigas | Atravessar por qualquer uma das 5 | Dá para andar sem escorregar |
| Barcos (3 plataformas que vão e voltam) | Ficar parado em cima por 3 idas e voltas; pular neles em movimento | O barco carrega o personagem junto, sem tremer |
| Tábuas podres (caem) | Pisar e esperar | Treme por 0,8 s, afunda e volta em 4 s |
| Tábuas que somem | Observar e atravessar | Fileiras alternam, piscam antes de sumir, e sempre há um momento para passar |
| Trampolins | 10 saltos seguidos | Sempre a mesma altura, e dá para chegar ao píer alto |

Ao entrar no mapa, a luz muda para a do Píer; no lobby ela volta ao normal.

## O que me mandar se algo falhar

- O número do passo (ou o nome do obstáculo) e o que apareceu no lugar do esperado.
- Todas as linhas da janela Output que começam com `[Gincana]` ou `[Obstacles]`,
  e qualquer linha vermelha, com o caminho do script e o número da linha.
- A lista da janela Script Analysis filtrada por erros.
- Se for posição ou física (tranco, caiu da largada, voltou duas vezes, foi
  arremessado), um print ou um vídeo curto.

## O que os revisores acham mais provável de dar errado

1. O varredor arremessar o jogador longe demais.
2. O barco não carregar o personagem direito nas pontas.
3. O trampolim não lançar, ou lançar fraco.
4. O personagem dar um tranco ao ser solto no "VAI!".
5. Os botões da tela ficarem em cima do direcional no celular (teste com o
   emulador de dispositivo do Studio, celular deitado).

Cada um já tem um ajuste previsto; basta dizer qual apareceu.
