# Plano de Trabalho — Asterism 2.0 (v0.6.0+6 — Inicialização do Runtime ACP, Config ACP CLI & Barra Rica do Composer)

## 🎯 Meta Final
Entregar a **Issue #19 (`[M5+] Inicializar Runtime ACP no Desktop App e Tela de Configuração de ACP CLI`)**:
1. Inicialização automática do runtime ACP completo (`EventSourcingManager`, `VisualInspectorService`, `IpcCommandDispatcher`, `AcpConfigStore` e `AcpAgentController`) no `AsterismApp`.
2. Configuração persistente de provedores ACP CLI (`~/.asterism/acp_config.json`) com modal `AcpSettingsDialog`, presets (`built_in`, `claude_code`, `gemini_cli`, `codex_cli`, `custom`) e transporte por subprocesso (`CliSubprocessAcpTransport`).
3. Barra rica do composer no `ChatDrawer`: Importar arquivo/contexto (`+`), Mencionar nó (`@`), Skills ontológicas (`/`), Query rápida no grafo e Seletores dinâmicos de Modelo e Nível de Raciocínio (`Reasoning Effort`).

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):** [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).
- [x] **Milestone 2 (`M2: Ponte IPC & asterism-cli v0.2`):** [PR #14](https://github.com/StarEverbright3301/asterism/pull/14) (`3e36c75`).
- [x] **Milestone 3 (`M3: Motor de Layout & html_sandbox v0.3`):** [PR #15](https://github.com/StarEverbright3301/asterism/pull/15) (`d9423a5`).
- [x] **Milestone 4 (`M4: Olhos do Agente (Visao) & ACP v0.4`):** [PR #16](https://github.com/StarEverbright3301/asterism/pull/16) (`2686918`).
- [x] **Milestone 5 (`M5: Primitivas Espaciais & Grafos v0.5`):** [PR #18](https://github.com/StarEverbright3301/asterism/pull/18) (`767d11b`).

---

## 🚦 Fases de Execução — Issue #19 (v0.6.0+6)

- [x] **Execução Cirúrgica & Fiscalização Implacável (com O Artífice & O Auditor)**
  - [x] **Implementação (`22d9aab` — #19):** Inicialização automática do runtime ACP em `apps/desktop_app/lib/main.dart`, modelos `AcpCliConfig`/`AcpConfigStore` e `CliSubprocessAcpTransport` em `packages/core_engine`, modal `AcpSettingsDialog` e barra rica do composer no `ChatDrawer` com `+`, `@`, `/`, query rápida e seletores de modelo/raciocínio.
- [x] **Documentação, Versionamento `0.6.0.1` (`0.6.0+6`) & Pull Request (com O Arquivista)**
  - [x] Bump de versão nos 4 pacotes do monorepo para `0.6.0+6` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md` e `README.md` documentando as novidades da `0.6.0+6` e a suíte de 111 testes automatizados.
  - [x] Abertura do Pull Request rico da Issue #19 (`Closes #19`).
  - [x] **🛑 GATE HUMANO 2:** Trava Anti-Merge ativada; entrega submetida para homologação do Pedro e d'O Maestro.

---

### Tabela de Verificações — Release `v0.6.0+6` (#19)
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 16/16 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 50/50 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 8/8 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 37/37 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **111/111** | **0 issues** | **OK** | **✅ APROVADO** |
