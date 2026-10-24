# Targeting: ataque, magias de ataque e loot

Status: ready-for-agent

## Problem Statement

O MUBDT anda pelos waypoints e cura, mas não luta. Com o Cavebot ligado, o personagem passa pelas Criaturas sem atacar; o jogador precisa clicar em cada uma, apertar as magias de ataque na hora certa (área quando há muitas em volta, alvo único quando há uma), virar o personagem para as magias de onda, acompanhar a Harmonia do Monk para lançar o spender no 5 e lembrar de pegar o loot. Pior, quando ataca uma Criatura que não alcança (atrás de uma porta, do outro lado de um rio), fica parado para sempre.

## Solution

Um novo módulo, o **Targeting**, que lê a Battle List e a Área do jogo, ataca as Criaturas uma de cada vez, lança as magias de ataque por uma lista ordenada de **Regras de ataque** e pega o loot com a hotkey de Quick Loot do Tibia.

- Liga e desliga sozinho, independente do Cavebot, pelo app ou por ⌃⌥T. Sempre abre desligado.
- Ataca a primeira Criatura da Battle List (na ordem que o jogador escolheu no Tibia) que não está ignorada, e não troca de Alvo no meio da luta.
- Não anda até o Alvo: o Chase do Tibia faz isso (ver `docs/adr/0001-targeting-usa-chase-e-o-cavebot-espera.md`).
- Ignora Criaturas sem caminho no mapa e Alvos que não perdem HP em 10 s.
- Com o Cavebot ligado, o Cavebot espera o Targeting terminar a luta e o loot.
- Segue a regra do Healer: só age com o Tibia em primeiro plano e nunca o traz para frente.

## User Stories

1. Como jogador, quero ligar o Targeting sem o Cavebot, para lutar automaticamente enquanto ando à mão.
2. Como jogador, quero ligar o Targeting junto com o Cavebot, para o bot caçar sozinho: andar, lutar, pegar o loot e seguir.
3. Como jogador, quero que o Cavebot pare de andar enquanto há Criaturas para atacar ou corpos para saquear, e volte a andar depois.
4. Como jogador, quero que o tempo parado em luta não conte para o Cavebot pular o waypoint.
5. Como jogador, quero ligar e desligar o Targeting com ⌃⌥T de qualquer app.
6. Como jogador, quero que o Targeting sempre abra desligado.
7. Como jogador, quero que o bot ataque as Criaturas da Battle List, para eu decidir quem aparece pelos filtros do próprio Tibia (esconder jogadores, NPCs).
8. Como jogador, quero que o bot respeite a ordem da Battle List, para eu escolher a prioridade ordenando a lista no Tibia (por distância, por HP).
9. Como jogador, quero que o bot não troque de Alvo no meio da luta, para não espalhar dano.
10. Como jogador, quero que o bot não ataque uma Criatura sem caminho até ela no mapa (outro lado de um rio, atrás de uma parede).
11. Como jogador, quero que o bot desista de um Alvo que não perde HP em 10 s (configurável), para não ficar parado diante de uma porta fechada.
12. Como jogador, quero que uma Criatura ignorada continue ignorada por um tempo (60 s), mesmo saindo e voltando para a Battle List.
13. Como jogador, quero que, com todas as Criaturas ignoradas, o Cavebot volte a andar.
14. Como jogador, quero cadastrar Regras de ataque com hotkey, área (Alvo, ao redor, direcional), mínimo de Criaturas na área e Mana mínima, para usar a magia certa para cada situação.
15. Como jogador, quero que a primeira Regra de ataque que casa vença, para definir a prioridade ordenando a lista.
16. Como jogador, quero informar o cooldown de cada magia, para o bot não apertar uma magia que ainda está em cooldown.
17. Como jogador, quero que as magias de ataque e as de cura saiam no mesmo turno, porque o Tibia permite (Canais diferentes).
18. Como jogador de Monk, quero que o bot leia a Harmonia (0 a 5) e lance o spender quando ela estiver cheia.
19. Como jogador de Monk, quero que os builders sejam Regras de ataque comuns, para gerar Harmonia com as mesmas condições de área e mínimo.
20. Como jogador, quero que o bot vire o personagem para o lado com mais Criaturas antes de uma magia direcional, com as teclas que uso no Tibia (Shift+WASD por padrão).
21. Como jogador, quero que o bot aperte a hotkey de Quick Loot (R) logo depois de cada Criatura morta.
22. Como jogador, quero que, terminada a luta, o bot ande até os corpos que ainda têm loot e aperte R ao lado deles.
23. Como jogador, quero que o bot desista de um corpo depois de algumas tentativas, para não travar a caça.
24. Como jogador, quero que o bot encontre a Battle List e a Harmonia sozinho, e poder selecioná-las à mão na Calibração quando falhar.
25. Como jogador, quero ver ao vivo na Calibração o que o Targeting lê: entradas da Battle List, Alvo, Harmonia, Criaturas por sqm e Corpos com loot.
26. Como jogador, quero ver no Log cada ataque, magia, virada, loot e Criatura ignorada, com o motivo.
27. Como jogador, quero que o Targeting não aperte nem clique nada com o Tibia fora de foco ("Tibia fora de foco").
28. Como desenvolvedor, quero testar cada leitura num screenshot pelo `mubdt-cli`, sem abrir o app.

