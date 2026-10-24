# Prompt para o Claude Design

Usado uma vez para desenhar a interface do MUBDT. Depois disso, a fonte da verdade passa a ser o código SwiftUI do design system e a skill de UI do projeto, não o Claude Design.

Anexe junto com o prompt:
- 1 ou 2 screenshots do app atual (abas Mapa e Calibração);
- 1 screenshot do Tibia (por exemplo, um de `screenshots/`), para mostrar o que o bot lê.

---

```text
Quero que você desenhe a interface de um app nativo de macOS chamado MUBDT. A interface vai ser implementada à mão em SwiftUI (macOS 14+), então tudo o que você desenhar precisa ter um equivalente direto em SwiftUI/AppKit. Fidelidade de implementação vale mais do que originalidade visual.

## O que é o app

MUBDT é um bot para o cliente oficial do Tibia no Mac. Ele captura a janela do jogo (ScreenCaptureKit), lê o minimapa e as barras de HP e Mana, e age pelo mouse e teclado como um jogador. O usuário é um único jogador técnico, que usa o app numa segunda metade da tela enquanto joga. O app precisa ser denso, legível de relance e calmo: ele fica aberto horas ao lado do jogo.

Idioma da interface: português do Brasil. Use exatamente estes termos do domínio:
- HP, Mana (nunca "vida", "life").
- Cavebot: módulo que anda pelos waypoints de um script clicando no minimapa.
- Healer: módulo que mantém HP e Mana acima de limites apertando hotkeys. Liga e desliga independente do Cavebot.
- Regra de cura: "se HP/Mana abaixo de X% (e Mana pelo menos Y%), aperte a hotkey Z". Lista ordenada; a primeira que casa vence dentro do seu Canal.
- Canal: Magia ou Poção. Cada Canal tem seu próprio cooldown; uma magia e uma poção podem disparar juntas.
- Hotkey: tecla configurada na action bar do Tibia (ex.: 1, 2, -, =, F5, ctrl+r).
- Waypoint, sqm, andar.

## Restrições para ser reproduzível em SwiftUI (obrigatórias)

- Use só controles nativos do macOS no visual padrão do sistema: NavigationSplitView / sidebar, toolbar com Picker segmentado, List (com seleção, reordenação por arrastar e menus de contexto), Form, Grid, Toggle (switch e checkbox), Picker (menu e segmentado), Stepper, TextField com borda arredondada, Slider, Button nos estilos bordered / borderedProminent / plain, Label com SF Symbol, ContentUnavailableView, GroupBox, DisclosureGroup, popover, sheet, HSplitView.
- Fontes: só SF Pro e SF Mono, nos estilos de texto do sistema (largeTitle, title, title2, title3, headline, body, callout, subheadline, footnote, caption, caption2). Números que mudam ao vivo em fonte monoespaçada ou com dígitos tabulares.
- Ícones: só SF Symbols. Escreva o nome exato do símbolo (ex.: play.fill, stop.fill, scope, cross.case.fill, drop.fill).
- Cores: cores semânticas do sistema (label, secondaryLabel, separator, controlBackground, windowBackground, accentColor, systemRed, systemGreen, systemBlue, systemPurple, systemYellow, systemOrange, systemPink). Se precisar de uma cor própria, defina-a como token com valor para claro e escuro.
- Fundos translúcidos só como os materiais do sistema (regularMaterial, thinMaterial, bar). Nada de glassmorphism customizado, sombras pesadas, gradientes decorativos, blur arbitrário ou efeitos que só existem em CSS.
- Cantos e espaçamentos numa escala pequena e fixa (por exemplo 4/8/12/16/24 e raio 6/8/10).
- Desenhe em modo claro e escuro.
- Janela: mínimo 1100×680, padrão 1440×900. Tem que funcionar bem também ocupando meia tela de um MacBook (~860 px de largura de conteúdo).
- Elementos realmente customizados (o mapa, os medidores de HP/Mana, o overlay da calibração) são permitidos, mas descreva como desenhá-los com formas simples (retângulos, círculos, linhas, texto), para virarem um Canvas ou Shape do SwiftUI.

## Funcionalidades que já existem (todas precisam continuar existindo)

1. Controles globais
   - Cavebot: Iniciar cavebot, Só rastrear (lê o minimapa e mostra a posição, sem clicar), Parar (⌘.). Atalho global ⌃⌥P inicia/para o Cavebot.
   - Healer: liga/desliga, sempre abre desligado. Atalho global ⌃⌥H.
   - Status ao vivo: posição (x, y, z), confiança da localização (%), mensagem de status do Cavebot; HP %, Mana % e status do Healer ("Curando", "Tibia fora de foco", "Barras não encontradas", "Desligado").
   - Permissões do macOS faltando: Gravação de Tela e Acessibilidade, cada uma com botão para conceder. Sem elas o bot não funciona, então o aviso precisa ser bem visível sem ser alarmante.

2. Script e waypoints (Cavebot)
   - Script: nome, Loop (toggle), Novo, Abrir…, Salvar, Salvar como… (também no menu, ⌘N/⌘O/⌘S/⇧⌘S).
   - "Clique no mapa adiciona": tipo do próximo waypoint.
   - Tipos de waypoint, cada um com uma cor: Andar (azul), Parar no tile (roxo), Escada / buraco (amarelo), Usar (ladder) (laranja), Hotkey + clique (rosa).
   - Lista de waypoints: número, ponto de cor do tipo, rótulo (ou nome do tipo), coordenadas em mono, indicador do waypoint atual enquanto o bot anda, arrastar para reordenar, apagar, menu de contexto.
   - Editor do waypoint selecionado: tipo, rótulo, x / y / z, raio de chegada (só Andar, 0–10), hotkey (só Hotkey + clique), texto de ajuda do tipo, Remover, Abrir no tibiamaps.

3. Mapa (estilo tibiamaps.io)
   - Mapa do mundo ocupando toda a área, com pan por arraste e zoom por roda/pinça.
   - Waypoints como círculos coloridos numerados, rota entre eles, posição atual do personagem.
   - Campo "Ir para" (aceita 32416,32150,7 ou link do tibiamaps), toggle "Seguir personagem".
   - Controles de andar (subir/descer, rótulo +3 / 0 / -2) e zoom, flutuando sobre o mapa.
   - Coordenada sob o cursor e mensagem de carregamento do mapa, flutuando no rodapé.
   - Clique adiciona waypoint, arrastar move, botão direito abre menu (mudar tipo, remover, "estou aqui", copiar coordenadas).

4. Calibração
   - Botões: Capturar janela do Tibia, Abrir screenshot…, Salvar diagnóstico, toggle Ao vivo.
   - Seletor do que o arraste define: Minimapa, Área do jogo (15×11 sqm), Barra de HP, Barra de Mana.
   - Captura da janela do Tibia em tamanho grande, com retângulos sobrepostos e rotulados: Minimapa (azul), Jogo (verde), HP (vermelho), Mana (roxo), seleção em andamento (amarelo). Marca "(manual)" quando a área foi escolhida à mão.
   - Estado vazio: "Nenhuma captura".
   - Painel lateral: prévia do minimapa lido lado a lado com o mapa na posição encontrada (têm que ficar iguais); editor numérico do retângulo; HP % e Mana % lidos e se as barras são automáticas ou manuais (com opção de voltar ao automático); configurações (intervalo de leitura, trazer Tibia para frente, devolver o cursor, botão de "usar" esquerdo/direito, tempo até pular waypoint parado, margem de clique, espera antes de clicar de novo, tamanho do sqm forçado, deslocamento do personagem); fonte do mapa (tibiamaps ou pasta de minimapa do cliente).

5. Healer (aba nova, ainda não implementada; desenhe-a com cuidado)
   - Liga/desliga grande, HP % e Mana % ao vivo com medidores horizontais (o HP muda de verde para amarelo e vermelho conforme cai), status atual.
   - Lista ordenada de Regras de cura, editável inline: checkbox de ativa, recurso observado (HP / Mana), "abaixo de" (%), mínimo de Mana (% opcional), hotkey, Canal (Magia / Poção). Arrastar para reordenar, adicionar, remover. Hotkey inválida sinalizada na própria linha. A ordem é a prioridade, então isso precisa ficar óbvio.
   - Cooldown por Canal (padrão 1,0 s) e intervalo de leitura (padrão 0,1 s).
   - Aviso fixo perto das hotkeys: "Hotkeys numéricas só funcionam com o Chat Off".
   - Desejável: as últimas ações disparadas (horário, regra, hotkey), para o jogador conferir de relance.

6. Log
   - Linhas com horário HH:mm:ss em fonte mono, rolagem automática para o fim, texto selecionável, botão Limpar. Desejável: filtro por módulo (Cavebot / Healer / Sistema).

## Arquitetura de informação

Hoje o app é uma NavigationSplitView: a sidebar é só do Cavebot (controles, script, waypoints) e a toolbar tem um seletor segmentado Mapa / Calibração / Log. Com o Healer isso fica torto, porque a sidebar não faz sentido na aba Healer, e vão vir mais módulos (por exemplo Targeting, Alarmes, Loot).

Proponha uma arquitetura que:
- escale para novos módulos sem redesenhar o app (cada módulo novo deve entrar como mais um item seguindo o mesmo padrão);
- mantenha sempre visível, em qualquer tela, o estado do Cavebot e do Healer (ligado/desligado, HP/Mana, status) e os botões de ligar/parar;
- mantenha a lista de waypoints ao lado do mapa, porque o jogador edita os dois juntos.
Explique a escolha em poucas linhas e mostre como um módulo hipotético novo ("Alarmes") se encaixaria.

## Entregáveis

1. Telas em alta fidelidade, em claro e escuro: Mapa (com waypoints e bot andando), Calibração (com captura e overlays), Healer (com 4 a 5 regras, uma desativada e uma com hotkey inválida), Log.
2. Estados: bot parado, Cavebot andando, Healer curando, Tibia fora de foco, barras não encontradas, permissões faltando, script vazio, calibração sem captura.
3. Uma página de handoff de design system, escrita para quem vai implementar em SwiftUI, contendo:
   - Tokens: cores (nome semântico, valor claro/escuro, e qual cor do sistema usar quando houver), espaçamentos, raios, tipografia (cada uso mapeado para um estilo de texto do SwiftUI).
   - Componentes: cada componente reutilizável (ex.: cartão de status de módulo, medidor de HP/Mana, linha de Regra de cura, linha de waypoint, campo de hotkey, aviso inline, cabeçalho de seção, painel flutuante sobre o mapa), com seus estados (normal, hover, selecionado, desativado, erro, ao vivo) e qual controle/estrutura SwiftUI implementa cada um.
   - Layout: larguras de colunas e painéis (mín/ideal/máx), paddings, como a janela se comporta ao estreitar.
   - Ícones: tabela de ação → nome do SF Symbol.
   - Texto: tom, termos do domínio, formato de números (%, coordenadas, segundos com vírgula decimal).
   - Padrão para adicionar um módulo novo: quais componentes usar e em que ordem montar a tela.
4. Uma lista curta do que você desenhou que NÃO é um controle nativo, com a descrição de como desenhar cada item com formas simples.

Não desenhe telas de login, onboarding, marketing, preços ou configurações de conta. Não invente funcionalidades além das listadas, exceto as marcadas como "desejável".
```
