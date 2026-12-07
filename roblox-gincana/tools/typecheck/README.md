# Conferência de tipos contra a API do Roblox

`./tools/typecheck/run.sh` confere todos os arquivos de `src/` com o verificador de tipos do próprio
Luau e as definições da API do Roblox, sem o Studio. Pega nome de propriedade, método ou enum que
não existe, número de argumentos errado e tipo trocado — o tipo de erro que o Studio mostraria na
janela Script Analysis.

A primeira execução baixa e compila o verificador em `build/typecheck` (uns 3 minutos); as
seguintes levam menos de um minuto. Precisa de `cargo`, `python3`, `patch` e `curl`.

## Peças

| Arquivo | Para quê |
|---|---|
| `run.sh` | Faz tudo: compila se preciso, baixa as definições, gera o manifesto, roda e filtra |
| `src/main.rs` | Programa que chama o verificador em cada arquivo do manifesto |
| `luau-analyze.patch` | Ajustes na crate `luau-analyze` 0.0.1: limites maiores (as definições do Roblox são grandes), `require` por caminho de instância (`script.Parent.X`, `game:GetService("…").X`, `WaitForChild`), estreitamento por `IsA`, tipos `Enum.Nome` e erros só do próprio arquivo |
| `augment-defs.py` | Acrescenta às definições `Instance.new("X") -> X`, `GetService("X") -> X`, `FindFirstChildOfClass("X") -> X?` e parecidos, que as ferramentas do Roblox resolvem por código |
| `manifest.py` | Lista cada arquivo com o seu caminho dentro do jogo, seguindo `default.project.json` |
| `filter.py` | Descarta o que é limite da ferramenta e mostra o resto; sai com erro se sobrar algo |

## O que o filtro descarta

O verificador não conhece a árvore do jogo (o Studio conhece), então três famílias de mensagem são
ruído e ficam de fora; o número aparece na última linha da saída:

- `Key 'X' not found in class …` quando `X` é o nome de um script ou pasta do projeto;
- `Instance? could be nil` em linha com `script.Parent`;
- `only returns 1 value, but 2 are required` em linha com `pcall(`.

O primeiro item esconde um erro de digitação que coincida com outro nome do projeto (por exemplo
`ReplicatedStorage.Players`). Esses caminhos são exercitados pelo simulador (`tools/sim`).

## O que não cobre

Só tipos. Não roda nada: lógica, física e aparência ficam com os testes, o simulador e o Studio.
