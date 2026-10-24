# 06: Decisão: Alvo, Criaturas ignoradas e Regras de ataque

**What to build:** o passo de decisão do Targeting, puro e testável como o `HealerDecision`, com teclado, mouse e relógio injetados. Escolhe o Alvo pela ordem da Battle List sem trocar no meio, pula entradas sem caminho no mapa, ignora o Alvo que não perde HP em 10 s (lembrado pelo sqm ±1 por 60 s), lança a primeira Regra de ataque que casa respeitando o Canal ataque e o cooldown próprio, e vira o personagem para o maior cone antes de uma Regra direcional. Devolve o status e se o Targeting está ocupado. Inclui o tipo Regra de ataque e a configuração do Targeting em `BotConfig`. Ver "Configuração", "Regra de ataque" e "Decisão do Targeting" em `../spec.md`.

**Blocked by:** 03 (Harmonia), 04 (Battle List), 05 (Criaturas e corpos)

**Status:** ready-for-agent

- [ ] Configuração do Targeting salva em `BotConfig`; configurações antigas abrem.
- [ ] Testes: ordem da Battle List; não troca de Alvo; pula entrada sem caminho; ignora depois do tempo sem dano e volta a considerar depois do tempo ignorada; sem posição, pula o A*.
- [ ] Testes: prioridade das regras; mínimo por área (alvo, ao redor, direcional); Mana e Harmonia mínimas; cooldown próprio e do Canal ataque.
- [ ] Testes: virada para o maior cone, empate para o Alvo, só antes de regra direcional.
- [ ] Testes: fora de foco não faz nada; sem Battle List → "Battle List não encontrada" e não ocupado.
