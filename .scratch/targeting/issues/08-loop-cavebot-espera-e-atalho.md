# 08: Loop do Targeting, Cavebot espera e ⌃⌥T

**What to build:** o Targeting roda num loop próprio (start/stop, `FrameReader.targeting`, intervalo configurável) com ou sem o Cavebot, localizando o personagem pelo minimapa quando o Cavebot não está rodando. O Cavebot consulta se o Targeting está ocupado: enquanto estiver, não clica e o tempo parado não conta para pular o waypoint. ⌃⌥T liga e desliga o Targeting de qualquer app. O Targeting abre sempre desligado e não liga sem a Área do jogo calibrada. Ver "Loop, Cavebot e entrada" em `../spec.md` e `docs/adr/0001-targeting-usa-chase-e-o-cavebot-espera.md`.

**Blocked by:** 06 (decisão: Alvo e Regras de ataque)

**Status:** ready-for-agent

- [ ] Loop com start/stop, logs só quando mudam, cada ação no Log com o motivo.
- [ ] Teste do Cavebot com "ocupado" falso: não clica e não pula waypoint enquanto ocupado; volta a andar quando livre.
- [ ] Sem Área do jogo, ligar mostra o motivo e não inicia.
- [ ] ⌃⌥T registrado como ⌃⌥H; ⌃⌥P não mexe no Targeting.
- [ ] Nunca ativa o Tibia; teclas e cliques só com o Tibia em primeiro plano.
