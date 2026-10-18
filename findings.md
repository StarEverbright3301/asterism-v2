# Descobertas Técnicas & Arquitetura (findings.md) — Asterism 2.0 (Milestone 1)

## 1. Topologia de Monorepo e Acoplamento Zero
- **Estrutura:**
  - `packages/cli_protocol`: Pacote Dart puro contendo DTOs tipados e schemas de comando IPC JSON. Não depende de Flutter nem de SQLite.
  - `packages/core_engine`: Pacote Dart puro para gerenciar o SQLite agnóstico, grafo relacional, streams reativas e event sourcing.
  - `apps/desktop_app`: Aplicação Flutter Desktop voltada para o Windows, provendo o Shell visual em estado zero (`WorkspaceCanvas` + `ChatDrawer`).
- **Benefício:** Permite testar o micro-kernel (`core_engine`) de forma ultra-rápida via testes unitários headless com banco in-memory (`:memory:`), sem depender da inicialização de widgets Flutter ou canais de plataforma.

## 2. Grafo Agnóstico em SQLite (5 Tabelas)
- O modelo relacional do Asterism 2.0 rejeita esquemas fixos e suporta ontologias dinâmicas com 5 tabelas:
  1. `schemas`: Contratos de campos dinâmicos (`string`, `number`, `boolean`, `enum`, `svg_path`, etc.).
  2. `nodes`: Entidades atômicas com metadados livres (`data_json`) e corpo textual (`content_md`).
  3. `edges`: Conexões semânticas entre nós, coordenadas de mapas 2D (`x, y`), ordenação temporal (`order`) e drill-down fractal (`drill_down_node`).
  4. `views`: Árvores de layout JSON reativas projetadas no Canvas.
  5. `events_log`: Log de auditoria atômico com snapshots de estado anterior e posterior.
- **Integridade Referencial:**
  - `PRAGMA foreign_keys = ON;` ativado em todas as conexões SQLite.
  - Arestas declaram `ON DELETE CASCADE` tanto para `source_id` quanto para `target_id`. Se um nó é apagado, suas arestas são expurgadas automaticamente sem órfãos.

## 3. Event Sourcing & Snapshots
- Cada mutação transacional gera um registro em `events_log`.
- `undo(steps)` opera no padrão LIFO:
  - Criação de nó -> desfaz executando deleção atômica (e cascateando edges).
  - Remoção de nó -> desfaz reinserindo nó e reatachando edges.
  - Patch de nó -> desfaz restaurando os campos exatos do `before_state_json`.
- Snapshots nomeados são serializados diretamente no SQLite, permitindo restaurações idempotentes e completas de qualquer ponto do grafo sob demanda do usuário ou do agente.
