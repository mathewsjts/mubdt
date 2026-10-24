# Design da interface

A interface do MUBDT foi desenhada uma vez no Claude Design, a partir do prompt em [claude-design-prompt.md](claude-design-prompt.md):

- Canvas (telas claro/escuro, estados, handoff para SwiftUI): https://claude.ai/code/artifact/1ec84387-abcf-4760-846d-c9bdac2032c9

O canvas é histórico. A fonte da verdade é o código em `Sources/MUBDT/DesignSystem/` e a skill `.claude/skills/mubdt-ui/`, que diz como criar e mudar telas e módulos sem voltar ao Claude Design.
