# Healer: cura automática de HP e Mana por hotkeys

Status: ready-for-agent

## Problem Statement

Jogando no Mac (à mão ou com o Cavebot andando), o jogador precisa ficar de olho nas barras de HP e Mana e apertar a hotkey certa na hora certa: uma magia de cura quando o HP cai um pouco, uma poção quando cai muito, uma poção de mana quando a mana acaba. Isso tira a atenção do resto do jogo, e um atraso ou um esquecimento mata o personagem. O MUBDT hoje só anda; não sabe ler HP nem Mana e não tem como reagir a eles.

## Solution

Um novo módulo, o **Healer**, que lê as barras de HP e Mana da janela do Tibia várias vezes por segundo e aperta as hotkeys que o jogador configurou no próprio Tibia, seguindo uma lista ordenada de **Regras de cura** ("se HP abaixo de 60% e Mana pelo menos 10%, aperte `2`").

- O Healer liga e desliga sozinho, independente do Cavebot, pelo app ou pelo atalho ⌃⌥H. Sempre abre desligado.
- O percentual é lido pelo comprimento do preenchimento da barra, então funciona com a barra de HP verde, amarela ou vermelha.
- Magias e poções são dois **Canais** independentes: em cada momento o Healer pode usar uma magia e uma poção, cada uma respeitando o seu cooldown.
- O Healer só aperta teclas quando o Tibia é o app em primeiro plano, e nunca aperta nada quando não tem certeza da leitura.
- As regras ficam nas configurações globais do app, não no script.

## User Stories

