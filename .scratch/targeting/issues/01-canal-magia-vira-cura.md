# 01: Prefactor: o Canal "Magia" do Healer vira "Cura"

**What to build:** o Canal das magias de cura do Healer passa a aparecer como **Cura** na aba Healer, no Log e no README, porque o Targeting vai trazer o Canal **ataque** e "Magia" ficaria ambíguo. O valor salvo nas configurações continua o mesmo, para configurações antigas abrirem iguais. Ver "Canal" em `../spec.md` e o `GLOSSARY.md`.

**Blocked by:** None (can start immediately)

**Status:** resolved

- [x] Rótulo do Canal, textos de ajuda ("Cooldown Magia"), linhas do Log e README dizem "Cura" onde hoje dizem "Magia" como nome de Canal.
- [x] Uma configuração salva antes da mudança abre com as mesmas regras e Canais.
- [x] `swift test` e o build do app passam.

## Comments

- 2026-10-24: Implementado na branch `targeting/01-canal-cura`, commit 8976186: `HealChannel.spell.label` vira "Cura"; "Cooldown Cura" e textos de ajuda na aba Healer, exemplo do Log e README atualizados. O valor salvo continua `spell` (e `spellCooldown`); novo teste `configSavedBeforeTheCuraRenameOpensWithTheSameRulesAndChannels` cobre a configuração antiga, `healingChannelIsCalledCura` e `ruleSummaryWritesThresholdsAsTyped` cobrem o rótulo e a linha do Log. Testes: `swift test` (57), `swift build` e `scripts/build-app.sh` passando. `docs/design/claude-design-prompt.md` ainda cita "Magia" (prompt histórico, não alterado).
