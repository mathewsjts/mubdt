# 05: Criaturas e Corpos com loot na Área do jogo

**What to build:** leitores que, dada a Área do jogo (15×11 sqm), devolvem os sqm relativos ao personagem das Criaturas (pelas barras de HP acima delas, fora a do próprio personagem), o sqm do Alvo (pelo quadrado em volta dele) e os sqm dos Corpos com loot (pelo anel pontilhado). `mubdt-cli targeting` ganha `--game x,y,w,h` e imprime esses sqm. Ver "Leitores" em `../spec.md`.

**Blocked by:** 02 (capturas de referência)

**Status:** resolved

- [x] Nas capturas do ticket 02, os sqm das Criaturas e do Alvo batem com o anotado.
- [x] A barra do personagem (com a de Mana embaixo) nunca conta como Criatura.
- [x] Corpo com anel é encontrado; o mesmo lugar depois do loot não tem corpo.
- [x] Imagem sem Criaturas → lista vazia.
- [x] `mubdt-cli targeting --game …` imprime Criaturas, Alvo e corpos.

## Comments

**2026-10-24** — Resolvido no commit `c7fc93d` (branch `targeting/05-criaturas-e-corpos`).

- API (MUBDTCore):
  - `SqmOffset(dx:dy:)`: sqm relativo ao personagem, `dx` para o leste, `dy` para o sul; `.character` = (0, 0). Some ao `Position.offset(dx:dy:)` para virar sqm do mapa.
  - `CreatureReader.read(image:gameArea:) -> CreatureReading?`: `creatures: [SqmOffset]` (uma por barra de HP, a mais perto primeiro, por Chebyshev) e `target: SqmOffset?` (Alvo pelo quadrado vermelho).
  - `CorpseReader.read(image:gameArea:) -> [SqmOffset]?`: sqm dos Corpos com loot, o mais perto primeiro.
  - `gameArea` vai em **pixels da captura**; o `BotConfig.gameRect` está em pontos: o loop (ticket 08) converte com `CapturedFrame.pixelRect(_:)`. A área pode passar da borda da imagem (só a parte visível é lida); `nil` só quando ela está toda fora.
- Medido nas capturas (Retina, 128 px por sqm): a barra de HP de uma Criatura tem 61×8 px e o tamanho não muda com a escala do jogo. Fica centrada sobre a Criatura desenhada (1/4 de sqm para cima e para a esquerda do sqm dela) e termina ~3/4 de sqm acima do centro do sqm. O quadrado vermelho do Alvo tem ~1 sqm, centrado na Criatura desenhada. A luz do jogo escurece a barra e o quadrado (verde `007000`, vermelho até `430000` nas cavernas), por isso a barra é achada pela forma (preenchimento liso com moldura escura, ≥ 7× mais largo que alto) e não pela cor. A barra do personagem tem a de Mana logo embaixo (azul `0000ff`, sem escurecer); além disso, nenhuma barra que cai no sqm (0, 0) conta.
- Alvo: soma de quanto de cada lado do quadrado está vermelho; precisa de 3 dos 4 lados com ≥ 40%. Um vizinho do Alvo mostra no máximo 2 lados do quadrado do Alvo em volta dele (`14.05.01`, `14.05.27`). Com Criaturas andando, o sqm é o mais perto da posição desenhada.
- Valores medidos que diferem do anotado em `capturas.md`: em `13.35.22` o Footman está **ao sul** (meio passo para o leste), não a sudoeste; em `14.04.45` o Ghost está em (1, −3), não ~2 ao norte; em `14.05.00` o Skeleton (Alvo) está no meio de um passo, a 2,5 sqm a leste, e a leitura dá (3, 0): essa captura ficou fora dos testes por estar na fronteira entre dois sqm. Valores por captura em `Tests/MUBDTCoreTests/CreatureReaderTests.swift`.
- Corpo com loot: anel de pontos azul-acinzentados (~55 px, menos de meio sqm), centrado no sqm do corpo. **Lacuna:** nenhuma captura inteira tem anel (`14.05.40` foi tirada logo depois de "You looted 3 corpses."). `13.35.20` e `13.35.24` não são ampliadas: são capturas parciais na mesma escala Retina (barra de 61 px), então a fixture positiva está na escala real; a Área do jogo delas foi posicionada pela barra do personagem. O anel foi visto uma vez só, de dia e na grama: falta validar em caverna escura e com vários corpos (ticket 10). `13.35.22` (janela inteira, mesmo corpo depois do loot) e as outras capturas não têm anel e o leitor não acha nenhum.
- Fixtures: `Tests/MUBDTCoreTests/Fixtures/jogo-*.png`, recortes da janela em volta do personagem e das Criaturas (origem de cada recorte em `CreatureReaderTests.swift`), 3,7 MB no total.
- `mubdt-cli targeting <img> --game x,y,w,h` imprime Criaturas, Alvo e corpos (`printGameArea`). Nas capturas inteiras, `--game 663,259,1920,1408`. Battle List + Harmonia + Área do jogo levam ~0,1 s em release na janela inteira.
- `swift build` ok; `swift test`: 78 testes passando (7 novos: Criaturas em 9 capturas, sem Criaturas, barra copiada com e sem Mana, área fora da imagem, corpo com anel e 9 capturas sem anel).