1. Como jogador, quero ligar o Healer sem ligar o Cavebot, para ter cura automática enquanto jogo à mão.
2. Como jogador, quero ligar o Healer junto com o Cavebot, para o personagem se curar enquanto o bot anda.
3. Como jogador, quero ligar o Healer junto com o modo "Só rastrear", para conferir a calibração sem perder a cura.
4. Como jogador, quero ligar e desligar o Healer com ⌃⌥H de qualquer app, para controlar a cura sem sair do Tibia.
5. Como jogador, quero que ⌃⌥P continue parando só o Cavebot, para poder parar de andar numa emergência sem perder a cura.
6. Como jogador, quero que o Healer sempre abra desligado, para o app nunca apertar teclas logo ao abrir sem eu pedir.
7. Como jogador, quero que o bot encontre as barras de HP e Mana sozinho, para não precisar calibrar nada além do que já calibro.
8. Como jogador, quero poder selecionar as barras à mão na aba Calibração quando a detecção automática falhar, para usar o Healer em layouts de cliente diferentes.
9. Como jogador, quero ver o HP % e o Mana % lidos ao vivo na aba Calibração, para conferir que a leitura bate com o jogo.
10. Como jogador, quero que a leitura do HP continue certa quando a barra muda de verde para verde-amarelado, amarelo e vermelho, para a cura funcionar justamente quando o HP está baixo.
11. Como jogador, quero que o texto "148/155" desenhado em cima da barra não atrapalhe a leitura, inclusive quando o HP está perto da metade e o texto cruza o fim do preenchimento.
12. Como jogador, quero criar uma Regra de cura que observa HP ou Mana e dispara abaixo de um percentual, para definir quando curar.
13. Como jogador, quero exigir um mínimo de Mana numa regra, para o bot não apertar uma magia sem mana para lançá-la.
14. Como jogador, quero exigir um mínimo de Mana também numa regra de HP, para combinar condições como "HP abaixo de 60% e Mana pelo menos 10%".
15. Como jogador, quero ligar cada regra a uma hotkey que já configurei na action bar do Tibia, para o bot só apertar a tecla.
16. Como jogador, quero usar números (`1`, `2`, …) e `-` / `=` como hotkeys, porque no Mac quase não uso teclas F e jogo com o Chat Off.
17. Como jogador, quero marcar cada regra como magia ou poção, para o bot respeitar os cooldowns certos.
18. Como jogador, quero ordenar as regras arrastando, para definir a prioridade: a primeira que casa vence dentro do seu Canal.
19. Como jogador, quero que uma magia e uma poção possam disparar no mesmo momento, porque o Tibia permite e isso salva o personagem em perigo.
20. Como jogador, quero que uma poção de HP de prioridade maior bloqueie a poção de mana no mesmo momento, porque as poções dividem o mesmo cooldown.
21. Como jogador, quero configurar o cooldown de cada Canal (padrão 1 s), para ajustar à minha conexão e à versão do jogo.
22. Como jogador, quero desativar uma regra sem apagá-la, para tirar a poção de mana numa hunt barata e voltar depois.
23. Como jogador, quero adicionar e remover regras, para montar o conjunto da minha vocação.
24. Como jogador, quero que a hotkey inválida seja sinalizada na regra, para não descobrir só na hunt que ela nunca dispara.
25. Como jogador, quero um aviso perto das hotkeys dizendo que números só funcionam com o Chat Off, para não digitar "2" no chat por engano.
26. Como jogador, quero que o Healer leia as barras a cada 100 ms (configurável), para reagir rápido a um golpe forte.
27. Como jogador, quero que o Healer e o Cavebot usem a mesma captura quando os dois estão ligados, para não dobrar o custo de capturar a janela.
28. Como jogador, quero que o Healer não aperte nada quando o Tibia não está em primeiro plano, para as teclas nunca caírem em outro app.
29. Como jogador, quero ver "Tibia fora de foco" no status quando o Healer deixa de curar por isso, para saber por que não curou.
30. Como jogador, quero que o Healer não aperte nada quando não consegue ler as barras (janela minimizada, tela de login, personagem morto, menu por cima), para nunca agir com base numa leitura incerta.
31. Como jogador, quero ver "barras não encontradas" no status nesse caso, para saber que preciso calibrar ou voltar ao jogo.
32. Como jogador, quero que cada mudança de estado do Healer apareça uma vez no Log, sem repetir a cada leitura, para o Log continuar legível.
33. Como jogador, quero ver no Log cada hotkey que o Healer apertou e por qual regra, para conferir depois o que aconteceu numa hunt.
34. Como jogador, quero uma aba "Healer" com o liga/desliga, os percentuais ao vivo, a lista de regras, os cooldowns e o aviso do Chat Off, para configurar tudo num lugar só.
35. Como jogador, quero que as regras e cooldowns sejam salvos entre aberturas do app, para não reconfigurar a cada sessão.
36. Como jogador, quero que configurações salvas por versões antigas do app continuem abrindo, para não perder minha calibração ao atualizar.
37. Como jogador, quero testar a leitura das barras num screenshot pela CLI, como já faço com o minimapa, para diagnosticar sem abrir o jogo.
38. Como jogador, quero que o "Salvar diagnóstico" inclua o HP % e o Mana % lidos e as áreas das barras, para investigar uma leitura errada.
39. Como jogador, quero que as teclas do Healer e os cliques do Cavebot não se misturem, para um clique no minimapa não ser interrompido por uma hotkey no meio.

## Implementation Decisions

Vocabulário segue o `GLOSSARY.md` (HP, Mana, Healer, Regra de cura, Canal, Hotkey).

**Leitura das barras (novo módulo `VitalsReader`, em MUBDTCore, sem UI)**
- Interface estática no estilo do `MinimapReader.read`: recebe um `CGImage` (a janela inteira) e, opcionalmente, as áreas das barras já conhecidas; devolve as leituras (HP e Mana como fração 0…1, mais as áreas das barras em pixels) ou `nil` quando não encontra as barras.
- Ler os pixels com as cores cruas da captura (o mesmo cuidado de `rawColors` que o minimapa usa), porque a captura vem marcada com o espaço de cor do monitor.
- Cores medidas nos screenshots (Retina, 2x):
  - HP verde `(0,180,0)`, verde-amarelado `(103,150,4)`, amarelo `(189,144,8)`, vermelho `(180,45,45)`.
  - Mana azul `(0,54,119)` (com uma faixa `(6,46,95)` próxima).
  - Fundo vazio de ambas: cinza escuro com textura pontilhada, ~`(40,40,40)`.
