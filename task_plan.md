# Plano de Trabalho — Asterism 2.0 (v0.9.0+9 — Milestones 6, 7 & 8 Concluídas)

## 🎯 Meta Final
Consolidar as **Milestones 6, 7 e 8 (Issues #21, #22 e #23)** do Asterism 2.0 alinhadas ao molde de design **"Asterism Core — Workspace Shell"**:
1. **Milestone 6 (`v0.7.0+7` — Issue #21):** Scanner de runtimes no PC (`AcpRuntimeScanner`), transportes nativos `OllamaAcpTransport` e `ByokHttpAcpTransport`, persistência real `.asterism.db` em modo SQLite WAL com hot-swap seguro (`WorkspaceManager`) e tela inicial `WelcomeHubView`.
2. **Milestone 7 (`v0.8.0+8` — Issue #22):** Moldura completa `WorkspaceShellChrome` (TopBar `40px`, Paleta Global `Ctrl+K`, Sidebar `248px`, Taskbar `38px`, StatusBar `26px`, `FloatingUtilityDock`), diálogos de manipulação direta humana sem agente e `Time Machine` com reversão LIFO e cherry-pick protegido por FK Guard.
3. **Milestone 8 (`v0.9.0+9` — Issue #23):** View dedicada de Configurações em duas colunas (`SettingsWorkspaceView` — Página 3 do molde) com 4 abas (`Geral e Agente`, `Aparência` Dark/Light em tempo real, `Modelos BYOK` isolados em `credentials.json` com máscara `sk-...` e `Banco e armazenamento` com `VACUUM` seguro pausando watchers, Snapshots e Exportação JSON).

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):** [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).
- [x] **Milestone 2 (`M2: Ponte IPC & asterism-cli v0.2`):** [PR #14](https://github.com/StarEverbright3301/asterism/pull/14) (`3e36c75`).
- [x] **Milestone 3 (`M3: Motor de Layout & html_sandbox v0.3`):** [PR #15](https://github.com/StarEverbright3301/asterism/pull/15) (`d9423a5`).
- [x] **Milestone 4 (`M4: Olhos do Agente (Visao) & ACP v0.4`):** [PR #16](https://github.com/StarEverbright3301/asterism/pull/16) (`2686918`).
- [x] **Milestone 5 (`M5: Primitivas Espaciais & Grafos v0.5`):** [PR #18](https://github.com/StarEverbright3301/asterism/pull/18) (`767d11b`).
- [x] **Release `v0.6.0+6` (`Runtime ACP & Barra Rica do Composer`):** [PR #20](https://github.com/StarEverbright3301/asterism/pull/20) (`22d9aab`).
- [x] **Milestone 6 (`M6: Runtime Scanner, Persistência .asterism.db WAL & Welcome Hub v0.7`):** [PR #24](https://github.com/StarEverbright3301/asterism/pull/24) (`3c63abc`).
- [x] **Milestone 7 (`M7: Workspace Shell Chrome, Manipulação Direta & Time Machine FK Guard v0.8`):** [PR #25](https://github.com/StarEverbright3301/asterism/pull/25) (`3c3ab10`).
- [x] **Milestone 8 (`M8: View de Configurações Completa, BYOK & Manutenção SQLite v0.9`):** Issue #23 concluída e validada (`0.9.0+9`).

---

## 🚦 Fases de Execução — Milestone 8 (Issue #23 — v0.9.0+9)

- [x] **Fatia 8.1 — `SettingsWorkspaceView` em 2 Colunas & Aba `Geral e Agente` (com O Artífice)**
  - [x] Menu lateral de `240px` com busca local instantânea, botão `← Voltar ao workspace` e navegação entre as 4 abas.
  - [x] Seção `NOVAS THREADS DO AGENTE` (Agente padrão + Auto-Detectar no PC, chips de Modelo, Esforço de Raciocínio, Permissões e toggle `Confirmar antes de aplicar diff no grafo`).
  - [x] Seção `ORGANIZAÇÃO` (Pasta padrão `folder:*` e toggle de auto-layout do grafo).
- [x] **Fatia 8.2 — Aba `Aparência` (Dark/Light Real-Time) & Aba `Modelos BYOK` Mascarada (com O Artífice)**
  - [x] Alternância em tempo real entre `Escuro (#09090B)` e `Claro (#FAFAFA)`.
  - [x] Cofre BYOK (`OpenAI`, `Anthropic`, `Google Gemini` e endpoint `Ollama`) persistido exclusivamente em `~/.asterism/credentials.json` com máscara `sk-...`.
- [x] **Fatia 8.3 — Aba `Banco e armazenamento`: `VACUUM` Seguro, Snapshots & Exportação JSON (com O Artífice & O Auditor)**
  - [x] Compactação SQLite (`PRAGMA wal_checkpoint(TRUNCATE); VACUUM;`) sem `SQLITE_BUSY`, criação/restauração de Snapshots e exportação JSON.
  - [x] Auditado pel'O Auditor com **142/142 testes passando** e `dart analyze .` com 0 issues.
- [x] **Documentação, Versionamento `0.9.0+9` & Pull Request (com O Arquivista)**
  - [x] Bump de versão nos 4 pacotes do monorepo para `0.9.0+9` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md`, `README.md`, `task_plan.md` e `progress.md`.
  - [x] Commit, Push, Pull Request (`Closes #23`) e Merge na `main`.

---

### Tabela de Verificações — Release `v0.9.0+9` (#23)
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 16/16 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 67/67 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 8/8 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 51/51 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **142/142** | **0 issues** | **OK** | **✅ APROVADO** |
