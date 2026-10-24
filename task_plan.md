# Plano de Trabalho — Asterism 2.0 (Milestone 5: Primitivas Espaciais & Grafos v0.5)

## 🎯 Meta Final
Entregar a **Milestone 5 (`M5: Primitivas Espaciais & Grafos (v0.5)`)** contemplando as Issues **#11** e **#12** e concluindo integralmente o roadmap M1–M5 do Asterism 2.0: primitiva `SpatialCanvasPrimitive` com mapas 2D procedurais em `InteractiveViewer`, pinos posicionados via coordenadas normalizadas (`meta.x`, `meta.y`) e navegação fractal (*drill-down*) com *breadcrumbs*; barramento reativo `WorkspaceSelectionScope`; primitivas `GraphCanvasPrimitive` (grafos direcionados com layout determinístico BFS `hierarchical` e `radial` em $O(V + E)$ para 100+ nós e glifos `SvgPathPreview`) e `AxisTrackPrimitive` (linhas do tempo em *swimlanes* ordenadas por propriedade temporal); além da decomposição ontológica completa do caso de uso **"Kyralin"**.

---

## 🚦 Histórico Consolidado (Milestones Concluídas)
- [x] **Milestone 1 (`M1: Micro-Kernel & Grafo SQLite v0.1`):**
  - Issues #1, #2 e #3 implementadas, auditadas (32/32 testes verdes) e integradas à `main` via [PR #13](https://github.com/StarEverbright3301/asterism/pull/13) (`efd5c19`).
- [x] **Milestone 2 (`M2: Ponte IPC & asterism-cli v0.2`):**
  - Issues #4 e #5 implementadas, auditadas (59/59 testes verdes) e integradas à `main` via [PR #14](https://github.com/StarEverbright3301/asterism/pull/14) (`3e36c75`).
- [x] **Milestone 3 (`M3: Motor de Layout & html_sandbox v0.3`):**
  - Issues #6, #7 e #8 implementadas, auditadas (79/79 testes verdes) e integradas à `main` via [PR #15](https://github.com/StarEverbright3301/asterism/pull/15) (`d9423a5`).
- [x] **Milestone 4 (`M4: Olhos do Agente (Visao) & ACP v0.4`):**
  - Issues #9 e #10 implementadas, auditadas (95/95 testes verdes) e integradas à `main` via [PR #16](https://github.com/StarEverbright3301/asterism/pull/16) (`2686918`).

---

## 🚦 Fases de Execução — Milestone 5 (v0.5)

- [x] **Ato I: Mapeamento Arquitetural & Fatiamento Vertical (Milestone 5)**
  - [x] Sincronização da branch `main` pós-merge do PR #16 e criação da branch de release `feat/milestone-5-spatial-and-graphs`.
  - [x] Convocação de 🏛️ **O Reitor (`the-rector`)** para desenho arquitetural das 2 fatias das Issues #11 e #12.
  - [x] **🛑 GATE HUMANO 1 APROVADO:** Pedro deu "OK" explícito para execução das fatias da Milestone 5.

- [x] **Ato II & III: Execução Cirúrgica & Fiscalização Implacável (com O Artífice & O Auditor)**
  - [x] **Fatia 5.1 (`105f09c` — #11):** Primitiva `SpatialCanvasPrimitive` (`apps/desktop_app/lib/ui/primitives/spatial_canvas_primitive.dart`) com mapas 2D SVG procedurais em `InteractiveViewer` (pan/zoom), pinos posicionados pelas coordenadas normalizadas `meta.x` e `meta.y` (`0.0`..`1.0`), drill-down fractal para sub-mapas (`drill_down_node`) com histórico de navegação (`breadcrumbs`), e barramento reativo `WorkspaceSelectionScope` (`apps/desktop_app/lib/ui/layout/workspace_selection_scope.dart`) sincronizando cliques em pinos com `PropertyInspectorPrimitive` e `RichBufferPrimitive`.
  - [x] **Fatia 5.2 (`f05f130` — #12):** Primitivas `GraphCanvasPrimitive` (`apps/desktop_app/lib/ui/primitives/graph_canvas_primitive.dart`, grafos direcionados com layout determinístico BFS `hierarchical` e `radial` em $O(V + E)$ para 100+ nós e glifos vetoriais `SvgPathPreview` dentro dos cards dos nós) e `AxisTrackPrimitive` (`apps/desktop_app/lib/ui/primitives/axis_track_primitive.dart`, linhas do tempo em *swimlanes* ordenadas por propriedade temporal com rolagem fluida), além da decomposição ontológica completa do caso de uso **"Kyralin"** em `OntologicalAcpTransport` (`packages/core_engine/lib/acp/acp_agent_controller.dart`).

- [x] **Ato IV: Documentação, Versionamento `0.5.0.1` & Pull Request (com O Arquivista)**
  - [x] Bump de versão em todo o monorepo para `0.5.0+5` (`tester_version: 1`).
  - [x] Atualização de `CHANGELOG.md` e `README.md` documentando as primitivas `spatial_canvas`, `graph_canvas`, `axis_track`, o barramento `WorkspaceSelectionScope`, o caso de uso **"Kyralin"**, a suíte de 102 testes automatizados e a conclusão integral das 5 Milestones (M1 a M5).
  - [x] Abertura do Pull Request rico da Milestone 5 com diretivas de fechamento (`Closes #11`, `Closes #12`).
  - [x] **🛑 GATE HUMANO 2:** Trava Anti-Merge ativada; entrega submetida para homologação do Pedro e d'O Maestro.

---

### Tabela de Verificações da Milestone 5 (100% Roadmap M1–M5 Concluído)
| Pacote / Módulo | Testes Passando | Análise Estática | Formatação | Status |
|---|---|---|---|---|
| `packages/cli_protocol` | 16/16 | 0 issues | OK | ✅ 100% Verde |
| `packages/core_engine` | 45/45 | 0 issues | OK | ✅ 100% Verde |
| `tools/asterism_cli` | 8/8 | 0 issues | OK | ✅ 100% Verde |
| `apps/desktop_app` | 33/33 | 0 issues | OK | ✅ 100% Verde |
| **Total Monorepo** | **102/102** | **0 issues** | **OK** | **✅ APROVADO** |
