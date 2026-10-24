# 01: Prefactor: captura compartilhada e entrada serializada

**What to build:** preparar o terreno para o Healer rodar ao lado do Cavebot sem mudar nada do que o jogador vê. O Cavebot passa a obter frames de uma fonte de captura que vários módulos podem compartilhar: quem pede um frame recebe o último se ele for recente o bastante, senão dispara uma nova captura. O acesso ao capturador da janela do Tibia fica serializado, porque ele guarda estado mutável. Os eventos de entrada passam a ser sequências atômicas (um clique completo, uma tecla completa) que não se intercalam entre si, para teclas de um módulo nunca caírem no meio de um clique de outro. Ver "Loop, captura e entrada" em `../spec.md`.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] O Cavebot (modos "Só rastrear" e "Iniciar cavebot") e a aba Calibração obtêm frames pela fonte compartilhada.
- [x] Dois pedidos de frame próximos no tempo reutilizam a mesma captura; um pedido depois do limite de idade dispara uma captura nova.
- [x] Chamadas concorrentes à fonte de captura não acessam o capturador ao mesmo tempo.
- [x] Clique (mover, apertar, soltar, devolver o cursor) e tecla (apertar, soltar) são cada um uma sequência que não se intercala com outra.
- [x] Nenhuma mudança de comportamento visível: os testes existentes passam e o build do app funciona.

## Comments

- 2026-10-24: Implementado na branch de integração `feature/healer`, commits e1446e8 (FrameSource compartilhado, InputSequencer); frescor global e checagem de foco sob o lock em b5d0e84, 31354f8. Testes: `swift test` (54), `swift build` e `scripts/build-app.sh` passando. Validação no jogo fica para o ticket 06.
