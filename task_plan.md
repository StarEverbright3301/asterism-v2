# Plano de Trabalho — Asterism 2.0 (Milestone 3: Motor de Layout & html_sandbox v0.3)

## 🎯 Meta Final
Entregar a **Milestone 3 (`M3: Motor de Layout & html_sandbox (v0.3)`)** contemplando as Issues **#6**, **#7** e **#8**: motor recursivo JSON-to-Widget (`LayoutNodeRenderer`, `SplitPrimitive` e `TabsPrimitive` com preservação de estado e colapso responsivo), primitivas base `RichBufferPrimitive` e `PropertyInspectorPrimitive` (com parser e renderizador vetorial `SvgPathPreview`), e `HtmlSandboxPrimitive` isolada com injeção da ponte bidirecional JS `window.asterism` e comando CLI `view mount-html`.

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):**
  - Issues #1, #2 e #3 implementadas, auditadas (32/32 testes verdes) e integradas à `main` via [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).
- [x] **Milestone 2 (`M2: Ponte IPC & asterism-cli v0.2`):**
  - Issues #4 e #5 implementadas, auditadas (59/59 testes verdes) e integradas à `main` via [PR #14](https://github.com/StarEverbright3301/asterism/pull/14) (`3e36c75`).

---

## 🚦 Fases de Execução — Milestone 3 (v0.3)

- [x] **Ato I: Mapeamento Arquitetural & Fatiamento Vertical (Milestone 3)**
  - [x] Sincronização da branch `main` pós-merge do PR #14 e criação da branch de release `feat/milestone-3-layout-engine-and-sandbox`.
  - [x] Convocação de 🏛️ **O Reitor (`the-rector`)** para desenho arquitetural das 3 fatias das Issues #6, #7 e #8.
  - [x] **🛑 GATE HUMANO 1 APROVADO:** Pedro deu "OK" explícito para execução das fatias da Milestone 3.

- [x] **Ato II & III: Execução Cirúrgica & Fiscalização Implacável (com O Artífice & O Auditor)**
  - [x] **Fatia 3.1 (`506d1dd` — #6):** Motor JSON-to-Widget recursivo (`LayoutNode`, `LayoutNodeRenderer`, `SplitPrimitive` com persistência de `ratio` no SQLite e colapso responsivo `< 768px`, e `TabsPrimitive` com preservação de estado/foco via `IndexedStack` e `KeyedSubtree`).
  - [x] **Fatia 3.2 (`4fe2ae5` — #7):** Primitivas Base `RichBufferPrimitive` (editor Markdown com debounce, blindagem de cursor e menções `@`) e `PropertyInspectorPrimitive` (fichas dinâmicas + renderizador vetorial `SvgPathPreview` com `CustomPainter`).
  - [x] **Fatia 3.3 (`650db69` — #8):** Primitiva `HtmlSandboxPrimitive` + ponte bidirecional JS `AsterismJsBridge` (`window.asterism` conectando `nodes`, `edges`, `view` ao `IpcCommandDispatcher`) + banner de contenção de erros JS + comando `asterism-cli view mount-html`.

- [x] **Ato IV: Documentação, Versionamento `0.3.0.1` & Pull Request (com O Arquivista)**
  - [x] Bump de versão em todo o monorepo para `0.3.0+3` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md` e `README.md` documentando o motor de layout recursivo, primitivas, bridge JS, comando `view mount-html` e 79 testes automatizados.
  - [x] Abertura do Pull Request rico da Milestone 3 com diretivas de fechamento (`Closes #6`, `Closes #7`, `Closes #8`).
  - [x] **🛑 GATE HUMANO 2:** Trava Anti-Merge ativada; entrega submetida para homologação do Pedro e d'O Maestro.

---

### Tabela de Verificações da Milestone 3
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 13/13 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 40/40 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 6/6 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 20/20 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **79/79** | **0 issues** | **OK** | **✅ APROVADO** |
