# 06: Validação no jogo e README

**What to build:** confirmar no jogo real que o Healer cura como especificado e registrar isso para quem usa o MUBDT. Testar o Healer sozinho jogando à mão, junto com o Cavebot e com o "Só rastrear"; com o Tibia fora de foco; com as barras cobertas ou a janela minimizada; com uma magia e uma poção disparando juntas. Capturar um screenshot com Mana parcial e adicioná-lo às fixtures da leitura das barras. Atualizar o README com a seção do Healer e o que foi ou não validado no jogo.

**Blocked by:** 03 (Healer mínimo funcionando), 04 (aba Healer completa e atalho ⌃⌥H), 05 (seleção manual das barras e diagnóstico)

**Status:** ready-for-human

- [ ] Healer cura jogando à mão, com o Cavebot andando e no modo "Só rastrear".
- [ ] Com outro app em primeiro plano, nada é apertado e o status mostra "Tibia fora de foco".
- [ ] Com as barras ilegíveis (janela minimizada, menu por cima, tela de login), nada é apertado e o status mostra "barras não encontradas".
- [ ] Uma regra de magia e uma de poção disparam no mesmo momento; o cooldown de cada Canal é respeitado.
- [ ] Hotkeys numéricas funcionam com o Chat Off.
- [ ] Screenshot com Mana parcial adicionado às fixtures, com o valor esperado no teste.
- [ ] README: seção do Healer (uso, Regras de cura, Canais, ⌃⌥H, aviso do Chat Off, seleção manual das barras) e o que foi validado no jogo.
