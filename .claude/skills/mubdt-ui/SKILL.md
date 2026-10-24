---
name: mubdt-ui
description: Interface do MUBDT em SwiftUI e seu design system. Use ao criar ou mudar uma tela, um módulo novo, um componente ou o visual de qualquer coisa em Sources/MUBDT.
---

# Interface do MUBDT

A fonte da verdade da interface é o código: `Sources/MUBDT/DesignSystem/` (tokens e componentes) e as telas que já existem. O design original veio do Claude Design (ver `docs/design/README.md`), mas ele é só histórico: toda mudança evolui o código e esta skill, nunca o canvas.

## Passos

1. **Ache o modelo.** Leia `DesignSystem/Tokens.swift` e a tela mais parecida com o que vai fazer (módulo com liga/desliga → `HealerView.swift`; lista + editor → `CavebotView.swift`; ferramenta com inspetor → `CalibrationView.swift`). Termina quando cada parte da tela nova tem um componente ou um padrão existente que a cobre, ou quando você sabe qual peça falta.
2. **Monte com o que existe.** Use controles nativos do SwiftUI e os componentes da tabela abaixo, com os tokens. Uma peça visual que aparece em duas telas ou mais vira componente em `DesignSystem/`: um arquivo por componente, comentário de doc com um exemplo do texto que ele mostra ("● Andando"), estados como parâmetros.
3. **Escreva os textos** em português do Brasil, com os termos do `GLOSSARY.md` e os formatos de `Format` (seção Texto).
4. **Verifique na tela de verdade.** `swift build` sem warnings novos, `swift test`, `./scripts/build-app.sh`, depois um screenshot de cada tela tocada, no escuro e no claro:
   ```sh
   .claude/skills/mubdt-ui/scripts/screenshot.sh healer /tmp/healer.png        # tema do sistema
   .claude/skills/mubdt-ui/scripts/screenshot.sh healer /tmp/healer-l.png light
   ```
   Telas: `cavebot`, `healer`, `targeting`, `calibration`, `log`. Para ver os overlays da Calibração sobre uma captura salva, passe `CALIBRATION_SCREENSHOT=/caminho/da/captura.png`. Abra as imagens e compare com a tela modelo. Termina quando, nos dois temas, a barra lateral, o aviso de permissões (se houver), o cabeçalho e o conteúdo aparecem inteiros, sem texto cortado ou quebrado letra a letra.

## Módulo novo

Um módulo novo (Targeting, Alarmes, Loot) entra como mais uma linha da barra lateral; nenhuma outra tela muda.

1. Um `case` em `Module` (`Module.swift`) com `title`, `symbol` (SF Symbol) e `group` (`.modules` age no jogo; `.tools` apoia).
2. A tela `<Nome>View.swift`, no padrão "módulo de regras" do `HealerView`:
   - `ModuleHeader` no topo (ícone, título, `StatusCapsule`, medidores se o módulo lê HP/Mana, `Toggle` com o atalho na legenda);
   - `InlineNotice` logo abaixo, só enquanto o módulo não pode agir;
   - conteúdo com padding `DS.Space.module`: à esquerda a lista principal (`SectionHeader` + `List` com `.onMove` dentro de `.card(padded: false)`); à direita uma coluna de 300 pt com cards menores (`.card()`), que cai para baixo da lista quando o conteúdo fica estreito.
3. O `case` em `ContentView.screen` e em `AppState.subtitle(of:)`.
4. Se o módulo tem liga/desliga global: o estado em `AppState.status(of:)` (dá o ponto na barra lateral), um `ModuleToolbarToggle` na toolbar, uma linha no `LiveStatusPanel` e o atalho em `AppState.installHotkey`.
5. Um `case` em `LogModule` com sua cor; os logs do módulo passam `module:` em `AppState.log`. O filtro do Log ganha o segmento sozinho.

## Componentes

| Componente | Para quê |
|---|---|
| `StatusCapsule(status:)` | Estado de um módulo: "● Andando". `ModuleStatus` = texto + `Tone`. |
| `StatusDot(tone:)` | Só o ponto: fim da linha da barra lateral, status compacto. |
| `CurrentCapsule()` | "ATUAL" na linha do waypoint atual; fica branca na linha selecionada. |
| `LiveMeter` / `VitalsMeters` | HP e Mana ao vivo; `.compact` (6 pt) no painel, `.large` (10 pt) no cabeçalho, com `MeterMark` para os limites das regras. Cinza quando a leitura é antiga. `LiveMeter(label:value:color:)` serve para outro percentual (HP do Alvo). |
| `HarmonyDots(value:)` | Harmonia do Monk: "●●●○○ 3/5", "—" sem leitura. |
| `HarmonyRow(value:size:)` | Rótulo "Harmonia" + `HarmonyDots`: grande no cabeçalho, alinhado aos `LiveMeter`; compacto no painel. |
| `ModuleToolbarToggle` | Liga/desliga de um módulo na toolbar, com o atalho na ajuda. |
| `InlineNotice(tone:symbol:title:message:)` | Aviso no fluxo da tela, com botões de ação opcionais. Título diz o que houve; mensagem, o efeito e o que fazer. |
| `ModuleHeader` | Topo de um módulo. |
| `SectionHeader(title:subtitle:)` | Título de seção com descrição e uma ação à direita. |
| `.card(padded:)` | Superfície de lista ou cartão sobre o fundo da janela. |
| `.floatingPanel(padding:)` | Painel de material sobre o mapa. |
| `.groupLabelStyle()` | Rótulo pequeno de grupo ("Waypoints"). |
| `CodeChip(text:)` | Hotkey ou código curto ao lado de um rótulo. |
| `HotkeyField(hotkey:)` | Campo de hotkey, vermelho quando `Input.parseHotkey` não aceita. |
| `RulesCard` | Lista de regras de um módulo (Regras de cura, Regras de ataque): título, "Adicionar regra", cabeçalho de colunas (`RuleColumn`), linhas que se arrastam (`RuleRow`: prioridade, ativa, campos da regra, `RuleStateLabel` "● Disparou"/"Hotkey inválida") e o aviso do Chat Off. A regra conforma a `HotkeyRule`; os campos próprios vêm de um `@ViewBuilder`. |
| `NumberRow` | "Cooldown Ataque [2,0] s ⇅": número digitado ou no stepper, preso à faixa; `unitWidth` alinha unidades diferentes. |
| `PercentField` | "[25] %" de uma regra; a versão opcional (Mana mínima) mostra "—" vazia. |
| `RecentActionsCard` / `RecentActionRow` | "Últimas ações": hora, o que foi feito, a hotkey (`CodeChip`) e um detalhe curto. |

