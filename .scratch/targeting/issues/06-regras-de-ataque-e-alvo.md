# 06: Decisão: Alvo, Criaturas ignoradas e Regras de ataque

**What to build:** o passo de decisão do Targeting, puro e testável como o `HealerDecision`, com teclado, mouse e relógio injetados. Escolhe o Alvo pela ordem da Battle List sem trocar no meio, pula entradas sem caminho no mapa, ignora o Alvo que não perde HP em 10 s (lembrado pelo sqm ±1 por 60 s), lança a primeira Regra de ataque que casa respeitando o Canal ataque e o cooldown próprio, e vira o personagem para o maior cone antes de uma Regra direcional. Devolve o status e se o Targeting está ocupado. Inclui o tipo Regra de ataque e a configuração do Targeting em `BotConfig`. Ver "Configuração", "Regra de ataque" e "Decisão do Targeting" em `../spec.md`.

**Blocked by:** 03 (Harmonia), 04 (Battle List), 05 (Criaturas e corpos)

**Status:** resolved

- [x] Configuração do Targeting salva em `BotConfig`; configurações antigas abrem.
- [x] Testes: ordem da Battle List; não troca de Alvo; pula entrada sem caminho; ignora depois do tempo sem dano e volta a considerar depois do tempo ignorada; sem posição, pula o A*.
- [x] Testes: prioridade das regras; mínimo por área (alvo, ao redor, direcional); Mana e Harmonia mínimas; cooldown próprio e do Canal ataque.
- [x] Testes: virada para o maior cone, empate para o Alvo, só antes de regra direcional.
- [x] Testes: fora de foco não faz nada; sem Battle List → "Battle List não encontrada" e não ocupado.

## Comments

**2026-10-24** — Resolvido no commit `0dea264` (branch `targeting/06-regras-de-ataque`).

- Configuração (`Sources/MUBDTCore/AttackRule.swift`): `BotConfig.targeting: TargetingConfig` com `rules: [AttackRule]`, `attackCooldown` (2 s), `noDamageTimeout` (10 s), `ignoredDuration` (60 s), `quickLootHotkey` ("r"), `stopAttackHotkey` ("esc", novo, ver abaixo), `turnKeys: TurnKeys` (shift+w/d/s/a), `corpseRadius` (4), `corpseAttempts` (3), `interval` (0,2 s), `battleListArea`/`harmonyArea` (opcionais, pixels da captura) e `moveRules` como o Healer. Tudo com decodificação tolerante; configurações sem `targeting` abrem com os padrões.
- `AttackRule`: `id`, `enabled`, `hotkey`, `area: AttackArea` (`alvo`, `aoRedor`, `direcional`), `minCreatures` (1), `minMana` (% opcional), `minHarmony` (opcional), `cooldown` (2 s), `summary` e `hasValidHotkey`. `TurnDirection` (`north/east/south/west`, rótulos em português).
- Passo (`Sources/MUBDTCore/TargetingDecision.swift`): `TargetingDecision(keyboard:mouse:clock:)`, `step(reading: TargetingReading, tibiaFocused:config:) -> TargetingStatus`. O mouse recebe o ponto em **pixels da captura** (o espaço do `BattleListEntry.rect`); o loop (ticket 08) converte com `CapturedFrame.screenPoint(forPixel:)`. `TargetingReading` tem `battleList`, `creatures`, `corpses` (já presente para o ticket 07), `harmony`, `mana` (0…1), `position` e `floor: FloorMap?` (para o A*; o loop passa `MapStore.cached(z)`). `TargetingStatus` tem `state` (`attacking` "Atacando", `choosing` "Escolhendo Alvo", `noCreatures` "Sem Criaturas", `allIgnored` "Todas as Criaturas ignoradas", `outOfFocus`, `battleListNotFound`, `off`), `busy`, `alvo`, `alvoSqm`, `harmony` e `actions: [TargetingAction]` (`attacked(row:)`, `ignored(sqm:reason:)`, `stoppedAttack`, `turned(_:creatures:)`, `cast(_:creatures:)`, cada uma com `summary` para o Log). `lastAlvoHp` guarda o último HP do Alvo depois que ele some da Battle List (para a morte → Quick Loot do ticket 07).
- Decisões tomadas aqui:
  - Depois de clicar numa entrada, o passo espera 1 s pelo marcador antes de clicar de novo: um segundo clique no Alvo desliga o ataque no Tibia.
  - A Battle List não tem posições: uma entrada só é ligada a um sqm quando vira o Alvo. O A* roda uma vez por luta, assim que o sqm do Alvo e a posição são conhecidos; sem caminho, o Alvo é ignorado na hora. Antes do clique, uma entrada é pulada só pela linha (linhas já vistas como ignoradas), e as linhas são esquecidas quando a Battle List muda de tamanho ou um sqm ignorado expira. Consequência: quando a lista muda, uma Criatura ignorada no topo pode ser clicada de novo e é largada logo que o marcador aparece no sqm ignorado (um clique e um passo de Chase perdidos).
  - Ignorar o Alvo clica na próxima entrada; sem nenhuma, aperta `stopAttackHotkey` (Esc) para o Chase não seguir uma Criatura ignorada, e o Targeting fica livre ("Todas as Criaturas ignoradas"). Este campo não estava na spec.
  - Queda de HP de 1 ponto ou mais reinicia o tempo sem dano (menos é ruído da leitura).
  - Fora de foco o passo não mexe em nada (nem nos relógios); `busy` reflete a leitura (há entrada não ignorada).
  - Virada: a Regra direcional casa pelo maior cone; se o passo anterior não virou para esse lado, aperta a tecla de virar e lança no passo seguinte (sem gastar o Canal ataque). Mana e Harmonia sem leitura não casam regras que exigem mínimo.
- `swift build` ok; `swift test`: 108 testes passando (30 novos em `Tests/MUBDTCoreTests/TargetingTests.swift`).