- Detecção automática: procurar perto do topo da janela uma faixa horizontal longa no azul da Mana; a barra de HP fica à esquerda, na mesma altura e com a mesma largura. Nos screenshots cada barra tem ~1240 px de largura no Retina.
- Percentual = posição da borda direita do preenchimento ÷ largura da barra. Uma coluna conta como preenchida se tem cor saturada (não-cinza) em qualquer linha da barra; isso ignora a cor (verde/amarelo/vermelho) e o texto branco centralizado, que é desaturado. Não comparar contra cores específicas de HP.
- Se as áreas encontradas não forem plausíveis (larguras diferentes, faixa de Mana ausente), devolver `nil`.

**Configuração**
- Nova estrutura de configuração do Healer dentro das configurações globais (as mesmas salvas hoje com a calibração), com:
  - lista ordenada de Regras de cura;
  - cooldown do Canal magia e do Canal poção (padrão 1,0 s cada);
  - intervalo de leitura do Healer (padrão 0,1 s);
  - áreas das barras de HP e Mana selecionadas à mão (opcionais; quando ausentes, usa a detecção automática).
- A decodificação tolera campos ausentes, no mesmo padrão do `BotConfig` atual, para configurações antigas continuarem abrindo.
- O estado ligado/desligado do Healer **não** é salvo.

**Regra de cura (tipo do domínio)**
- Campos: identificador, ativa (bool), recurso observado (HP ou Mana), "abaixo de" (percentual), mínimo de Mana (percentual, opcional), hotkey (texto no formato que `Input.parseHotkey` aceita), Canal (magia ou poção).
- Casa quando o recurso observado está estritamente abaixo do limite **e** (se houver mínimo de Mana) a Mana está maior ou igual ao mínimo **e** a regra está ativa.

**Decisão do Healer (novo módulo `Healer`, em MUBDTCore)**
- Um passo de decisão recebe: a leitura das barras (ou ausência dela), se o Tibia está em primeiro plano, e o instante atual. O teclado e o relógio são injetados, para o passo ser testável sem jogo.
- Em cada passo, para cada Canal separadamente: se o cooldown do Canal já passou, a primeira regra da lista (na ordem) daquele Canal que casa dispara; a hotkey é apertada e o instante é registrado como último uso do Canal. No máximo uma ação por Canal por passo.
- Sem leitura: nada é apertado, status "barras não encontradas".
- Tibia fora do primeiro plano: nada é apertado, status "Tibia fora de foco". O Healer **nunca** traz o Tibia para frente e nunca envia teclas para uma janela em segundo plano (decisão do usuário: só o caminho de entrada que o Cavebot já usa).
- O passo devolve um status com os percentuais lidos, a mensagem e as ações disparadas (regra + hotkey), para a UI e o Log.
- Hotkey que não passa em `Input.parseHotkey`: a regra é tratada como inválida e não dispara; a UI sinaliza.

**Loop, captura e entrada**
- O Healer tem seu próprio loop com start/stop, independente do Cavebot, rodando no intervalo configurado.
- Uma única fonte de captura compartilhada entre Healer e Cavebot: quem pede um frame recebe o último se ele for recente o bastante (menor que o menor intervalo em uso), senão dispara uma nova captura. O acesso ao `TibiaCapturer` passa a ser serializado, porque ele guarda estado mutável.
- "Tibia em primeiro plano" = o app em primeiro plano do sistema tem o mesmo PID do frame capturado.
- As sequências de eventos de entrada (clique completo, tecla completa) passam a ser serializadas entre si, para teclas do Healer não caírem no meio de um clique do Cavebot.
- Logs do Healer seguem o padrão do Cavebot: uma mensagem só é logada quando muda.

**App (SwiftUI)**
- Nova aba "Healer", ao lado de Mapa, Calibração e Log: liga/desliga, HP % e Mana % ao vivo, status, lista de regras editável (adicionar, remover, arrastar para reordenar, checkbox de ativa, campos da regra), cooldowns por Canal, intervalo de leitura e o aviso "hotkeys numéricas só funcionam com o Chat Off".
- Na aba Calibração: leitura ao vivo de HP % e Mana %, as áreas detectadas desenhadas sobre a captura e um modo de seleção manual das barras, no mesmo estilo de "Área do jogo".
- Novo atalho global ⌃⌥H liga/desliga o Healer, registrado como o ⌃⌥P; cada acionamento aparece no Log. ⌃⌥P não mexe no Healer.
- "Salvar diagnóstico" inclui as leituras e áreas das barras.

