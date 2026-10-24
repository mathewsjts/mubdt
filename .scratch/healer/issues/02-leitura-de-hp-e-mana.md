# 02: Leitura de HP e Mana na tela

**What to build:** o bot passa a saber o HP % e o Mana % do personagem a partir da captura da janela. Um leitor de barras encontra sozinho as barras de HP e Mana no topo da janela e mede o percentual pelo comprimento do preenchimento, funcionando com a barra de HP verde, verde-amarelada, amarela ou vermelha e ignorando o texto "148/155" desenhado por cima. O jogador vê o resultado de duas formas: um subcomando da CLI que lê um screenshot e imprime os percentuais e as áreas das barras, e uma leitura ao vivo de HP % e Mana % na aba Calibração, com as áreas detectadas desenhadas sobre a captura. Ver "Leitura das barras" e "Testing Decisions → Costura 1" em `../spec.md` (cores medidas, estratégia de detecção e valores esperados).

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Leitor de barras em MUBDTCore: recebe a imagem da janela (e, opcionalmente, áreas já conhecidas) e devolve HP e Mana como frações e as áreas das barras, ou nada quando não encontra barras plausíveis.
- [x] Os pixels são lidos com as cores cruas da captura, como no minimapa.
- [x] O percentual vem da borda direita do preenchimento "saturado vs. cinza", sem comparar contra as cores específicas do HP.
- [x] Fixtures: os 6 screenshots de `screenshots/` recortados numa faixa do topo que contém as duas barras com margem, versionados como recursos do alvo de testes.
- [x] Testes: cada fixture lê o HP esperado (95,5 / 85,8 / 87,7 / 82,6 / 49,7 / 18,7%) e Mana 100% com tolerância de ±1 ponto; um recorte sem barras devolve nada; com áreas informadas, a leitura usa essas áreas.
- [x] Subcomando da CLI lê HP % e Mana % de um screenshot e imprime as áreas encontradas; documentado no README junto do `locate`.
- [x] A aba Calibração mostra HP % e Mana % ao vivo e desenha as áreas detectadas sobre a captura.

## Comments

- 2026-10-24: Implementado na branch de integração `feature/healer`, commits 44ca4ba (VitalsReader, CLI `vitals`, leitura ao vivo na Calibração); checagem das áreas informadas em 1edc4d6; Mana vazia e painel azul em a671f86. Testes: `swift test` (54), `swift build` e `scripts/build-app.sh` passando. Validação no jogo fica para o ticket 06.
