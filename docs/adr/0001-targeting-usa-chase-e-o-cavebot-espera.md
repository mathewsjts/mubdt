# O Targeting não anda: usa o Chase do Tibia, e o Cavebot espera por ele

O Targeting ataca clicando na Criatura na Battle List e deixa o modo **Chase Opponent** do próprio Tibia levar o personagem até o Alvo e acompanhá-lo; o bot nunca anda durante uma luta. Enquanto o Targeting tem trabalho (um Alvo, uma Criatura não ignorada ou um Corpo com loot), o Cavebot não clica no minimapa, e o tempo parado não conta para pular o waypoint. A alternativa era o bot andar até o Alvo com o próprio A*, que daria controle total da distância, mas exigiria rastrear criaturas que se movem entre frames e brigaria com o Chase do cliente, que já resolve isso. A única caminhada do Targeting é a curta até um Corpo com loot depois da luta.

## Consequences

- O README precisa pedir o Chase ligado; sem ele, Criaturas a distância nunca perdem HP e acabam ignoradas pela regra dos 10 s.
- Criaturas que o Chase não alcança (porta, outra criatura no caminho) são tratadas pela regra de "sem dano em 10 s", não por pathfinding do bot.
