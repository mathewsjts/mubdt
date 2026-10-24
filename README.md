# MUBDT (macOS)

Cavebot para o cliente oficial do Tibia no Mac. Lê o minimapa por captura de tela (ScreenCaptureKit), descobre a posição do personagem comparando o minimapa com o mapa do mundo e anda clicando no minimapa. Os waypoints são marcados num mapa dentro do próprio app, no estilo do [tibiamaps.io](https://tibiamaps.io/map).

> Usar bots viola as regras da CipSoft e pode dar ban. Use por sua conta e risco, de preferência em servidores que permitem bots.

## Estado atual

- **Validado no jogo**: leitura do minimapa (Retina, com zoom e com ícones), localização do personagem, caminhada por cliques no minimapa entre waypoints "Andar" no mesmo andar, loop do script e atalho ⌃⌥P.
- **Ainda não validado no jogo**: mudança de andar ("Escada / buraco") e waypoints de ação ("Usar (ladder)", "Hotkey + clique" para corda e pá).

## Como funciona

1. **Captura**: a cada 200 ms o app captura a janela do Tibia (`com.tibia.client`), mesmo quando outra janela está por cima.
2. **Leitura do minimapa**: o recorte do minimapa é reduzido a 1 cor de paleta por sqm. O tamanho do sqm em pixels é detectado sozinho, inclusive fracionário e com as bordas suavizadas que o cliente desenha no Retina com zoom. Sqm cobertos por ícones de marcação viram "desconhecidos" e são ignorados. O personagem é a cruz branca; se um ícone a cobrir, vale o centro do minimapa.
3. **Localização**: a grade é comparada com o mapa do andar. Primeiro procura perto da última posição (±12 sqm) e nos andares vizinhos (escadas). Se não achar, procura no mundo inteiro (~50 ms por andar).
4. **Caminhada**: um A* nos dados de walkability do mapa escolhe o ponto mais distante da rota que ainda aparece no minimapa, e o bot clica nele.

Mapas: por padrão vêm do [tibia-map-data](https://github.com/tibiamaps/tibia-map-data) (o mesmo mapa completo do tibiamaps.io), baixados uma vez e guardados em `~/Library/Application Support/MUBDT/maps`. Também dá para usar a pasta de minimapa do seu próprio cliente, o que serve para servidores OT.

## Build

Requer macOS 14+ e Xcode / Swift 6.

```sh
make build      # gera build/MUBDT.app (./scripts/build-app.sh)
make open       # abre build/MUBDT.app
make refresh    # fecha o app se estiver aberto, gera e abre de novo
```

O macOS liga as permissões à assinatura do app. Com assinatura ad-hoc, cada rebuild invalidaria as permissões: o botão continuaria ligado em Ajustes, mas sem valer mais. Por isso o script assina com um certificado autoassinado “MUBDT Dev”, guardado num keychain próprio (`~/Library/Keychains/mubdt-signing.keychain-db`) criado no primeiro build. Com ele as permissões sobrevivem aos rebuilds. Para usar outra identidade, defina `SIGN_IDENTITY` (`-` para ad-hoc).

Quando a assinatura muda (primeiro build, keychain apagado, outra `SIGN_IDENTITY`), o script zera as permissões antigas com `tccutil reset`. Basta concedê-las de novo ao abrir o app.

Permissões em **Ajustes do Sistema → Privacidade e Segurança**:
- **Gravação de Tela**: para ler o minimapa.
- **Acessibilidade**: para clicar e apertar teclas.

## Uso

A barra lateral lista os módulos (**Cavebot**, **Healer**) e as ferramentas (**Calibração**, **Log**). Os botões do Cavebot e o liga/desliga do Healer ficam na barra de ferramentas, e o painel no pé da barra lateral mostra o estado dos dois (posição, HP, Mana) em qualquer tela. Com a janela estreita (meia tela), a barra lateral se esconde e esse resumo vai para a barra de ferramentas.

1. **Calibração**:
   - Abra o Tibia e clique em **Capturar janela do Tibia**.
   - Arraste um retângulo aproximado sobre o minimapa. A seleção se encaixa sozinha nas bordas do mapa. O inspetor à direita mostra o que foi lido ao lado do mapa na posição encontrada; os dois têm que ficar iguais. Em **Ajuste fino** dá para corrigir a área escolhida em "Arrastar define".
   - Para waypoints de ação (ladder, corda, pá), escolha *Área do jogo* e selecione a área do jogo (15×11 sqm).
   - Confira o **Botão de "usar"** nas configurações. O padrão é o botão direito, que corresponde aos *Classic Controls* do Tibia. Com outro esquema de controles, troque essa opção, senão o waypoint "Usar (ladder)" não funciona.
   - Não use um zoom do minimapa em que um sqm fique menor que 1 pixel.
   - Em **Barras** aparecem o HP % e o Mana % lidos, e as barras encontradas ficam marcadas sobre a captura (HP em vermelho, Mana em roxo). Com **Ao vivo** ligado, acompanham os frames do bot.
   - **Abrir screenshot…** permite testar com os screenshots salvos pelo cliente, sem o jogo aberto.
   - **Salvar diagnóstico** grava a captura, o recorte do minimapa, a leitura, as permissões e o log em `~/Library/Application Support/MUBDT/diagnostics/`.
2. **Waypoints** (módulo *Cavebot*: lista de waypoints, mapa e inspetor do waypoint selecionado):
   - Clique no mapa para adicionar um waypoint do tipo escolhido em "Clique no mapa adiciona". O **+** embaixo da lista adiciona um na posição do personagem.
   - Arraste um waypoint para movê-lo. Botão direito abre o menu (mudar tipo, remover, "estou aqui", copiar coordenadas).
   - Arrastar no vazio move o mapa. A roda do mouse ou a pinça dão zoom. `,` e `.` (ou os botões) trocam de andar.
   - O campo "Ir para" aceita `32416,32150,7` ou um link `https://tibiamaps.io/map#32416,32150,7:1`.
3. **Rodar**:
   - **Só rastrear** mostra a posição no mapa sem clicar. Use para conferir a calibração.
   - **Iniciar cavebot** anda pelos waypoints, começando pelo waypoint selecionado ou pelo mais próximo.
   - **⌃⌥P**, de qualquer app (inclusive com o Tibia em foco): com o bot rodando, em qualquer modo, ele **para**; parado, ele **inicia** o cavebot. O atalho não precisa de permissão e o Tibia não recebe a tecla. Cada acionamento aparece no *Log*.
   - **⌃⌥A** liga Healer, Targeting e Cavebot de uma vez (só os que estiverem desligados; "Só rastrear" vira "Iniciar cavebot"). Com os três ligados, desliga os três.

4. **Healer**:
   - Cadastre as **Regras de cura**: HP ou Mana abaixo de um percentual, opcionalmente com um mínimo de Mana, a hotkey que você configurou na action bar do Tibia e o Canal (cura ou poção).
   - Em cada leitura (a cada 100 ms), cada Canal dispara no máximo a primeira regra ativa que casa, na ordem da lista, respeitando o cooldown do Canal (1 s). Uma cura e uma poção podem sair juntas; uma poção de HP acima na lista bloqueia a poção de mana na mesma leitura.
   - O liga/desliga (no cabeçalho do Healer, na barra de ferramentas ou **⌃⌥H**) funciona com ou sem o Cavebot e usa a mesma captura. O Healer sempre abre desligado.
   - Só aperta teclas com o Tibia em primeiro plano ("Tibia fora de foco") e nunca traz o Tibia para frente. Não aperta nada quando não lê as barras ("barras não encontradas").
   - **Últimas ações** e o Log mostram cada hotkey apertada com a regra que a disparou; a regra pisca na lista quando dispara.
   - Ainda não validado no jogo.

> **O bot usa o mouse de verdade.** Durante o cavebot ele traz o Tibia para frente e move o cursor a cada clique (e devolve o cursor depois, se a opção estiver ligada). Enquanto ele anda, você não consegue usar o Mac normalmente. Deixe a janela do MUBDT longe do minimapa e da área do jogo, senão os cliques caem nela.

### Tipos de waypoint

| Tipo | Comportamento |
|---|---|
| Andar | Chega a até N sqm do ponto (raio configurável). |
| Parar no tile | Chega ao sqm exato. |
| Escada / buraco | Fica em cima da escada, rampa ou buraco. Conta como alcançado quando o andar muda. |
| Usar (ladder) | Chega ao lado e usa o sqm na tela do jogo (botão direito por padrão). |
| Hotkey + clique | Aperta a hotkey (ex.: `F5`, `ctrl+r`) e clica no sqm. Serve para corda e pá. |

Se o personagem acabar num andar diferente do esperado, o bot repete a mudança de andar anterior ou pula para o próximo waypoint daquele andar. Se ficar parado por muito tempo (20 s por padrão), pula o waypoint.

Os scripts são JSON e ficam em `~/Library/Application Support/MUBDT/scripts`.

## Estrutura

```
Sources/MUBDTCore/      lógica sem UI
  MapStore.swift          mapas por andar (tibiamaps ou minimapa do cliente)
  MinimapReader.swift     captura → grade de sqm, detecção de escala e da cruz
  VitalsReader.swift      captura → HP % e Mana %, detecção das barras
  HarmonyReader.swift     captura → Harmonia (0 a 5), detecção da fileira de pontos
  Localizer.swift         casamento grade × mapa (local e global)
  Pathfinder.swift        A* sobre os custos de caminhada
  Capture.swift           ScreenCaptureKit
  FrameSource.swift       captura compartilhada entre Cavebot, Healer e Calibração
  Input.swift             cliques e teclas (CGEvent), em sequência entre os módulos
  Cavebot.swift           loop principal
  Healer.swift            loop do Healer (captura → leitura das barras → hotkeys)
  HealerDecision.swift    passo de decisão do Healer, por Canal
  CureRule.swift          Regras de cura e configurações do Healer
Sources/MUBDT/          app SwiftUI: uma tela por módulo (Cavebot, Healer, Calibração, Log)
  DesignSystem/           tokens e componentes da interface (ver docs/design/)
Sources/mubdt-cli/      ferramenta de teste offline
```

### CLI de teste

Testa a leitura num screenshot (por exemplo, o `window.png` de um diagnóstico) sem abrir o app:

```sh
swift build -c release --product mubdt-cli
.build/release/mubdt-cli locate screenshot.png <x> <y> <largura> <altura>   # área do minimapa em pixels
.build/release/mubdt-cli path 32369,32241,7 32416,32150,7
.build/release/mubdt-cli vitals screenshot.png                             # HP % e Mana %
.build/release/mubdt-cli targeting screenshot.png                          # Battle List, Harmonia, Criaturas e corpos
```

Opções do `locate`:
- `--snap`: encaixa a área nas bordas do minimapa, como na calibração.
- `--floor <z>`: procura só nesse andar.
- `--client`: usa o minimapa do seu cliente em vez do tibiamaps.

O `vitals` encontra sozinho as barras de HP e Mana no topo da janela e imprime os percentuais e as áreas das barras em pixels (`x, y, largura, altura`). Para testar áreas escolhidas à mão, passe as do HP e depois as da Mana: `vitals screenshot.png <x> <y> <w> <h> <x> <y> <w> <h>`.

O `targeting` imprime o que o Targeting lê no screenshot, nas mesmas linhas que o "Salvar diagnóstico" do app:
- a Battle List: as entradas de cima para baixo, com o HP %, qual é o Alvo e o retângulo clicável de cada uma;
- a Harmonia: quantos dos 5 pontos ao lado da barra de experiência estão cheios;
- com a Área do jogo, as Criaturas, o Alvo e os Corpos com loot, cada um pelo sqm relativo ao personagem: `(dx, dy)`, com x para o leste e y para o sul.

Sem opções, encontra sozinho a Battle List e a Harmonia, e mostra a área de cada uma em pixels (`x,y largura x altura`). Opções do `targeting`, todas em pixels do screenshot:
- `--battle-list <x>,<y>,<w>,<h>`: lê a Battle List nessa área, como a seleção à mão da Calibração.
- `--harmonia <x>,<y>,<w>,<h>`: lê a Harmonia nessa área, também como a seleção à mão.
- `--game <x>,<y>,<w>,<h>`: a Área do jogo (15×11 sqm); sem ela, Criaturas e corpos não são lidos.

Compile a CLI em release: em debug, decodificar os mapas é muito lento. Já o app deve ser aberto sempre pelo `build/MUBDT.app` (via `./scripts/build-app.sh`), não por `swift run`. Rodando pelo terminal, as permissões ficam associadas ao terminal em vez do app.
