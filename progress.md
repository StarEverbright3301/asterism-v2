# Diário de Bordo & Progresso (progress.md)

## Sessão: Asterism 2.0 — Milestones 6, 7 & 8 (`v0.7.0+7` a `v0.9.0+9`)
- **Data/Hora:** 2026-10-31T02:45:00-03:00
- **Branch Ativa:** `feat/#23-full-settings-view-byok-and-db-maintenance` (integrada à `main`)
- **Regente Supremo:** O Maestro (`the-maestro`)
- **Guardião:** O Arquivista (`the-archivist`)

---

## Log de Ações Realizadas
1. **Milestones 1 a 5 (`v0.1.0+1` a `v0.5.0+5`) e Release `v0.6.0+6` — Concluídas:**
   - M1 (`efd5c19`), M2 (`3e36c75`), M3 (`d9423a5`), M4 (`2686918`), M5 (`767d11b` — PR #18) e `v0.6.0+6` (`22d9aab` — PR #20).
2. **Milestone 6 (`v0.7.0+7` — Issue #21 / PR #24 — `3c63abc`):**
   - Implementados `AcpRuntimeScanner`, `OllamaAcpTransport`, `ByokHttpAcpTransport`, `AcpCredentialsStore` (`~/.asterism/credentials.json`), `WorkspaceManager` com persistência `.asterism.db` em modo SQLite WAL + 4 *Starter Presets* e a tela inicial `WelcomeHubView` com `AsterismTokens`.
   - Validada com 130/130 testes verdes e integrada à `main`.
3. **Milestone 7 (`v0.8.0+8` — Issue #22 / PR #25 — `3c3ab10`):**
   - Implementada a moldura `WorkspaceShellChrome` (`AsterismTopBar` 40px, `CommandPaletteDialog` `Ctrl+K`, `NodeExplorerSidebar` 248px, `WorkspaceTaskbar` 38px, `WorkspaceStatusBar` 26px, `FloatingUtilityDock`), diálogos de manipulação direta humana (`QuickNodeDialog`, `QuickSchemaDialog`, `QuickViewManagerDialog`), card `PREVIEW` no grafo e `Time Machine` com `revertToEvent` (LIFO) e `cherryPickRevertEvent` (FK Guard).
   - Validada com 137/137 testes verdes e integrada à `main`.
4. **Milestone 8 (`v0.9.0+9` — Issue #23):**
   - Implementada a `SettingsWorkspaceView` em duas colunas (Página 3 do molde *Asterism Core — Workspace Shell*) com as 4 categorias: `Geral e Agente` (auto-detecção no PC, chips de modelo, raciocínio, permissões, confirmação de diff e pasta padrão), `Aparência` (Dark/Light em tempo real), `Modelos BYOK` (isolamento em `credentials.json` + máscara `sk-...`) e `Banco e armazenamento` (`VACUUM` seguro pausando watchers, Snapshots e Exportação JSON).
   - Auditada pel'O Auditor com **142/142 testes verdes** (`16` em `cli_protocol`, `67` em `core_engine`, `8` em `asterism_cli`, `51` em `desktop_app`) e `dart analyze .` com 0 issues.
   - Versão atualizada para `0.9.0+9` nos 4 pacotes, documentação (`CHANGELOG.md`, `README.md`, `task_plan.md`, `progress.md`) consolidada, PR criado e integrado à `main`.
