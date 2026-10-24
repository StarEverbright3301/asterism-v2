# Diário de Bordo & Progresso (progress.md)

## Sessão: Asterism 2.0 — Issue #19 (`v0.6.0+6`: Runtime ACP, Config ACP CLI & Barra Rica do Composer)
- **Data/Hora:** 2026-10-24T15:36:00-03:00
- **Branch Ativa:** `feat/#19-acp-cli-settings-and-runtime-init`
- **Regente Supremo:** O Maestro (`the-maestro`)
- **Guardião:** O Arquivista (`the-archivist`)

---

## Log de Ações Realizadas
1. **Milestones 1 a 5 (`v0.1.0+1` a `v0.5.0+5`) — Concluídas e Integradas à `main`:**
   - M1 (`efd5c19`), M2 (`3e36c75`), M3 (`d9423a5`), M4 (`2686918`) e M5 (`767d11b` — PR #18).
2. **Implementação e Auditoria da Issue #19 (`22d9aab`):**
   - Inicializado o runtime ACP completo no `AsterismApp` (`apps/desktop_app/lib/main.dart`).
   - Implementados `AcpCliConfig`, `AcpConfigStore` (`~/.asterism/acp_config.json`), `CliSubprocessAcpTransport` (`packages/core_engine`) e `AcpSettingsDialog` (`apps/desktop_app`).
   - Implementada a barra rica do composer no `ChatDrawer` com importação de contexto (`+`), menção a nós (`@`), catálogo de skills (`/`), query rápida no grafo e seletores de modelo e nível de raciocínio (`Reasoning Effort`).
   - Auditado pel'O Auditor com **111/111 testes verdes** e `dart analyze .` com 0 issues.
3. **Consolidação da Release `v0.6.0+6` (O Arquivista):**
   - Bump de versão nos 4 pacotes (`cli_protocol`, `core_engine`, `asterism_cli`, `desktop_app`) para `0.6.0+6` (`tester_version: 1`).
   - Atualização de `CHANGELOG.md` e `README.md` documentando a configuração de ACP CLI, a barra rica do composer e a suíte expandida para 111 testes.
   - Commit documental e abertura do Pull Request da Issue #19 (`Closes #19`).
