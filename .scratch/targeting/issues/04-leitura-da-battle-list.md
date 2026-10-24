# 04: Leitura da Battle List

**What to build:** um leitor que encontra a Battle List pelo cabeçalho e devolve as entradas na ordem, cada uma com o retângulo clicável, o HP % e se é o Alvo. Lista vazia é uma leitura válida; Battle List ausente é `nil`. Aceita área selecionada à mão. `mubdt-cli targeting` passa a imprimir as entradas. Ver "Leitores" em `../spec.md`.

**Blocked by:** 02 (capturas de referência)

**Status:** ready-for-agent

- [ ] `13.28.44` → lista vazia; `13.35.22` → 1 entrada, HP ~85%, não Alvo.
- [ ] Captura com várias entradas → ordem e HP % corretos (±2 pontos).
- [ ] Captura atacando → só a entrada do Alvo marcada.
- [ ] Imagem sem Battle List → `nil`; com área manual, usa a área.
- [ ] `mubdt-cli targeting` imprime as entradas.
