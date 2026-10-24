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

**Targeting**:
O módulo que ataca as Criaturas da Battle List, lança magias de ataque e pega o loot. Liga e desliga independente do Cavebot; com os dois ligados, o Cavebot espera o Targeting terminar.
_Avoid_: Combat, combate, attacker

## Healer

**Regra de cura**:
Uma condição de HP ou Mana abaixo de um percentual, opcionalmente com um mínimo de Mana, ligada a uma hotkey de magia ou de poção. As regras formam uma lista ordenada; a primeira que casa tem prioridade.
_Avoid_: Heal rule, gatilho, trigger

**Canal**:
O grupo de cooldown do Tibia a que uma regra pertence: cura (magias de cura), poção ou ataque (magias de ataque). Cada canal tem seu próprio cooldown, então ações de canais diferentes podem sair no mesmo turno, mas duas do mesmo canal não.
_Avoid_: Grupo de cooldown, exhaust, magia (como nome de canal)

**Hotkey**:
Uma tecla configurada no próprio Tibia (action bar) que lança uma magia ou usa um item. O bot só aperta a tecla; não digita magias nem clica em itens.

## Targeting

**Battle List**:
A janela do Tibia que lista as Criaturas visíveis com o HP de cada uma. Quais tipos aparecem (monstros, jogadores, NPCs) é decidido pelos filtros do próprio Tibia.

**Criatura**:
Qualquer coisa listada na Battle List. Toda Criatura listada é candidata a Alvo.
_Avoid_: Monstro, mob, monster

**Alvo**:
A Criatura que o personagem está atacando agora. Há no máximo um Alvo por vez.
_Avoid_: Target

**Criatura ignorada**:
Uma Criatura que o Targeting deixa de atacar por um tempo porque não consegue alcançá-la: não há caminho no mapa até ela, ou ela não perdeu HP enquanto era o Alvo. É lembrada pelo sqm onde estava, já que a Battle List não distingue duas Criaturas iguais.
_Avoid_: Blacklist, inalcançável

**Regra de ataque**:
Uma hotkey de magia de ataque com as condições para lançá-la: a área (o Alvo, ao redor do personagem ou direcional à frente), um mínimo de Criaturas nessa área e, opcionalmente, um mínimo de Mana e de Harmonia. As regras formam uma lista ordenada; a primeira que casa tem prioridade.
_Avoid_: Attack rule, combo, rotação

**Corpo com loot**:
O corpo de uma Criatura morta que ainda não foi saqueado.
_Avoid_: Corpse, cadáver

**Harmonia**:
O recurso do Monk, de 0 a 5, mostrado como pontos ao lado da barra de experiência. Magias Builder geram Harmonia; uma magia Spender consome toda a Harmonia acumulada.
_Avoid_: Harmony, combo points