## Implementation Decisions

Vocabulário segue o `GLOSSARY.md` (Targeting, Battle List, Criatura, Alvo, Criatura ignorada, Corpo com loot, Harmonia, Regra de ataque, Canal, Hotkey).

**Fontes de leitura**
- **Battle List**: quem existe, em que ordem, o HP % de cada entrada e qual é o Alvo. Também é onde o bot clica para atacar.
- **Área do jogo** (já calibrada para waypoints de ação, `BotConfig.gameRect`): as Criaturas por sqm relativo ao personagem (pelas barras de HP desenhadas acima delas), o marcador do Alvo na tela e os Corpos com loot (anel pontilhado branco-azulado).
- **Barra de Harmonia**: os 5 pontos à direita da barra de experiência; laranja = cheio, cinza escuro = vazio. O ícone roxo ao lado (Serene) não é lido na v1.
- **Posição do personagem**: a mesma localização pelo minimapa do Cavebot. Quando o Cavebot está rodando, o Targeting usa a posição dele; sozinho, localiza por conta própria com a mesma calibração do minimapa. A posição serve para o A* e para lembrar as Criaturas ignoradas por sqm do mapa.
- As Criaturas contadas na Área do jogo não são filtradas: jogadores e NPCs na tela entram na contagem das Regras de ataque e da virada (aceito na v1).

**Leitores (MUBDTCore, sem UI, no estilo de `VitalsReader`)**
- Cada leitor recebe o `CGImage` da janela e, opcionalmente, a área já conhecida; devolve a leitura ou `nil` quando não encontra o que procura. Leem cores cruas, como o `VitalsReader`.
- `BattleListReader`: encontra a janela pelo cabeçalho "Battle List"; devolve as entradas em ordem, cada uma com o retângulo clicável, o HP % e se está marcada como Alvo; lista vazia é uma leitura válida (diferente de `nil`).
- `HarmonyReader`: encontra a fileira de 5 pontos perto da barra de experiência; devolve 0…5.
- `CreatureReader`: na Área do jogo, encontra as barras de HP de criaturas (fora a do personagem, no sqm central) e devolve os sqm relativos ao personagem; marca o sqm do Alvo pelo quadrado vermelho em volta dele (o quadrado preto é hover e é ignorado).
- `CorpseReader`: na Área do jogo, devolve os sqm relativos com o anel de Corpo com loot.
- Detecção automática da Battle List e da Harmonia com fallback de área selecionada à mão (salva na configuração, como `vitalsAreas`). A Área do jogo é obrigatória: sem ela, o Targeting não liga e mostra o motivo.

**Configuração (dentro de `BotConfig`, decodificação tolerante como hoje)**
- `targeting`: lista ordenada de Regras de ataque; cooldown do Canal ataque (padrão 2,0 s); tempo sem dano para ignorar (padrão 10 s); tempo que uma Criatura fica ignorada (padrão 60 s); hotkey de Quick Loot (padrão `r`); teclas de virar (padrão `shift+w`, `shift+a`, `shift+s`, `shift+d`); raio de busca de corpos (padrão 4 sqm); tentativas por corpo (padrão 3); intervalo de leitura (padrão 0,2 s); áreas manuais da Battle List e da Harmonia (opcionais).
- O estado ligado/desligado não é salvo.

