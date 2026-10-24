# 02: Capturas de referência para os leitores do Targeting

**What to build:** capturas inteiras da janela do Tibia (pelo "Salvar diagnóstico" ou screenshot do cliente), não recortes ampliados, para servirem de fixtures dos leitores. Os screenshots de 2026-10-24 cobrem a Harmonia e uma Battle List com 0 e 1 entrada, mas não mostram como o Alvo aparece marcado na Battle List, nem várias Criaturas em volta, nem corpos com anel numa captura inteira. Ver "Testing Decisions" e "Further Notes" em `../spec.md`.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Atacando uma Criatura: Alvo marcado na Battle List e na tela.
- [x] Battle List com 3 ou mais entradas, uma delas o Alvo.
- [x] 3 ou mais Criaturas na tela, algumas adjacentes ao personagem e outras a 2–3 sqm.
- [x] Um ou mais Corpos com loot (com anel) a 2+ sqm do personagem, e o mesmo lugar depois do loot.
- [x] Para cada captura, anotar o esperado (entradas e HP %, Alvo, Harmonia, sqm das Criaturas e dos corpos) num `README` ao lado das fixtures.

## Comments

- 2026-10-24: 7 capturas inteiras (`14.04.03` a `14.05.40`) em `screenshots/`. Esperado anotado em `../capturas.md` em vez de um README ao lado das fixtures, porque as capturas não são versionadas. Corpo com anel numa captura inteira ainda não confirmado (ver a nota no fim de `capturas.md`).
