# 10: Validação no jogo e README

**What to build:** confirmar no jogo que o Targeting luta como especificado e registrar no README. Testar sozinho e com o Cavebot; com uma Criatura atrás de uma porta (ignorada em 10 s); com várias Criaturas em volta (Regra ao redor); com Monk chegando a 5 de Harmonia (spender); com magia direcional (virada); com corpos perto e longe (loot); com o Tibia fora de foco. Atualizar o README: seção do Targeting, Chase ligado obrigatório, filtros da Battle List, hotkey de Quick Loot, teclas de virar, ⌃⌥T e o que foi validado.

**Blocked by:** 09 (aba Targeting e Calibração)

**Status:** ready-for-human

- [ ] Ataca pela ordem da Battle List e não troca de Alvo no meio.
- [ ] Criatura inalcançável é ignorada e o Cavebot segue.
- [ ] Regras de ataque por área, Mana e Harmonia disparam como configurado; cura e ataque saem juntas.
- [ ] Virada antes da magia direcional.
- [ ] Quick Loot depois de cada morte; corpos longe são saqueados depois da luta.
- [ ] O Cavebot espera a luta e o loot e não pula waypoint por isso.
- [ ] README atualizado.

## Comments

- 2026-10-24: primeiro teste no jogo: magias e loot não saíam, e o bot clicava na entrada a cada 1 s (ataca/cancela). Causa: o bot devolve o cursor com um warp, que não gera evento, e o Tibia continua desenhando o hover sobre a entrada clicada; com o hover a moldura vermelha do Alvo fica rosada (~(202,106,106)) e o `BattleListReader` não a reconhecia. Sem Alvo na Battle List, a decisão clicava de novo depois do `markWait`, o que cancelava o ataque; sem luta acompanhada não havia magia nem Quick Loot na morte. Achado com um trace temporário dos frames depois de cada clique (`diagnostics/trace-2026-10-24_16-18-*`). Corrigido: o leitor aceita o vermelho clareado pelo hover; ao devolver o cursor sai também um `mouseMoved`; com o quadrado vermelho na tela e nenhuma entrada marcada, o bot espera em vez de clicar de novo. Fixtures `battle-list-alvo-com-hover` e `battle-list-hover-sem-alvo` vêm desses frames.
