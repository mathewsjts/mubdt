# Capturas de referência do Targeting

Capturas inteiras da janela (3600×2338, Retina 2x) em `screenshots/` (não versionadas; os leitores recortam e versionam fixtures em `Tests/`). Coordenadas aproximadas em pixels da captura; os implementadores confirmam medindo.

Layout comum: Battle List no canto superior direito (cabeçalho "Battle List" em ~(2930,158); primeira entrada em y≈283, uma entrada a cada ~44 px; ícone à esquerda, nome, barra de HP embaixo do nome). Área do jogo ~x 662…2583, y 261…1665 (15×11 sqm, ~128 px/sqm); o personagem fica no sqm central (coluna 7, linha 5, contando de 0). Harmonia em ~(1750…1950, 215…240).

**Marcas (fato observado):**
- **Alvo**: quadrado **vermelho** em volta do sqm na tela **e** moldura vermelha no ícone da entrada na Battle List.
- Quadrado **preto** na tela = hover do mouse, **não** é Alvo (ex.: Ghost em `14.04.47`, Footman em `13.35.22`).
- A Quick Loot (R) saqueia todos os corpos em volta de uma vez: `14.05.40` mostra "You looted 3 corpses.".

| Arquivo | Battle List (ordem, Alvo) | Tela | Harmonia |
|---|---|---|---|
| `13.28.44` | vazia | sem Criaturas | 2 |
| `13.35.22` | 1: Muglex Clan Footman, não Alvo | Footman 1 sqm a sudoeste com quadrado preto (hover); corpos ao lado | 5 |
| `14.04.03` | 1: Muglex Clan Footman, **Alvo** | Footman adjacente ao norte com quadrado vermelho | 5 |
| `14.04.45` | 4: Corrupted Skeleton (**Alvo**), Corrupted Ghost, Muglex Clan Footman ×2 | Skeleton adjacente a leste (vermelho), Ghost ~2 ao norte/nordeste, Footman ~1 ao sul, Footman ~3 ao sul | 5 |
| `14.04.47` | 4: mesma ordem, Skeleton **Alvo** | Skeleton a nordeste (vermelho), Ghost ~2 a noroeste/norte (preto = hover), Footman adjacente ao sul, Footman ~2 a sudeste | 5 |
| `14.05.00` | 4: Skeleton (**Alvo**, HP baixo), Ghost, Footman ×2 | Skeleton ~1–2 a leste/sudeste (vermelho), Ghost ~1 a nordeste (preto), Footmen a 3+ sqm a leste e nordeste | 5 |
| `14.05.01` | 4: Skeleton (**Alvo**, HP baixo), Ghost, Footman ×2 | Skeleton adjacente a leste (vermelho), Ghost a nordeste, Footmen longe a leste/nordeste | 5 |
| `14.05.27` | 3: Corrupted Ghost (**Alvo**), Muglex Clan Footman ×2 | Ghost adjacente ao norte (vermelho), Footmen adjacentes a noroeste e nordeste: 3 Criaturas ao redor | 5 |
| `14.05.40` | 2: Muglex Clan Footman (**Alvo**), Muglex Clan Footman | Footman adjacente a oeste (vermelho), Footman ~1 ao sul; vários corpos em volta; texto "You looted 3 corpses." | 0 (spender acabou de sair) |

Corpos com loot: o anel pontilhado branco-azulado aparece em `13.35.20` (recorte ampliado, antes do loot) e some em `13.35.24` (depois). Nas capturas inteiras, procurar candidatos em `14.05.27`/`14.05.40` (corpos ao sul do personagem); confirmar no recorte antes de usar como fixture. Se nenhuma captura inteira tiver um anel claro, a fixture positiva sai de `13.35.20` e a lacuna fica registrada para a validação no jogo (ticket 10).
