# Changelog — Asterism 2.0

Todas as alterações notáveis neste projeto serão documentadas neste arquivo.
O formato é baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e este projeto adere ao [Versionamento Semântico](https://semver.org/lang/pt-BR/).

---

## [0.1.0] - 2026-10-18

### 🎯 Milestone 1: Micro-Kernel & Grafo SQLite (v0.1)

Primeiro release da refundação do Asterism 2.0 como um **Motor de Software Maleável (Malleable Software Engine)** e Canvas Agêntico em Estado Zero (*Zero-State Agentic Canvas*).

#### Adicionado
- **Setup do Monorepo Modular (#1):**
  - Estrutura de pacotes desacoplados: `packages/cli_protocol` (protocolo IPC), `packages/core_engine` (banco e regras de grafo) e `apps/desktop_app` (shell Flutter Desktop).
  - DTO `CommandEnvelope` no `cli_protocol` para comunicação IPC padronizada em JSON `snake_case` com envelope de sucesso e erro.
- **Shell Zero-State Flutter Desktop (#1):**
  - Componente `WorkspaceCanvas` puramente receptivo, sem views fixas ou elementos rígidos de UI, aguardando projeções dinâmicas do agente.
  - Componente `ChatDrawer` retrátil animado no `ShellScaffold`, com suporte a temas Dark/Light e controle de expansão sem poluição da área de trabalho.
- **Banco Grafo-Relacional SQLite Agnóstico (#2):**
  - Motor de banco de dados agnóstico baseado em estritamente 5 tabelas relacionais: `schemas`, `nodes`, `edges`, `views` e `events_log`.
  - Ativação obrigatória de chaves estrangeiras via `PRAGMA foreign_keys = ON;`.
  - Integridade referencial com deleção em cascata (`ON DELETE CASCADE`) em arestas vinculadas a nós de origem ou destino.
  - Suporte a metadados de coordenadas espaciais (`x`, `y`), ordenação temporal (`order`) e drill-down fractal (`drillDownNode`) nas arestas.
  - Streams reativas em tempo real (`watchNodes`, `watchActiveView`) com despacho imediato de mutações para a interface.
- **Event Sourcing & Snapshots Transacionais (#3):**
  - Registro de auditoria transacional em `events_log` com captura de `before_state` e `after_state` para qualquer mutação no grafo.
  - Mecanismo de `undo(steps)` LIFO atômico para reversão de adições, deleções e mutações parciais (`patchNode`).
  - Gerenciamento de Snapshots nomeados persistidos no SQLite (`createSnapshot`, `listSnapshots`, `restoreSnapshot`) para restauração de estados completos da árvore de dados.

#### Testes e Qualidade
- 100% de aprovação na suíte de testes automatizados (32/32 testes verdes nos 3 pacotes).
- Análise estática limpa com 0 advertências no `dart analyze`.
- Formatação 100% alinhada com o padrão oficial via `dart format`.