**Regra de ataque**
- Campos: identificador, ativa, hotkey, área (`alvo`, `aoRedor`, `direcional`), mínimo de Criaturas na área (padrão 1), Mana mínima % (opcional), Harmonia mínima (opcional, 0…5), cooldown próprio da magia em segundos.
- Contagem por área: `alvo` = 1 se há Alvo; `aoRedor` = Criaturas nos 8 sqm vizinhos; `direcional` = Criaturas no cone do lado escolhido (ver virada), até 3 sqm.
- Casa quando: está ativa, há Alvo, a contagem ≥ mínimo, a Mana ≥ mínimo (se houver), a Harmonia ≥ mínimo (se houver) e o cooldown próprio passou. A primeira que casa dispara, se o Canal ataque estiver livre.
- A Mana vem da leitura de barras do Healer (`VitalsReader`), reutilizada.

**Canal**
- O Canal "magia" do Healer passa a se chamar **cura** na UI, no Log e no README; o valor salvo (`spell`) continua o mesmo para não quebrar configurações. O Targeting usa o novo Canal **ataque**, com cooldown próprio e independente dos Canais do Healer.

**Decisão do Targeting (passo puro, testável como `HealerDecision`)**
- Entrada: leituras (Battle List, Criaturas, Corpos, Harmonia, Mana, posição), se o Tibia está em primeiro plano, e o instante. Teclado, mouse e relógio injetados.
- **Escolha do Alvo**: mantém o Alvo atual enquanto ele está na Battle List e não foi ignorado. Sem Alvo, clica na primeira entrada que (a) não corresponde a uma Criatura ignorada e (b) tem caminho no mapa pelo `Pathfinder` a partir da posição do personagem. A correspondência entre entrada da Battle List e sqm na tela usa o marcador do Alvo depois do clique; antes do clique, uma entrada só é descartada pelo A* quando a posição dela na tela é conhecida.
- **Criatura ignorada**: quando o HP % do Alvo não cai por `tempo sem dano` desde o início do ataque (ou desde a última queda), o sqm do mapa dele é lembrado por `tempo ignorada`, com tolerância de ±1 sqm; o bot ataca a próxima entrada. Sem posição do personagem, a checagem do A* é pulada e o sqm é lembrado relativo à tela.
- **Morte**: o Alvo some da Battle List com o último HP lido baixo → aperta a hotkey de Quick Loot uma vez. Se sumiu com HP alto (saiu da tela), não aperta.
- **Virada**: só antes de lançar uma Regra `direcional`. Conta as Criaturas no cone de cada um dos 4 lados (sqm onde o lado domina: |dy| ≥ |dx| para norte/sul, |dx| ≥ |dy| para leste/oeste) até 3 sqm; vira para o maior, empate para o lado do Alvo. Aperta a tecla de virar e, no passo seguinte, a magia.
- **Loot depois da luta**: sem Alvo e sem Criaturas atacáveis, para cada Corpo com loot até o raio configurado, do mais perto ao mais longe: se adjacente, aperta Quick Loot; senão, clica com o botão esquerdo no sqm do corpo para andar até ele e aperta Quick Loot ao chegar. Depois de `tentativas por corpo` sem o anel sumir, desiste daquele sqm.
- **Ocupado**: o passo devolve se o Targeting tem trabalho (Alvo, Criatura atacável na Battle List ou Corpo com loot pendente). É isso que o Cavebot consulta.
- Sem leitura da Battle List → nada é feito, status "Battle List não encontrada", não ocupado. Tibia fora de foco → nada é feito, status "Tibia fora de foco", ocupado continua refletindo a leitura (o Cavebot não anda por cima de uma luta).

**Loop, Cavebot e entrada**
- Loop próprio com start/stop no estilo do `Healer`, novo `FrameReader.targeting` na captura compartilhada.
- O Cavebot recebe uma função que diz se o Targeting está ocupado; enquanto estiver, não clica no minimapa e reinicia os relógios de "parado" (`lastMove`, `waypointStarted`) para o tempo de luta não contar no `stuckTimeout`.
- Cliques e teclas pelo `InputSequencer`, com a condição de foco checada na hora do evento, como o Healer. O Targeting nunca ativa o Tibia.

**App (SwiftUI, seguir o skill `mubdt-ui` e `docs/design/`)**
- Nova aba "Targeting" com liga/desliga, status, Alvo e Harmonia ao vivo, lista de Regras de ataque editável (adicionar, remover, arrastar, ativa, campos), Canal ataque, tempos de ignorar, hotkey de loot, teclas de virar, e "Últimas ações".
- Calibração: overlay das leituras do Targeting e seleção manual da Battle List e da Harmonia.
- ⌃⌥T global, registrado como ⌃⌥H. "Salvar diagnóstico" inclui as leituras do Targeting.

