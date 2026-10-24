# 03: Leitura da Harmonia

**What to build:** um leitor que encontra a fileira de 5 pontos da Harmonia ao lado da barra de experiência e devolve quantos estão cheios (0…5), ou `nil` quando a fileira não está na imagem. Aceita uma área selecionada à mão. Cria o subcomando `mubdt-cli targeting screenshot.png`, que por ora imprime a Harmonia. Ver "Leitores" e "CLI" em `../spec.md`.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Fixtures recortadas da faixa do topo dos screenshots `13.28.44` (2) e `13.35.22` (5), com espaço em volta para exercitar a detecção.
- [ ] Uma imagem sem a fileira devolve `nil`.
- [ ] Com a área informada à mão, a leitura usa essa área.
- [ ] `mubdt-cli targeting` imprime a Harmonia lida.
