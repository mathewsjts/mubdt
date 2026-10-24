# MUBDT

Bot para o cliente oficial do Tibia no macOS: lê a tela do jogo e age pelo mouse e teclado, como um jogador.

## Personagem

**HP**:
Os pontos de vida do personagem, lidos como percentual a partir da barra de HP. A barra muda de cor (verde, amarelo, vermelho) conforme cai, mas o percentual não depende da cor.
_Avoid_: Life, vida, hit points

**Mana**:
Os pontos de mana do personagem, lidos como percentual a partir da barra azul de mana.

## Módulos

**Cavebot**:
O módulo que anda pelos waypoints de um script clicando no minimapa.

**Healer**:
O módulo que mantém HP e Mana acima dos limites configurados apertando hotkeys. Liga e desliga independente do Cavebot.
_Avoid_: Auto-heal, healing

## Healer

**Regra de cura**:
Uma condição de HP ou Mana abaixo de um percentual, opcionalmente com um mínimo de Mana, ligada a uma hotkey de magia ou de poção. As regras formam uma lista ordenada; a primeira que casa tem prioridade.
_Avoid_: Heal rule, gatilho, trigger

**Canal**:
O tipo de ação de uma regra, magia ou poção. Cada canal tem seu próprio cooldown no Tibia, então uma magia e uma poção podem ser usadas no mesmo turno, mas duas do mesmo canal não.
_Avoid_: Grupo de cooldown, exhaust

**Hotkey**:
Uma tecla configurada no próprio Tibia (action bar) que lança uma magia ou usa um item. O bot só aperta a tecla; não digita magias nem clica em itens.
