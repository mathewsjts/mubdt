# 09: Aba Targeting e Calibração

**What to build:** a aba "Targeting" (seguindo o skill `mubdt-ui` e `docs/design/`): liga/desliga, status, Alvo e Harmonia ao vivo, lista de Regras de ataque editável (adicionar, remover, arrastar, ativa, campos), Canal ataque, tempos de ignorar, hotkey de loot, teclas de virar e "Últimas ações". O resumo da barra lateral e a barra de ferramentas mostram o Targeting como mostram o Healer. Na Calibração, overlay das leituras (entradas da Battle List, Alvo, Harmonia, Criaturas e corpos) e seleção manual da Battle List e da Harmonia. "Salvar diagnóstico" inclui as leituras do Targeting. Ver "App" em `../spec.md`.

**Blocked by:** 07 (loot), 08 (loop)

**Status:** resolved

- [x] Aba Targeting com todos os campos da configuração editáveis e salvos.
- [x] Regra que dispara pisca na lista, como no Healer.
- [x] Calibração mostra as leituras ao vivo e permite selecionar Battle List e Harmonia à mão.
- [x] Diagnóstico inclui as leituras do Targeting.

## Comments

**2026-10-24** — Resolvido no commit `4ac2de9` (branch `targeting/09-aba-targeting-e-calibracao`).

- Aba (`Sources/MUBDT/TargetingView.swift`), no molde do Healer: `ModuleHeader` com o HP do Alvo (`LiveMeter(label:value:color:)`, novo init), a Harmonia (`HarmonyDots`, novo componente) e o sqm do Alvo; avisos "Área do jogo não calibrada" (mesmo desligado, já que não liga sem ela), "Battle List não encontrada" e "Tibia fora de foco". À esquerda as Regras de ataque (arrastar, ativa, área, mínimo de Criaturas, sem campo para `alvo`, Mana mín., Harmonia mín. `—`/≥1…5, cooldown, hotkey; a que dispara pisca 1,5 s como no Healer) e, embaixo, os cards Loot (Quick Loot, raio, tentativas) e Teclas (Parar ataque e as 4 de virar). À direita, Tempos (cooldown do Canal ataque, ignorar sem dano após, ignorada por, intervalo) e Últimas ações. Abaixo de 1100 pt de largura o conteúdo rola. Todos os campos de `TargetingConfig` são editáveis, exceto as áreas manuais, que ficam na Calibração.
- `Module.targeting` (ícone `target`, `scope` já é "rastrear"), subtítulo "N regras · M ativas", ponto na barra lateral, linha no `LiveStatusPanel` (status, Alvo, Harmonia quando lida) e ponto no `CompactStatus`. O `TargetingToolbarToggle` provisório e o `HealerToolbarToggle` viraram um só `ModuleToolbarToggle`. O cabeçalho do painel passa o status para baixo do título quando não cabe (antes "Desligado" era cortado com a barra lateral estreita).
- "Últimas ações": `TargetingActivity` (MUBDTCore) guarda as ações de cada passo, a mais nova primeiro, até 50, numera a Regra de ataque pela posição na lista e lembra quando cada regra disparou. O app só registra passos com ações.
- Calibração: "Arrastar define" ganhou Battle List e Harmonia (em pixels da captura, em `targeting.battleListArea`/`harmonyArea`, "voltar ao automático" no inspetor e no ajuste fino). Os segmentos ficaram curtos ("Área do jogo", "HP", "Mana"): com 6 segmentos e os nomes longos a tela passava da janela. Overlay: Battle List com as entradas (Alvo em vermelho), Harmonia, Criaturas por sqm (Alvo em vermelho) e Corpos com loot (círculo tracejado). Inspetor com a seção Targeting. A leitura é `TargetingReadout.read` (MUBDTCore), fora da main thread, uma por vez (com "Ao vivo" lê o frame mais novo quando termina). `Targeting.onFrame` alimenta o "Ao vivo" como o Healer (`receiveLiveFrame`, compartilhado).
- "Salvar diagnóstico": `TargetingDiagnostics.lines` (entradas com HP, Alvo e retângulo, Harmonia, Área do jogo, Criaturas, corpos, origem auto/manual) e recortes `battle-list-com-margem-20px.png` e `harmonia-com-margem-20px.png`.
- Bug achado: `BattleListReader` derrubava o app (índice fora da imagem) quando a imagem acabava logo abaixo do nome de uma entrada, no topo da barra de HP. Teste novo com a faixa `harmonia-13.35.22`.
- Para screenshots: `-calibrationScreenshot <png>` abre a Calibração com uma captura salva (`CALIBRATION_SCREENSHOT=` no `screenshot.sh` do skill `mubdt-ui`, que também foi atualizado).
- Testes: 12 novos (`TargetingActivityTests`, `TargetingReadoutTests`, 1 em `BattleListReaderTests`); `swift test`: 136 passando; `swift build` sem warnings novos; `scripts/build-app.sh` ok. Screenshots da aba (com 4 regras de exemplo; os defaults do app foram salvos antes e restaurados depois) e da Calibração com a captura `14.04.45`, nos temas escuro e claro. Não testado no jogo: o pisca da regra, Últimas ações e o "Ao vivo" com o Targeting rodando (ticket 10).
