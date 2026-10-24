# 05: Seleção manual das barras e diagnóstico

**What to build:** quando a detecção automática das barras falha (layout de cliente diferente, outra escala), o jogador seleciona as barras de HP e Mana à mão na aba Calibração, no mesmo estilo de "Área do jogo". As áreas selecionadas são salvas e passam a ter prioridade sobre a detecção automática, e a leitura ao vivo confirma o resultado. O "Salvar diagnóstico" passa a incluir HP % e Mana % lidos e as áreas das barras, para investigar leituras erradas. Ver "Configuração" e "App (SwiftUI)" em `../spec.md`.

**Blocked by:** 02 (leitura de HP e Mana)

**Status:** resolved

- [x] Modo de seleção manual das barras de HP e Mana na aba Calibração.
- [x] As áreas selecionadas são salvas nas configurações globais e usadas no lugar da detecção automática; é possível limpá-las e voltar ao automático.
- [x] A leitura ao vivo na Calibração reflete as áreas manuais.
- [x] "Salvar diagnóstico" inclui HP %, Mana % e as áreas das barras (detectadas ou manuais).

## Comments

- 2026-10-24: Implementado na branch de integração `feature/healer`, commits b1aa4e4 (seleção manual das barras, BotConfig.vitalsAreas, diagnóstico com HP/Mana e áreas); leitura ao vivo com só o Healer ligado em 0f89db0. Testes: `swift test` (54), `swift build` e `scripts/build-app.sh` passando. Validação no jogo fica para o ticket 06.