**CLI**
- Novo subcomando que lê HP % e Mana % de um screenshot e imprime as áreas encontradas, no estilo do `locate`.

## Testing Decisions

- Bons testes aqui exercitam o comportamento externo pelas duas costuras abaixo, nunca detalhes internos (como a cor exata usada para decidir uma coluna ou a forma de guardar o último uso de um Canal). Seguem o estilo atual: Swift Testing (`@Test`, `#expect`) no alvo `MUBDTCoreTests`.
- **Costura 1, leitura das barras (`VitalsReader`)**:
  - Fixtures reais: os 6 screenshots em `screenshots/` (não versionados hoje), recortados numa faixa do topo da janela que contém as duas barras e espaço em volta, para manter os arquivos pequenos e ainda exercitar a detecção automática. Versionar os recortes como recursos do alvo de testes.
  - Valores esperados (Mana 60/60 = 100% em todos), tolerância ±1 ponto percentual:
    - `23.22.32`: HP 148/155 = 95,5% (verde)
    - `23.22.35`: HP 133/155 = 85,8% (verde-amarelado)
    - `23.22.39`: HP 136/155 = 87,7% (verde-amarelado)
    - `23.23.56`: HP 128/155 = 82,6% (verde-amarelado)
    - `23.24.33`: HP 77/155 = 49,7% (amarelo; o texto cruza a borda do preenchimento)
    - `23.24.38`: HP 29/155 = 18,7% (vermelho)
  - Uma imagem sem barras (por exemplo, um recorte do meio da área de jogo) deve devolver `nil`.
  - Com áreas informadas à mão, a leitura deve usar essas áreas.
- **Costura 2, decisão do Healer (`Healer`)**, com leituras sintéticas, teclado falso que grava as teclas e relógio controlado:
  - prioridade pela ordem dentro de um Canal;
  - magia e poção disparando no mesmo passo;
  - cooldown por Canal: não repete antes do cooldown, repete depois;
  - poção de HP de prioridade maior bloqueia a poção de mana no mesmo passo;
  - mínimo de Mana impedindo uma regra;
  - regra desativada ignorada;
  - hotkey inválida não dispara;
  - sem leitura → nada apertado, status "barras não encontradas";
  - Tibia fora do primeiro plano → nada apertado, status "Tibia fora de foco".
- Prior art: `CoreTests` já testa `MinimapReader`/`Localizer`/`Pathfinder` como funções puras com dados sintéticos; `parsesCoordinates` mostra o estilo das asserções.
- Sem testes automatizados para: o loop e a captura compartilhada, o envio real de teclas (`Input.press`), a UI e o ⌃⌥H. Validação manual no jogo, como o Cavebot, registrando no README o que foi validado.

## Out of Scope

- Contar poções ou detectar que acabaram.
- Mana training (lançar magia quando a Mana está cheia).
- Pausar o Cavebot quando o HP está baixo (provável próximo passo).
- Utamo vita, haste e outras magias de suporte.
- Curar paralyze, poison e outras condições.
- Detectar se o chat está On ou Off.
- Valores absolutos de HP/Mana (só percentual) e faixas "entre X e Y".
- Perfis de regras por personagem ou por script.
- Enviar teclas para o Tibia em segundo plano ou trazê-lo para frente para curar.

## Further Notes

- Os screenshots não têm nenhum exemplo de Mana abaixo de 100%. A leitura de Mana parcial é coberta pela mesma lógica do HP, mas vale capturar um screenshot com Mana parcial e adicioná-lo às fixtures assim que possível.
- As cores medidas vêm de uma única máquina (Retina, 2x). Por isso a leitura se apoia em "saturado vs. cinza" e não nas cores exatas.
- Atualizar o README: seção do Healer (uso, ⌃⌥H, aviso do Chat Off, o que foi validado no jogo).
- Usar bots viola as regras da CipSoft. O usuário pediu que o Healer só aja pelo mesmo caminho de entrada do Cavebot e apenas com o Tibia em primeiro plano. Não há nenhuma garantia sobre detecção por anti-cheat, e o design não tenta contorná-la.
