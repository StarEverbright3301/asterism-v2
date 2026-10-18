# Plano de Trabalho — Milestone 1: Micro-Kernel & Grafo SQLite (v0.1)

## 🎯 Meta Final
Consolidar e homologar a primeira entrega do Asterism 2.0 (Zero-State Agentic Canvas & Malleable Software Engine): monorepo estruturado, shell zero-state receptivo, banco SQLite agnóstico com 5 tabelas relacionais, integridade referencial com deleção em cascata, streams reativas e sistema de event sourcing para undo/redo atômico e snapshots (#1, #2, #3).

---

## 🚦 Fases de Execução & Status

- [x] **Ato 0: Refundação Arquitetural do Asterism 2.0**
  - Definição da visão de Software Maleável orientado a Agentes de IA.
  - Arquivamento do repositório legado como `asterism-legacy`.
  - Inicialização do novo repositório `asterism` com 5 milestones e 12 issues estruturadas.
- [x] **Ato I: Especificação & Parecer Arquitetural**
  - Laudo e arquitetura de referência elaborados pel'O Reitor (`the-rector`).
  - Desenho do schema relacional de 5 tabelas e do protocolo IPC envelope.
- [x] **Ato II: Execução Cirúrgica por Fatias Verticais (com O Artífice)**
  - [x] **Fatia 1.1 (#1):** Setup do Monorepo (`packages/cli_protocol`, `packages/core_engine`, `apps/desktop_app`) e Shell Zero-State (`WorkspaceCanvas` + `ChatDrawer`). (`✅ APROVADO`)
  - [x] **Fatia 1.2 (#2):** Banco Grafo-Relacional em SQLite (5 tabelas: `schemas`, `nodes`, `edges`, `views`, `events_log`), integridade referencial `PRAGMA foreign_keys = ON;`, `ON DELETE CASCADE` e Streams reativas em tempo real. (`✅ APROVADO`)
  - [x] **Fatia 1.3 (#3):** Sistema de Event Sourcing para Undo/Redo Atômico LIFO e gerenciamento transacional de Snapshots nomeados persistidos no SQLite. (`✅ APROVADO`)
- [x] **Ato III: Fiscalização Implacável (com O Auditor)**
  - Validação factual com `dart format` (100% limpo em 19 arquivos).
  - Validação factual com `dart analyze` (0 erros / 0 warnings em todo o monorepo).
  - Validação factual de testes unitários e de widgets (32/32 testes verdes).
- [ ] **Ato IV: Consolidação, Versionamento e Pull Request Rico (com O Arquivista)**
  - [x] Bump de versão em `apps/desktop_app`, `packages/core_engine` e `packages/cli_protocol` para `0.1.0+1` (`tester_version: 1`).
  - [x] Criação do `CHANGELOG.md` documentando a Milestone 1.
  - [x] Higienização de arquivos não versionados e atualização do `.gitignore`.
  - [ ] Commit padronizado: `chore(release): milestone 1 — micro-kernel e grafo sqlite v0.1.0+1`.
  - [ ] Push da branch `feat/milestone-1-microkernel-sqlite-graph` para o GitHub.
  - [ ] Abertura do Pull Request rico vinculando `#1`, `#2`, `#3` no GitHub.
  - [ ] Devolução formal do relatório para O Maestro (`the-maestro`).

---

### Tabela de Verificações da Milestone 1
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 5/5 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 21/21 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 6/6 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **32/32** | **0 issues** | **OK** | **✅ APROVADO** |
