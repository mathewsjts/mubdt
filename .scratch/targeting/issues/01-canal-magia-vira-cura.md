# 01: Prefactor: o Canal "Magia" do Healer vira "Cura"

**What to build:** o Canal das magias de cura do Healer passa a aparecer como **Cura** na aba Healer, no Log e no README, porque o Targeting vai trazer o Canal **ataque** e "Magia" ficaria ambíguo. O valor salvo nas configurações continua o mesmo, para configurações antigas abrirem iguais. Ver "Canal" em `../spec.md` e o `GLOSSARY.md`.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Rótulo do Canal, textos de ajuda ("Cooldown Magia"), linhas do Log e README dizem "Cura" onde hoje dizem "Magia" como nome de Canal.
- [ ] Uma configuração salva antes da mudança abre com as mesmas regras e Canais.
- [ ] `swift test` e o build do app passam.
