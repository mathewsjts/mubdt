# 04: Aba Healer completa e atalho ⌃⌥H

**What to build:** o jogador consegue ajustar tudo do Healer pela aba e controlá-lo de qualquer app. Na aba Healer, as Regras de cura podem ser reordenadas arrastando (a ordem é a prioridade), os cooldowns de cada Canal e o intervalo de leitura são editáveis, uma regra com hotkey inválida fica sinalizada, e há um aviso de que hotkeys numéricas só funcionam com o Chat Off. O atalho global ⌃⌥H liga e desliga o Healer, cada acionamento aparece no Log, e ⌃⌥P continua controlando só o Cavebot. Ver "App (SwiftUI)" em `../spec.md`.

**Blocked by:** 03 (Healer mínimo funcionando)

**Status:** resolved

- [x] Arrastar uma regra muda sua posição na lista e, portanto, sua prioridade; a nova ordem é salva.
- [x] Campos editáveis para o cooldown do Canal magia, do Canal poção e para o intervalo de leitura, salvos nas configurações.
- [x] Regra cuja hotkey não é aceita pelo parser de hotkeys aparece sinalizada na lista.
- [x] Aviso visível perto das hotkeys: números só funcionam com o Chat Off.
- [x] ⌃⌥H liga/desliga o Healer de qualquer app, sem o Tibia receber a tecla; cada acionamento aparece no Log.
- [x] ⌃⌥P não altera o estado do Healer.

## Comments

- 2026-10-24: Implementado na branch de integração `feature/healer`, commits 6178294 (arrastar regras, cooldowns e intervalo, hotkey inválida, aviso do Chat Off, ⌃⌥H; GlobalHotKey por id para ⌃⌥P não disparar o Healer). Testes: `swift test` (54), `swift build` e `scripts/build-app.sh` passando. Validação no jogo fica para o ticket 06.
