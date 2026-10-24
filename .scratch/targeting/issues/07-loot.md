# 07: Decisão: loot

**What to build:** o passo de decisão aperta a hotkey de Quick Loot quando o Alvo morre (some da Battle List com HP baixo), mas não quando sai da tela com HP alto. Terminada a luta, vai aos Corpos com loot até o raio configurado, do mais perto ao mais longe: aperta Quick Loot se adjacente, senão clica no sqm do corpo para andar e aperta ao chegar; desiste do corpo depois das tentativas configuradas. Enquanto há corpo pendente, o Targeting está ocupado. Ver "Decisão do Targeting → Morte / Loot depois da luta" em `../spec.md`.

**Blocked by:** 06 (decisão: Alvo e Regras de ataque)

**Status:** ready-for-agent

- [ ] Testes: Quick Loot na morte; nada quando o Alvo sai da tela com HP alto.
- [ ] Testes: corpo adjacente → só a tecla; corpo a 3 sqm → clique para andar, depois a tecla.
- [ ] Testes: desiste depois das tentativas; corpo fora do raio ignorado.
- [ ] Testes: ocupado enquanto há corpo pendente; livre depois.
