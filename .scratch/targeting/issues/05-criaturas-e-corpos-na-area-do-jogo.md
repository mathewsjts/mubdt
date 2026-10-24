# 05: Criaturas e Corpos com loot na Área do jogo

**What to build:** leitores que, dada a Área do jogo (15×11 sqm), devolvem os sqm relativos ao personagem das Criaturas (pelas barras de HP acima delas, fora a do próprio personagem), o sqm do Alvo (pelo quadrado em volta dele) e os sqm dos Corpos com loot (pelo anel pontilhado). `mubdt-cli targeting` ganha `--game x,y,w,h` e imprime esses sqm. Ver "Leitores" em `../spec.md`.

**Blocked by:** 02 (capturas de referência)

**Status:** ready-for-agent

- [ ] Nas capturas do ticket 02, os sqm das Criaturas e do Alvo batem com o anotado.
- [ ] A barra do personagem (com a de Mana embaixo) nunca conta como Criatura.
- [ ] Corpo com anel é encontrado; o mesmo lugar depois do loot não tem corpo.
- [ ] Imagem sem Criaturas → lista vazia.
- [ ] `mubdt-cli targeting --game …` imprime Criaturas, Alvo e corpos.
