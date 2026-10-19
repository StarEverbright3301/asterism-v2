# Plano de Trabalho — Asterism 2.0 (Milestone 4: Olhos do Agente & ACP v0.4)

## 🎯 Meta Final
Entregar a **Milestone 4 (`M4: Olhos do Agente (Visao) & ACP (v0.4)`)** contemplando as Issues **#9** e **#10**: ferramenta de captura visual anotada (`asterism-cli inspect screenshot --annotate`) com diagnóstico automático de anomalias espaciais (`PanelTelemetry`, `TelemetryReport`, `VisualInspectorService`, `InspectablePanelBoundary` e `VisualAnnotationOverlay`), e integração do chat lateral via protocolo ACP guiado pelo `SYSTEM_PROMPT.md` ontológico (`AcpAgentController`, `OntologicalPromptParser`, `OntologicalAcpTransport`) com Loop Obrigatório de Visão.

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):**
  - Issues #1, #2 e #3 implementadas, auditadas (32/32 testes verdes) e integradas à `main` via [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).
- [x] **Milestone 2 (`M2: Ponte IPC & asterism-cli v0.2`):**
  - Issues #4 e #5 implementadas, auditadas (59/59 testes verdes) e integradas à `main` via [PR #14](https://github.com/StarEverbright3301/asterism/pull/14) (`3e36c75`).
- [x] **Milestone 3 (`M3: Motor de Layout & html_sandbox v0.3`):**
  - Issues #6, #7 e #8 implementadas, auditadas (79/79 testes verdes) e integradas à `main` via [PR #15](https://github.com/StarEverbright3301/asterism/pull/15) (`d9423a5`).

---

## 🚦 Fases de Execução — Milestone 4 (v0.4)

- [x] **Ato I: Mapeamento Arquitetural & Fatiamento Vertical (Milestone 4)**
  - [x] Sincronização da branch `main` pós-merge do PR #15 e criação da branch de release `feat/milestone-4-vision-and-acp`.
  - [x] Convocação de 🏛️ **O Reitor (`the-rector`)** para desenho arquitetural das 2 fatias das Issues #9 e #10.
  - [x] **🛑 GATE HUMANO 1 APROVADO:** Pedro deu "OK" explícito para execução das fatias da Milestone 4.

- [x] **Ato II & III: Execução Cirúrgica & Fiscalização Implacável (com O Artífice & O Auditor)**
  - [x] **Fatia 4.1 (`5bb681b` — #9):** Ferramenta de Captura Visual (`asterism-cli inspect screenshot --annotate`) e Telemetria (`PanelTelemetry`, `TelemetryReport` em `packages/cli_protocol`, `VisualInspectorService` com encoder PNG RFC 2083 nativo em Dart, renderização de caixas delimitadoras e badges `[#view_id | LxA]` com fonte bitmap 5x7, detecção automática de painéis espremidos `< 180px` e `text_overflow` em `ui_warnings`, além de `InspectablePanelBoundary` com `RepaintBoundary` e `VisualAnnotationOverlay` em `apps/desktop_app`).
  - [x] **Fatia 4.2 (`7950afe` — #10):** Integração do Chat com Protocolo ACP e System Prompt Ontológico (`SYSTEM_PROMPT.md` na raiz + `AsterismSystemPrompt`, `OntologicalPromptParser`, `AcpAgentController` e `OntologicalAcpTransport` decompondo instruções naturais nos 4 átomos `schemas`, `nodes`, `edges`, `views` e executando automaticamente o Loop Obrigatório de Visão `inspect.screenshot --annotate` antes de responder ao usuário, conectado ao `ChatDrawer`).

- [x] **Ato IV: Documentação, Versionamento `0.4.0.1` & Pull Request (com O Arquivista)**
  - [x] Bump de versão em todo o monorepo para `0.4.0+4` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md` e `README.md` documentando o domínio `inspect`, o `SYSTEM_PROMPT.md`, o controlador ACP com Loop Obrigatório de Visão e a suíte de 95 testes automatizados.
  - [x] Abertura do Pull Request rico da Milestone 4 com diretivas de fechamento (`Closes #9`, `Closes #10`).
  - [x] **🛑 GATE HUMANO 2:** Trava Anti-Merge ativada; entrega submetida para homologação do Pedro e d'O Maestro.

---

### Tabela de Verificações da Milestone 4
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 16/16 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 45/45 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 8/8 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 26/26 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **95/95** | **0 issues** | **OK** | **✅ APROVADO** |
