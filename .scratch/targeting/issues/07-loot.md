# 07: Decisão: loot

**What to build:** o passo de decisão aperta a hotkey de Quick Loot quando o Alvo morre (some da Battle List com HP baixo), mas não quando sai da tela com HP alto. Terminada a luta, vai aos Corpos com loot até o raio configurado, do mais perto ao mais longe: aperta Quick Loot se adjacente, senão clica no sqm do corpo para andar e aperta ao chegar; desiste do corpo depois das tentativas configuradas. Enquanto há corpo pendente, o Targeting está ocupado. Ver "Decisão do Targeting → Morte / Loot depois da luta" em `../spec.md`.

**Blocked by:** 06 (decisão: Alvo e Regras de ataque)

**Status:** resolved

- [x] Testes: Quick Loot na morte; nada quando o Alvo sai da tela com HP alto.
- [x] Testes: corpo adjacente → só a tecla; corpo a 3 sqm → clique para andar, depois a tecla.
- [x] Testes: desiste depois das tentativas; corpo fora do raio ignorado.
- [x] Testes: ocupado enquanto há corpo pendente; livre depois.

## Comments

**2026-10-24** — Resolvido no commit `fd1b5ac` (branch `targeting/07-loot`).

- Mudanças de API (o loop do ticket 08 e a aba do 09 precisam saber):
  - `TargetingReading` ganhou `gameArea: CGRect?` (Área do jogo, 15×11 sqm, em **pixels da captura**, a mesma passada ao `CreatureReader`/`CorpseReader`), entre `corpses` e `harmony` no `init` (com padrão `nil`). Sem ela, só corpos adjacentes são saqueados (não há sqm para clicar). O loop deve preencher `corpses` com `CorpseReader.read(...)` e `gameArea` com a mesma área.
  - O clique para andar até um corpo vai pelo mesmo `mouse` injetado, no centro do sqm em pixels da captura (`GameGrid.center(of:)`, novo, em `CreatureReader.swift`); o loop converte como já faz para a Battle List.
  - `TargetingStatus.State.looting` ("Pegando loot"): sem Alvo nem Criatura atacável, com Corpo com loot pendente; `busy` é true.
  - `TargetingAction`: `quickLoot(corpse: SqmOffset?)` (nil = apertou porque o Alvo morreu), `walkedToCorpse(SqmOffset)`, `gaveUpCorpse(SqmOffset)`, com `summary` para o Log.
  - `busy` agora também é true com corpo pendente, inclusive fora de foco.
- Decisões tomadas aqui:
  - **Morte**: o Alvo de uma luta acompanhada (não ignorado) some sem Alvo marcado e o último HP lido é ≤ 50% (`deathHp`) → Quick Loot uma vez. Um golpe forte tira muito do HP de uma Criatura fraca entre duas leituras, e uma Quick Loot sem nada em volta não custa nada; quem sai da tela com HP alto não aperta. O aperto acontece mesmo com outras Criaturas na Battle List (saqueia o corpo adjacente no meio da luta), antes de clicar na próxima.
  - **Loot depois da luta** só quando não há Alvo nem entrada atacável (Battle List vazia ou toda ignorada). Corpo pendente = dentro do raio (Chebyshev), não desistido e adjacente ou clicável.
  - **Tentativas**: contadas por corpo e separadas por tipo: apertos de Quick Loot adjacente e cliques para andar, cada um até `corpseAttempts`. Assim um andar demorado não gasta as tentativas da tecla. Entre dois apertos espera 1 s (`lootWait`) para o anel sumir; entre dois cliques para andar, também 1 s (o personagem anda). O aperto ao chegar não espera o clique.
  - Corpos são identificados pelo sqm do mapa quando há posição; sem posição, pelo sqm da tela (que muda enquanto o personagem anda: o contador de cliques recomeça, mas a espera entre cliques é global, então não há spam; preso sem andar, o sqm não muda e o corpo é desistido).
  - **Desistência** dura até a próxima morte: um novo corpo pode cair num sqm desistido, então uma morte zera tentativas e desistências.
- Testes: 10 novos em `Tests/MUBDTCoreTests/TargetingTests.swift` (seção `Loot`): morte com HP baixo e uma só vez; saída da tela com HP alto; corpo adjacente; corpo a 3 sqm (clique em (1150, 600) e tecla ao chegar); fora do raio; desiste pela tecla (e vai ao próximo no mesmo passo); desiste pelos cliques; ocupado com corpo pendente (também fora de foco) e livre depois; nova morte esquece desistências; corpos esperam enquanto há Criatura para atacar.
- `swift build` ok; `swift test`: 118 testes passando.