**CLI**
- `mubdt-cli targeting screenshot.png [--game x,y,w,h]`: imprime as entradas da Battle List (ordem, HP %, Alvo), a Harmonia, as Criaturas por sqm relativo e os Corpos com loot.

## Testing Decisions

- Swift Testing no alvo `MUBDTCoreTests`, testando comportamento externo pelas costuras abaixo.
- **Leitores**, com fixtures reais recortadas dos screenshots (versionadas em `Tests/Fixtures`):
  - Harmonia: `13.28.44` → 2, `13.35.22` → 5; uma imagem sem a fileira → `nil`.
  - Battle List: `13.28.44` → lista vazia; `13.35.22` → 1 entrada ("Muglex Clan Footman", HP ~85%, não Alvo). Faltam fixtures com Alvo marcado e com várias entradas (ticket 02).
  - Criaturas e corpos: `13.35.20` tem um corpo com anel; `13.35.24` o mesmo corpo sem anel. Esses arquivos são recortes ampliados, não capturas da janela; precisam de capturas inteiras (ticket 02).
- **Decisão**, com leituras sintéticas, teclado e mouse falsos e relógio controlado: escolha do Alvo pela ordem; não troca no meio; pula entrada sem caminho; ignora depois de 10 s sem dano e volta a considerar depois de 60 s; prioridade das Regras de ataque; mínimo de Criaturas por área; Mana e Harmonia mínimas; cooldown próprio e cooldown do Canal; virada para o maior cone com empate para o Alvo; Quick Loot na morte e não na saída da tela; loot depois da luta com desistência; "ocupado" correto em cada caso; fora de foco e sem leitura.
- **Cavebot**: com uma função de "ocupado" falsa, não clica enquanto ocupado e não pula waypoint pelo tempo parado.
- Sem testes automatizados para o loop real, o envio de teclas, a UI e o ⌃⌥T: validação no jogo (ticket final).

## Out of Scope

- Ler nomes das Criaturas (listas de prioridade ou de ignorar por nome).
- Distinguir monstros de jogadores e NPCs na Área do jogo.
- O bot andar até o Alvo ou manter distância (kiting); depende do Chase do Tibia.
- Estado Serene do Monk.
- Saber para onde o personagem está virado.
- Runas e ataques por item; magias de suporte.
- Abrir o corpo e escolher itens; só a Quick Loot do Tibia.
- Parar a luta por HP baixo (fica com o Healer).

## Further Notes

- Fatos medidos nos screenshots de 2026-10-24 (Retina, 2x): ver `capturas.md`. O Alvo é marcado em **vermelho** (quadrado em volta do sqm na tela e moldura no ícone da entrada na Battle List); o quadrado **preto** é o hover do mouse e não conta. A Quick Loot saqueia todos os corpos em volta de uma vez ("You looted 3 corpses.").

### Desvios deliberados

Diferenças da implementação em relação a esta spec, revisadas e mantidas de propósito:

- **Tecla de parar ataque** (`stopAttackHotkey`, padrão `esc`): quando o Alvo marcado vira Criatura ignorada e não sobra outra para atacar, o Targeting aperta Esc para o personagem parar de atacá-lo. A spec não previa essa tecla; ela aparece no card "Teclas".
- **Opções do CLI**: além de `--game`, o `mubdt-cli targeting` aceita `--battle-list` e `--harmonia`, as mesmas seleções à mão da Calibração.
- **`-calibrationScreenshot`**: argumento do app que abre a Calibração com uma captura salva, para conferir os overlays sem o Tibia.
- **`ModuleToolbarToggle` único**: o liga/desliga do Healer e do Targeting na toolbar é o mesmo componente, em vez de um por módulo.
- **Constantes fixas**, sem configuração: `deathHp` 0,5 (último HP até o qual o Alvo que some conta como morto), `markWait` 1 s (espera pelo marcador do Alvo depois do clique; com o quadrado vermelho na tela o bot nunca clica de novo, porque um segundo clique no Alvo cancela o ataque) e `lootWait` 1 s (espera pelo anel sumir depois da Quick Loot ou do clique no corpo).
- **A\* depois do clique**: a checagem de caminho roda quando o Alvo já está marcado e o sqm dele é lido, não antes de clicar na entrada (a Battle List não diz onde a Criatura está).
- **Tentativas por corpo contadas em separado**: apertos de Quick Loot ao lado do corpo e cliques para andar até ele têm cada um o limite de `tentativas por corpo`.
