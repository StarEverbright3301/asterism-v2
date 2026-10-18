# Plano de Trabalho — Asterism 2.0 (Milestone 2: Ponte IPC & asterism-cli v0.2)

## 🎯 Meta Final
Entregar a **Milestone 2 (`M2: Ponte IPC & asterism-cli (v0.2)`)** contemplando as Issues **#4** e **#5**: servidor IPC WebSocket local (`127.0.0.1:49152`), descoberta via `~/.asterism/runtime.json`, despachante de comandos acoplado ao `core_engine` e executável `asterism-cli` com suporte a `--stdin`, envelope JSON e códigos de saída POSIX (`0`, `1`, `2`).

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):**
  - Issues #1, #2 e #3 implementadas, auditadas (32/32 testes verdes) e integradas à `main` via [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).

---

## 🚦 Fases de Execução — Milestone 2 (v0.2)

- [x] **Ato I: Mapeamento Arquitetural & Fatiamento Vertical (Milestone 2)**
  - [x] Sincronização da branch `main` pós-merge do PR #13 e limpeza de branches locais da M1.
  - [x] Convocação de 🏛️ **O Reitor (`the-rector`)** para desenho técnico e fatiamento vertical atômico das Issues #4 e #5.
  - [x] **🛑 GATE HUMANO 1 APROVADO:** Pedro deu "OK" explícito para iniciar a execução das 3 fatias da Milestone 2.

- [x] **Ato II & III: Execução Cirúrgica & Fiscalização Implacável (com O Artífice & O Auditor)**
  - [x] **Fatia 2.1 (`feat/#4-embedded-ipc-server`):** Contratos `CommandRequest` / `RuntimeInfo` (`cli_protocol`) e `IpcCommandDispatcher` (`core_engine`) — Issue #4 (Auditada e aprovada pel'O Auditor, 53/53 testes verdes, commit `75472f5`).
  - [x] **Fatia 2.2 (`feat/#4-embedded-ipc-server`):** `IpcServer` WebSocket local (`127.0.0.1:49152` com fallback efêmero), `~/.asterism/runtime.json` e acoplamento no `apps/desktop_app` — Issue #4 (Auditada e aprovada pel'O Auditor, 56/56 testes verdes, commit `cbd678e`).
  - [x] **Fatia 2.3 (`feat/#5-asterism-cli-tool`):** Ferramenta `tools/asterism_cli` com suporte a `--stdin`, 5 domínios, envelope JSON e códigos POSIX (`0`, `1`, `2`) — Issue #5 (Auditada e aprovada pel'O Auditor, 59/59 testes verdes, commit `49215f0`).

- [x] **Ato IV: Documentação, Versionamento `0.2.0.1` & Pull Request (com O Arquivista)**
  - [x] Bump de versão em todo o monorepo para `0.2.0+2` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md` e `README.md` documentando detalhadamente a Milestone 2 e o uso do `asterism-cli`.
  - [x] Abertura do Pull Request rico da Milestone 2 com vínculos de encerramento (`Closes #4`, `Closes #5`).
  - [x] **🛑 GATE HUMANO 2:** Trava Anti-Merge ativada; entrega submetida para homologação do Pedro e d'O Maestro.

---

### Tabela de Verificações da Milestone 2
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 9/9 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 40/40 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 7/7 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 3/3 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **59/59** | **0 issues** | **OK** | **✅ APROVADO** |
