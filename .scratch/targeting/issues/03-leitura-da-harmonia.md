# 03: Leitura da Harmonia

**What to build:** um leitor que encontra a fileira de 5 pontos da Harmonia ao lado da barra de experiência e devolve quantos estão cheios (0…5), ou `nil` quando a fileira não está na imagem. Aceita uma área selecionada à mão. Cria o subcomando `mubdt-cli targeting screenshot.png`, que por ora imprime a Harmonia. Ver "Leitores" e "CLI" em `../spec.md`.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Fixtures recortadas da faixa do topo dos screenshots `13.28.44` (2) e `13.35.22` (5), com espaço em volta para exercitar a detecção.
- [x] Uma imagem sem a fileira devolve `nil`.
- [x] Com a área informada à mão, a leitura usa essa área.
- [x] `mubdt-cli targeting` imprime a Harmonia lida.

## Comments

- 2026-10-24: Implementado na branch `feature/targeting-03-harmonia`, commit 5d5ce6d (`HarmonyReader`, CLI `targeting`, fixtures `harmonia-13.28.44` e `harmonia-13.35.22`, README). O recorte `barras-23.22.32` do Healer já mostra a fileira vazia e cobre a Harmonia 0. Medidas (Retina, 2x): pontos de ~22–24 px, passo de 30 px, fileira em (1756, 216, 143, 24) da janela 3600×2338; cheio = anel e centro laranja (de 218,162,89 a 168,105,31), vazio = disco cinza 32–49 sobre o painel 55+. Testes: `swift test` (61) e `swift build` passando.
