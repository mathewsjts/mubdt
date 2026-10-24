# 04: Leitura da Battle List

**What to build:** um leitor que encontra a Battle List pelo cabeçalho e devolve as entradas na ordem, cada uma com o retângulo clicável, o HP % e se é o Alvo. Lista vazia é uma leitura válida; Battle List ausente é `nil`. Aceita área selecionada à mão. `mubdt-cli targeting` passa a imprimir as entradas. Ver "Leitores" em `../spec.md`.

**Blocked by:** 02 (capturas de referência)

**Status:** resolved

- [x] `13.28.44` → lista vazia; `13.35.22` → 1 entrada, HP ~85%, não Alvo.
- [x] Captura com várias entradas → ordem e HP % corretos (±2 pontos).
- [x] Captura atacando → só a entrada do Alvo marcada.
- [x] Imagem sem Battle List → `nil`; com área manual, usa a área.
- [x] `mubdt-cli targeting` imprime as entradas.

## Comments

**2026-10-24** — Resolvido no commit `3b65455` (branch `targeting/04-battle-list`).

- `BattleListReader.read(image:area:) -> BattleListReading?` em `Sources/MUBDTCore/BattleListReader.swift`. `BattleListReading` tem `entries: [BattleListEntry]` (de cima para baixo), `area` (onde foi lida, em pixels da janela) e `alvo`. `BattleListEntry` tem `rect` (ícone + nome + barra, onde clicar), `hp` (fração 0…1, como no `VitalsReader`) e `isAlvo`.
- Cabeçalho: o título "Battle List" é procurado como um gabarito da fonte do cliente (cada pixel da fonte = 2×2 no Retina), em qualquer escala inteira de 1 a 3; também lê a janela com metade dos pixels (teste com a fixture reduzida). Entradas: barras de HP com moldura preta, alinhadas e uma a cada ~4,4 alturas de barra; HP = preenchido saturado / largura interna. Alvo: colunas vermelhas dos dois lados do ícone. A moldura preta do hover (`13.35.22`, Ghost em `14.05.00`) não conta.
- `area` dada: se o cabeçalho está nela, lê como na detecção automática (a `area` devolvida, do cabeçalho até o fim da janela, pode ser passada de volta no próximo quadro); sem o cabeçalho, lê as entradas a partir do topo da área (seleção à mão). `nil` só sem cabeçalho e sem área, ou com área fora da imagem.
- **HP medido em `13.35.22` é 76% (199/262 px), não ~85%** como o ticket estimava; os testes usam os valores medidos (barra de 262 px internos). Valores por captura em `Tests/MUBDTCoreTests/BattleListReaderTests.swift`.
- Fixtures: `Tests/MUBDTCoreTests/Fixtures/battle-list-*.png` (8 capturas, recorte x 2860…3290, y 110…570 da janela).
- `mubdt-cli targeting <img> [--battle-list x,y,w,h] [--harmonia x,y,w,h]` imprime as entradas (HP, Alvo, retângulo de clique). Na janela inteira (3600×2338), a leitura da Battle List + Harmonia leva ~0,1 s em release; o loop (ticket 09) deve passar a `area` encontrada de volta para não varrer a janela toda a cada quadro.
- `swift build` ok; `swift test`: 71 testes passando (8 novos da Battle List, um deles com 7 capturas).
