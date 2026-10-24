# 08: Loop do Targeting, Cavebot espera e ⌃⌥T

**What to build:** o Targeting roda num loop próprio (start/stop, `FrameReader.targeting`, intervalo configurável) com ou sem o Cavebot, localizando o personagem pelo minimapa quando o Cavebot não está rodando. O Cavebot consulta se o Targeting está ocupado: enquanto estiver, não clica e o tempo parado não conta para pular o waypoint. ⌃⌥T liga e desliga o Targeting de qualquer app. O Targeting abre sempre desligado e não liga sem a Área do jogo calibrada. Ver "Loop, Cavebot e entrada" em `../spec.md` e `docs/adr/0001-targeting-usa-chase-e-o-cavebot-espera.md`.

**Blocked by:** 06 (decisão: Alvo e Regras de ataque)

**Status:** resolved

- [x] Loop com start/stop, logs só quando mudam, cada ação no Log com o motivo.
- [x] Teste do Cavebot com "ocupado" falso: não clica e não pula waypoint enquanto ocupado; volta a andar quando livre.
- [x] Sem Área do jogo, ligar mostra o motivo e não inicia.
- [x] ⌃⌥T registrado como ⌃⌥H; ⌃⌥P não mexe no Targeting.
- [x] Nunca ativa o Tibia; teclas e cliques só com o Tibia em primeiro plano.

## Comments

- 2026-10-24 (notas do ticket 04 para o loop): ler a Battle List e a Harmonia na janela inteira custa ~0,1 s em release; o loop deve guardar a `area` devolvida e repassá-la no frame seguinte, como o Healer faz com as barras. Uma área repassada que não contém mais o título (janela movida) é lida como seleção manual e devolve lista vazia, não `nil`: o loop precisa distinguir isso (por exemplo, sem título na área em cache → procurar de novo na janela inteira) para não concluir "sem Criaturas" e soltar o Cavebot no meio de uma luta. `BattleListEntry.hp` é fração 0…1.
- 2026-10-24 (notas do ticket 05 para o loop): `CreatureReader`/`CorpseReader` recebem a Área do jogo em pixels da captura; `BotConfig.gameRect` está em pontos, converter com `CapturedFrame.pixelRect(_:)`. Todos os leitores do Targeting juntos custam ~0,1 s em release.

**2026-10-24** — Resolvido nos commits `c6c780e` e `71ea260` (branch `targeting/08-loop-cavebot-espera`, com o `feature/targeting` do ticket 07 mesclado).

- Loop (`Sources/MUBDTCore/Targeting.swift`), no molde do `Healer`: `Targeting(frames:keyboard:mouse:frontmostPID:)`, `update(config:)`, `update(map: MapStore?, cavebot: Cavebot?)`, `start() throws`, `stop()`, `isRunning`, `isBusy`, `onStatus: TargetingStatus`, `onLog`. Lê com `FrameReader.targeting` a cada `targeting.interval`; gerações como o Healer (um restart reporta como run nova). Estado no Log uma vez por mudança ("Targeting: Escolhendo Alvo"), cada `TargetingAction.summary` sempre; "Targeting ligado"/"Targeting desligado"; erro de captura uma vez.
- `start()` sem `gameRect` lança `TargetingError.noGameArea` ("Calibre a Área do jogo para ligar o Targeting") e não inicia; o app mostra no Log, módulo Targeting, em vermelho.
- Entrada: teclas e cliques com a condição de foco checada na hora do evento (pid do frame vs app em primeiro plano), pelo `InputSequencer`. `Input.click` ganhou `if:` e devolve `Bool`. O mouse da decisão recebe pixels da captura; o loop converte com `screenPoint(forPixel:)` e usa `restoreCursor` da configuração. O Targeting não tem nenhuma dependência de `Input.activate`.
- Leitura: `gameRect` → `pixelRect(forPoints:)` para Criaturas, corpos e `TargetingReading.gameArea` (ticket 07). Battle List, Harmonia e barras (Mana) guardam a área da leitura anterior; a Battle List em cache só vale se o título ainda está no topo dela (`BattleListReader.hasHeader(image:atTopOf:)`, interno), senão procura de novo na janela inteira. Busca na janela inteira que não acha nada (Battle List fechada, sem Harmonia num Knight, sem barras) é repetida no máximo 1 vez por segundo. Áreas manuais (`battleListArea`, `harmonyArea`, `vitalsAreas`) têm prioridade.
- Posição: com o Cavebot rodando (andando ou rastreando), usa `Cavebot.currentPosition` (novo); senão localiza sozinho pelo minimapa com a mesma calibração. A localização saiu do Cavebot para `MinimapTracker` (interno, `Sources/MUBDTCore/MinimapTracker.swift`), usado pelos dois. `floor` = `MapStore.cached(z)`.
- Cavebot: `init(store:frames:mouse:targetingBusy:)`. Ocupado → depois de checar se chegou ao waypoint, não clica nem usa, zera `lastMove`/`waypointStarted` e `lastClickTarget` (clica de novo assim que livre), mensagem "Esperando o Targeting". Os cliques do Cavebot passam pelo `mouse` injetado.
- App (mínimo): `AppState.targeting`, `targetingStatus`, `targetingOn`, `startTargeting()/stopTargeting()/toggleTargeting()` em `Sources/MUBDT/AppState+Targeting.swift`; `LogModule.targeting` (cor `warnText`); ⌃⌥T registrado como ⌃⌥H (⌃⌥P só mexe no Cavebot); `TargetingToolbarToggle` provisório na barra de ferramentas, ao lado do Healer. `rebuildStore()` recria o Cavebot com `targetingBusy` e chama `targeting.update(map:cavebot:)`.
- Testes: `Tests/MUBDTCoreTests/TargetingLoopTests.swift` (sem Área do jogo não liga; clica na entrada no ponto certo da tela e loga o estado uma vez; fora de foco não clica e continua ocupado; foco perdido na hora do clique pula o clique; Battle List movida é achada de novo, sem "Sem Criaturas") e `CavebotWaitTests.swift` (mundo sintético de pasta de minimapa do cliente: ocupado não clica nem pula waypoint com `stuckTimeout` 0,3 s; livre, clica para o mesmo waypoint). `swift test`: 124 passando; `swift build` e `scripts/build-app.sh` ok.
- Para o ticket 09: trocar o `TargetingToolbarToggle` provisório pela versão final (e o resumo da barra lateral) e criar `Module.targeting`; `targetingStatus` já tem `state`, `alvo`, `harmony` e `actions` ao vivo (as ações ficam só no Log; "Últimas ações" precisa guardá-las em `receive` como o Healer faz com `healerActions`). Não há `onFrame` no Targeting ainda: para a Calibração ao vivo, adicionar como no Healer. O Targeting não fica ocupado sem ler a Battle List (fechada ou Tibia minimizado), então o Cavebot anda.
- Para o ticket 10 (no jogo): a localização própria do Targeting (sem Cavebot) e o custo por passo em release não têm teste automatizado.
