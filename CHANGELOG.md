# Changelog — Asterism 2.0

Todas as alterações notáveis neste projeto serão documentadas neste arquivo.
O formato é baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e este projeto adere ao [Versionamento Semântico](https://semver.org/lang/pt-BR/).

---

## [0.2.0+2] - 2026-10-18

### 🎯 Milestone 2: Ponte IPC & asterism-cli (v0.2)

Segundo release do Asterism 2.0, estabelecendo a ponte de comunicação bidirecional entre agentes de IA locais e o runtime Flutter Desktop através de WebSocket autenticado e a ferramenta de linha de comando `asterism-cli`.

#### Adicionado
- **Protocolo IPC e Despachante Central (#4):**
  - Modelos `CommandRequest` e `RuntimeInfo` no pacote `cli_protocol` para padronização de requisições IPC e descoberta de runtime.
  - Classe `IpcCommandDispatcher` em `core_engine` que roteia comandos nos 5 domínios fundamentais: `schema`, `node`, `edge`, `view` e `state`.
  - Integração do despachante ao `SqliteGraphRepository` e ao `EventSourcingManager`.
  - Contador de sequência monotônico para desempate determinístico de eventos gravados no mesmo microssegundo.
- **Servidor WebSocket Local Embutido & Descoberta de Runtime (#4):**
  - Servidor `IpcServer` embutido no `core_engine` escutando em `127.0.0.1:49152` com fallback automático para porta efêmera (`0`) caso a porta esteja ocupada.
  - Autenticação por token seguro via `Random.secure()` e handshake com validação no header `Authorization: Bearer <token>`.
  - Persistência e higienização automática do arquivo de metadados `~/.asterism/runtime.json` contendo porta, PID, token e timestamp.
  - Acoplamento do ciclo de vida do `IpcServer` ao runner do app desktop em `apps/desktop_app/lib/main.dart`, garantindo desligamento gracioso e remoção do arquivo de runtime.
- **Ferramenta Executável `asterism-cli` (#5):**
  - Novo pacote executável em `tools/asterism_cli` para orquestração via agentes ACP ou terminal.
  - Cliente `AsterismIpcClient` com descoberta resiliente do servidor através de `runtime.json` (suporte a `ASTERISM_RUNTIME_DIR`, `%USERPROFILE%` e `$HOME`).
  - `CliRunner` com suporte completo a verbos nos 5 domínios (`schema`, `node`, `edge`, `view`, `state`).
  - Suporte à entrada padrão via flag `--stdin` com parsing inteligente: aceita JSON estruturado completo ou texto bruto direcionado automaticamente para `content_md`.
  - Saída exclusiva em JSON padronizado através do DTO `CommandEnvelope` no `stdout`.
  - Códigos de saída POSIX estritos: `0` para sucesso, `1` para erros de domínio/validação e `2` para falha de transporte ou conexão IPC.

#### Testes e Qualidade
- Suíte completa de testes expandida para **59 testes automatizados** (100% de aprovação nos 4 pacotes do monorepo):
  - `packages/cli_protocol`: 9/9 testes unitários.
  - `packages/core_engine`: 40/40 testes de banco, streams, event sourcing, dispatcher e servidor IPC.
  - `apps/desktop_app`: 7/7 testes de widgets, scaffold e ciclo de vida do servidor.
  - `tools/asterism_cli`: 3/3 testes E2E com WebSocket e execução de comandos.
- Análise estática limpa com 0 advertências no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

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
