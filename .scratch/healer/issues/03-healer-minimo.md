# 03: Healer mínimo funcionando

**What to build:** o jogador liga o Healer numa nova aba "Healer", cadastra Regras de cura e o personagem passa a ser curado pelas hotkeys configuradas no Tibia. Cada Regra de cura observa HP ou Mana, dispara abaixo de um percentual, pode exigir um mínimo de Mana, aponta uma hotkey e pertence a um Canal (magia ou poção). A cada passo, cada Canal dispara no máximo a primeira regra ativa que casa, respeitando o cooldown do Canal (1 s por padrão). O Healer tem seu próprio loop (0,1 s por padrão), independente do Cavebot, usando a captura compartilhada. Não aperta nada quando não lê as barras ("barras não encontradas") nem quando o Tibia não está em primeiro plano ("Tibia fora de foco"), e nunca traz o Tibia para frente. As regras ficam salvas nas configurações globais; o Healer sempre abre desligado. Ver "Regra de cura", "Decisão do Healer", "Configuração" e "Testing Decisions → Costura 2" em `../spec.md`.

**Blocked by:** 01 (captura compartilhada e entrada serializada), 02 (leitura de HP e Mana)

**Status:** resolved

- [x] Tipo Regra de cura (ativa, recurso, abaixo de, mínimo de Mana opcional, hotkey, Canal) e configuração do Healer (regras, cooldown por Canal, intervalo de leitura) salvos nas configurações globais; configurações antigas sem esses campos continuam abrindo.
- [x] Passo de decisão do Healer em MUBDTCore com teclado e relógio injetados; devolve status com percentuais, mensagem e ações disparadas.
- [x] Testes do passo de decisão: prioridade pela ordem dentro do Canal; magia e poção no mesmo passo; cooldown por Canal (não repete antes, repete depois); poção de HP bloqueia poção de mana no mesmo passo; mínimo de Mana impede a regra; regra desativada ignorada; hotkey inválida não dispara; sem leitura → nada apertado e "barras não encontradas"; Tibia fora do primeiro plano → nada apertado e "Tibia fora de foco".
- [x] Loop do Healer com start/stop próprio, rodando junto ou sem o Cavebot, usando a fonte de captura compartilhada.
- [x] "Tibia em primeiro plano" = app em primeiro plano tem o PID do frame; o Healer nunca ativa o Tibia.
- [x] Aba "Healer": liga/desliga, HP % e Mana % ao vivo, status, lista de regras com adicionar, remover, checkbox de ativa e edição de todos os campos.
- [x] O Log registra cada hotkey apertada com a regra que a disparou e cada mudança de estado do Healer uma única vez.
- [x] O Healer abre sempre desligado.

## Comments

- 2026-10-24: Implementado na branch de integração `feature/healer`, commits 1edc4d6 (CureRule/HealerConfig, HealerDecision, loop do Healer, aba Healer); estado tipado, reinício seguro e foco na hora da tecla em e6015a7. Testes: `swift test` (54), `swift build` e `scripts/build-app.sh` passando. Validação no jogo fica para o ticket 06.