## Tokens

- **Cores**: cor do sistema primeiro (`.green`, `.secondary`, `Color(nsColor: .controlBackgroundColor)`). Estado sempre por `Tone` (`.neutral`, `.active`, `.attention`, `.failure`, `.notice`), que dá ponto, texto e fundo coerentes. Cor de coisa do jogo vem do tipo: `WaypointKind.color`/`.nsColor`, `VitalsBar.color`/`.meterColor`; a Harmonia e o anel do Corpo com loot são `DS.Palette.harmony` e `.corpseRing`. Cor nova vai para `DS.Palette` como `Color(light:dark:)` e é usada pelo nome.
- **Espaçamento** `DS.Space`: `tight` 4 (ícone↔texto), `control` 8 (entre controles), `card` 12 (dentro de cartões), `content` 16 (conteúdo, inspetor), `module` 24 (margem dos módulos).
- **Raios** `DS.Radius`: `control` 6, `card` 8, `panel` 10; cápsulas com `Capsule()`.
- **Tipografia** (só estilos do sistema): título do módulo `.title.bold()`; seção `.title3.bold()`; cartão e inspetor `.headline`; texto `.body`; ajuda `.callout` + `.secondary`; rótulo de grupo `.subheadline.weight(.semibold)`; cápsula e legenda `.caption`; números ao vivo, coordenadas, hotkeys e Log `.monospaced()` ou `.monospacedDigit()`.
- **Ícones**: só SF Symbols. Os do app: Cavebot `map`, Healer `cross.case.fill`, Targeting `target`, Calibração `viewfinder`, Log `list.bullet.rectangle`, iniciar `play.fill`, rastrear `scope`, parar `stop.fill`, posição `location.fill`, hotkey `keyboard`, falha `exclamationmark.circle.fill`, aviso `exclamationmark.triangle.fill`, fora de foco `pause.circle.fill`, remover `trash`, arrastar `line.3.horizontal`.
- **Larguras** (mín/ideal/máx): barra lateral 200/220/260; lista de waypoints 240/300/380; mapa ≥ 360; inspetor do Cavebot 240/280/340; inspetor da Calibração 280/320/380. Janela mínima 860; abaixo de 1100 a barra lateral se esconde e o `CompactStatus` vai para a toolbar.

## Texto

- Curto e direto, de jogador para jogador. Status diz o que está acontecendo ("Andando", "Tibia fora de foco"); botões são verbos ("Iniciar cavebot", "Limpar"); avisos dizem o efeito e o que fazer. Vermelho só quando o bot não consegue agir.
- Termos fixos do `GLOSSARY.md`: HP, Mana, Cavebot, Healer, Regra de cura, Canal (Cura/Poção/Ataque), Hotkey, Waypoint, sqm, andar.
- Números por `Format`: `percent` ("78%", "—" sem leitura), `seconds` ("1,0 s"), `milliseconds` ("200 ms"), `time` ("00:42:18"), `count` ("1 regra", "5 regras"); coordenadas por `Position.description` ("32584, 32472, 7").

## Armadilhas

- **Texto longo quebra sozinho.** Deixe `Text` sem `.fixedSize(horizontal: false, vertical: true)`: medido estreito pela NavigationSplitView, ele pede uma altura enorme e o conteúdo da janela inteira, barra lateral junto, sai da tela.
- **Botão em estado ativo** ("Andando" no lugar de "Iniciar cavebot"): `.buttonStyle(.bordered)` + `.tint(.accentColor)` + `.allowsHitTesting(false)`, que mantém a cor (`.disabled` deixaria cinza).
- **Picker segmentado** com `.fixedSize()`: cada segmento fica com a largura do mais largo. Com rótulos longos a tela passa da janela e empurra a barra lateral e o inspetor para fora; use rótulos curtos (ver `CalibrationView.Target.segment`).
- **Toolbar**: vários botões de um grupo ficam numa `HStack` dentro de uma `View` própria (`CavebotControls`); estilos diferentes por estado vão em ramos `if`/`else`.
- **Cor própria numa linha de `List` selecionável**: leia `@Environment(\.backgroundProminence)` e troque para branco quando for `.increased` (ver `CurrentCapsule`).
- **O mapa é uma `NSView`** (`MapCanvasView`), desenhada com `CGContext`: use `WaypointKind.nsColor` e `NSColor` do sistema lá dentro; os painéis por cima são SwiftUI (`MapPanel`).
- **Abra sempre o `build/MUBDT.app`**, não `swift run`: as permissões ficam ligadas ao app. Com a assinatura ad-hoc, o aviso de permissões aparece no topo de todas as telas nos screenshots; isso é esperado.
