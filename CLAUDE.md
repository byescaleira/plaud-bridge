@AGENTS.md
@docs/constitution.md

## Claude Code

- **Plugin:** `.claude/settings.json` liga o `byescaleira-workspace@byescaleira-workspace`.
- **Skills:** `sdd` para o processo, `byescaleira-sdd` para o código Swift, `github` para push e PR.
- **Revisores:** `/byescaleira-workspace:review` com segurança em toda fase, porque o projeto lida com credenciais e criptografia.
- **Permissões:** `git push`, `ssh` e `scp` perguntam; leitura de `.env`, `secrets/`, `*.pem` e `*.p8` é negada. A regra `mcp__claude_ai_*` tira da conversa as ferramentas dos conectores da conta do Claude, como as do e-mail e da agenda.
