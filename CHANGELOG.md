# Changelog — Asterism 2.0

Todas as alterações notáveis neste projeto serão documentadas neste arquivo.
O formato é baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e este projeto adere ao [Versionamento Semântico](https://semver.org/lang/pt-BR/).

---

## [0.6.0+6] - 2026-10-24 — Inicialização do Runtime ACP, Config ACP CLI & Barra Rica do Composer (#19)

Sexto release do Asterism 2.0, inicializando o runtime ACP completo diretamente no `AsterismApp`, introduzindo o gerenciamento persistente de provedores externos de IA via CLI (`~/.asterism/acp_config.json`) com transporte por subprocesso (`CliSubprocessAcpTransport`), e expandindo o `ChatDrawer` com uma barra rica de composer para importação de contexto, menções a nós, skills ontológicas, busca rápida no grafo e seletores dinâmicos de modelo e nível de raciocínio.

#### Adicionado
- **Inicialização Automática do Runtime ACP no `AsterismApp` (#19):**
  - Instanciação automática de `EventSourcingManager`, `VisualInspectorService`, `IpcCommandDispatcher`, `AcpConfigStore` (`~/.asterism/acp_config.json`) e `AcpAgentController` no ciclo de vida do `AsterismApp` (`apps/desktop_app/lib/main.dart`), conectando o `WorkspaceCanvas` e o `ChatDrawer` desde o boot sem exigir injeção manual externa.
- **Configuração de Provedores ACP CLI (`AcpCliConfig`, `AcpSettingsDialog` e `CliSubprocessAcpTransport` — #19):**
  - Modelos `AcpCliConfig`, `AcpCliPreset`, `AcpModelOption`, `AcpReasoningOption` e persistência local em `~/.asterism/acp_config.json` via `AcpConfigStore` (`packages/core_engine/lib/acp/acp_cli_config.dart`), com presets prontos para **Motor Ontológico Integrado (Built-in)**, **Claude Code CLI (`claude`)**, **Gemini CLI (`gemini`)** e **OpenAI Codex CLI (`codex`)**, além de suporte a comandos customizados.
  - Transporte `CliSubprocessAcpTransport` (`packages/core_engine/lib/acp/cli_subprocess_acp_transport.dart`) capaz de invocar binários externos de agentes CLI com substituição segura dos placeholders `{model}`, `{reasoning}` e `{system_prompt}`, injeção de variáveis de ambiente (`ASTERISM_MODEL`, `ASTERISM_REASONING_EFFORT`) e fallback resiliente para o `OntologicalAcpTransport` embutido, preservando o Loop Obrigatório de Visão (`inspect.screenshot --annotate`).
  - Modal `AcpSettingsDialog` (`apps/desktop_app/lib/ui/acp_settings_dialog.dart`) acessível pelo botão de engrenagem no cabeçalho do `ChatDrawer` para alternância de preset, edição de executável, argumentos, timeout e envio via `stdin`.
- **Barra Rica do Composer no `ChatDrawer` (#19):**
  - **Botão `+` (Importar Arquivo/Contexto):** Anexa arquivos Markdown, JSON, CSV ou TXT (ou trechos colados manualmente) em chips removíveis na bandeja de contexto do composer.
  - **Botão `@` (Mencionar Nó):** Popover com busca instantânea nos nós do SQLite (`repository.searchNodes`), inserindo tokens `@[Label](node:id)` no prompt e resolvendo os dados completos dos nós mencionados no contexto enviado ao agente.
  - **Botão `/` (Skills & Comandos Rápidos):** Catálogo interativo de skills ontológicas (`/kyralin`, `/rpg-sheet`, `/bug-tracker`, `/inspect-layout`, `/snapshot`) que preenchem ou disparam fluxos estruturados no `ChatDrawer`.
  - **Botão de Query Rápida no Grafo (Lupa):** Popover de inspeção imediata de nós do banco SQLite com filtro textual e ação de anexar o nó diretamente ao prompt.
  - **Seletores Dinâmicos de Modelo e Nível de Raciocínio (`Reasoning Effort`):** Dropdowns na barra inferior do composer sincronizados com o preset ACP ativo (ex.: `claude-sonnet-4-5`, `gemini-2.5-pro`, `o3` e níveis `low`, `medium`, `high`, `max`).

#### Testes e Qualidade
- Suíte completa de testes expandida para **111 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 50/50 testes (incluindo `acp_cli_config_test.dart` para presets, serialização `acp_config.json`, resolução de modelo/raciocínio e `CliSubprocessAcpTransport`).
  - `tools/asterism_cli`: 8/8 testes E2E.
  - `apps/desktop_app`: 37/37 testes (incluindo `chat_composer_features_test.dart` cobrindo inicialização de runtime no `AsterismApp`, modal `AcpSettingsDialog`, menções `@`, skills `/`, anexos `+`, query rápida e seletores de modelo/raciocínio).
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

---

## [0.5.0+5] - 2026-10-24 — Milestone 5: Primitivas Espaciais & Grafos (v0.5)

Quinto release do Asterism 2.0, concluindo o conjunto completo das 8 primitivas visuais com mapas 2D fractais (`spatial_canvas`), grafos relacionais direcionados (`graph_canvas`), linhas do tempo em *swimlanes* (`axis_track`), barramento reativo de seleção (`WorkspaceSelectionScope`) e a decomposição ontológica completa do caso de uso **"Kyralin"**.

#### Adicionado
- **Primitiva `spatial_canvas` com Pinos Coordenados (X, Y) & Drill-Down Fractal (#11):**
  - Componente `SpatialCanvasPrimitive` em `apps/desktop_app/lib/ui/primitives/spatial_canvas_primitive.dart` renderizando mapas 2D procedurais (`svg_path` via `SvgPathPreview`) dentro de um `InteractiveViewer` com suporte a pan/zoom contínuos (`minScale: 0.5`, `maxScale: 4.0`).
  - Posicionamento proporcional de pinos interativos baseado nas arestas (`edges`) de saída do nó de mapa ativo utilizando coordenadas normalizadas `meta.x` e `meta.y` (`0.0`..`1.0`).
  - Navegação fractal (*drill-down*) para sub-mapas configurados em `meta.drill_down_node` (via duplo clique ou botão de ação no pino), com trilha de migalhas (`breadcrumbs`) no topo do painel permitindo retorno instantâneo a qualquer nível ancestral.
  - Barramento reativo `WorkspaceSelectionScope` em `apps/desktop_app/lib/ui/layout/workspace_selection_scope.dart` sincronizando a seleção de nós entre painéis irmãos (`SpatialCanvasPrimitive`, `GraphCanvasPrimitive`, `AxisTrackPrimitive`, `PropertyInspectorPrimitive` e `RichBufferPrimitive`) sem exigir regravação da árvore de layout no SQLite.
- **Primitivas `graph_canvas` & `axis_track` e Caso de Uso "Kyralin" (#12):**
  - Componente `GraphCanvasPrimitive` em `apps/desktop_app/lib/ui/primitives/graph_canvas_primitive.dart` para visualização de grafos direcionados com algoritmos determinísticos BFS `hierarchical` (em camadas topológicas) e `radial` (em órbitas concêntricas) operando em tempo $O(V + E)$ para 100+ nós sem bloqueio de UI, arestas curvas Bézier com setas direcionais e rótulos de relação (`relation`), além de renderização de glifos vetoriais `SvgPathPreview` diretamente nos cards dos nós.
  - Componente `AxisTrackPrimitive` em `apps/desktop_app/lib/ui/primitives/axis_track_primitive.dart` projetando eventos ordenados por propriedades temporais (`time_point`, `year`, `epoch`, `order`) distribuídos em raias (*swimlanes*) categorizadas com rolagem fluida bidirecional.
  - Decomposição ontológica completa do cenário **"Kyralin"** no `OntologicalPromptParser` (`packages/core_engine/lib/acp/acp_agent_controller.dart`), permitindo que um único prompt no `ChatDrawer` construa schemas com `svg_path` e `time_point`, mapa continental com drill-down fractal para cidade, constelação de facções/glifos, eventos históricos e workspace multi-lente validado pelo Loop Obrigatório de Visão.

#### Testes e Qualidade
- Suíte completa de testes expandida para **102 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 45/45 testes cobrindo banco SQLite, streams, event sourcing, servidor IPC, inspetor visual PNG, telemetria e controlador ACP ontológico (incluindo o caso Kyralin).
  - `tools/asterism_cli`: 8/8 testes E2E com WebSocket, montagem de HTML e captura visual anotada `inspect screenshot --annotate`.
  - `apps/desktop_app`: 33/33 testes cobrindo shell zero-state, layout recursivo, todas as 8 primitivas (`split`, `tabs`, `rich_buffer`, `property_inspector`, `html_sandbox`, `spatial_canvas`, `graph_canvas` com 100+ nós e glifos SVG, `axis_track`), `WorkspaceSelectionScope`, overlay de inspeção visual e fluxo completo de chat ACP construindo o mundo de Kyralin em tempo real.
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

---

## [0.4.0+4] - 2026-10-19 — Milestone 4: Olhos do Agente (Visão) & ACP (v0.4)

Quarto release do Asterism 2.0, dotando o agente de visão computacional sobre o canvas (`asterism-cli inspect screenshot --annotate`) com diagnóstico automático de anomalias espaciais (`ui_warnings`) e conectando a gaveta de chat lateral ao protocolo ACP (Agent Communication Protocol) guiado por um System Prompt Ontológico e pelo Loop Obrigatório de Visão.

#### Adicionado
- **Ferramenta de Captura Visual & Telemetria de Layout (`inspect screenshot --annotate` — #9):**
  - Modelos tipados `PanelTelemetry` e `TelemetryReport` em `packages/cli_protocol` para serialização da geometria dos painéis ativos (`view_id`, `primitive`, `x`, `y`, `width`, `height`, `has_text_overflow`) e alertas diagnósticos de interface (`ui_warnings`).
  - Serviço `VisualInspectorService` em `packages/core_engine` com encoder PNG RFC 2083 nativo em Dart puro (assinatura 8-byte, chunks `IHDR`, `IDAT` com compressão zlib, `IEND` e cálculo CRC32 determinístico), desenhando retângulos delimitadores e rótulos rasterizados (`[#view_id | LxA]`) com fonte bitmap 5x7 embutida, destacando painéis com anomalia em vermelho de alerta.
  - Detecção automática de anomalias visuais em `ui_warnings`: painéis espremidos com largura inferior a `180px` (`panel_squeezed`) e estouro de texto (`text_overflow`), sugerindo reconfiguração para abas (`tabs`) ou ajuste de `ratio`.
  - Domínio IPC `inspect` no `IpcCommandDispatcher` e no `asterism-cli` (`asterism-cli inspect screenshot --annotate --output <path>` e `asterism-cli inspect telemetry`).
  - Componentes `InspectablePanelBoundary` (com `RepaintBoundary` e medição real via `RenderBox`) e `VisualAnnotationOverlay` em `apps/desktop_app` integrados ao `LayoutNodeRenderer` e `WorkspaceCanvas`.
- **Integração do Chat com Protocolo ACP & System Prompt Ontológico (#10):**
  - Documento canônico `SYSTEM_PROMPT.md` na raiz do repositório e classe `AsterismSystemPrompt` em `packages/core_engine` formalizando a filosofia *Zero-State*, a decomposição ontológica nos 4 átomos (`schemas`, `nodes`, `edges`, `views`), as 8 primitivas visuais e o protocolo estrito do Loop Obrigatório de Visão.
  - Decompositor `OntologicalPromptParser` capaz de traduzir instruções em linguagem natural (ex.: *"Crie um app de RPG com fichas e notas"*, *"Crie um rastreador de bugs"*) em planos atômicos completos (`SchemaDefinition`, `NodeEntity`, `EdgeEntity` e árvore `LayoutNode` reativa).
  - Controlador `AcpAgentController` e transporte `OntologicalAcpTransport` em `packages/core_engine` executando mutações via `IpcCommandDispatcher`, acionando obrigatoriamente `inspect.screenshot --annotate` ao término de cada modificação de view e auto-corrigindo layouts espremidos (`< 180px` ➔ `tabs` ou reajuste de `ratio`) antes de responder ao usuário.
  - Conexão completa do `ChatDrawer` e `ShellScaffold` em `apps/desktop_app` ao `AcpAgentController`, exibindo histórico de mensagens do usuário e do agente, indicador de processamento e badges de ações IPC + telemetria visual verificada.

#### Testes e Qualidade
- Suíte completa de testes expandida para **95 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 45/45 testes cobrindo banco SQLite, streams, event sourcing, servidor IPC, inspetor visual PNG, telemetria e controlador ACP ontológico com auto-reparo de layout.
  - `tools/asterism_cli`: 8/8 testes E2E com WebSocket, montagem de HTML e captura visual anotada `inspect screenshot --annotate`.
  - `apps/desktop_app`: 26/26 testes cobrindo shell zero-state, layout recursivo, primitivas, overlay de inspeção visual e fluxo completo de chat ACP construindo aplicações em tempo real.
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

---

## [0.3.0+3] - 2026-10-18

### 🎯 Milestone 3: Motor de Layout & html_sandbox (v0.3)

Terceiro release do Asterism 2.0, trazendo o motor de layout dinâmico JSON-to-Widget, primitivas fundamentais de edição (`rich_buffer`), formulários de dados (`property_inspector`) com renderização vetorial SVG procedimental, e a WebView isolada (`html_sandbox`) com injeção da ponte JavaScript bidirecional `window.asterism`.

#### Adicionado
- **Motor de Layout Recursivo JSON-to-Widget (#6):**
  - Modelo tipado `LayoutNode` no pacote `cli_protocol` para representação composicional e hierárquica de nós de interface (`split`, `tabs`, `primitive`, `empty`).
  - Componente `LayoutNodeRenderer` no `apps/desktop_app` interpretando árvores JSON dinâmicas projetadas pelo agente de IA e convertendo-as recursivamente em widgets nativos do Flutter.
  - Primitiva `SplitPrimitive` com divisão horizontal e vertical, divisores ajustáveis por arrasto com persistência imediata de `ratio` na view ativa do SQLite, e colapso responsivo automático em abas para telas ou janelas com largura menor que 768px.
  - Primitiva `TabsPrimitive` suportando múltiplas abas dinâmicas com alternância fluida, botões de fechamento e preservação rigorosa do estado e foco interno via `IndexedStack` e `KeyedSubtree`.
- **Primitivas Base: RichBuffer & PropertyInspector (#7):**
  - Primitiva `RichBufferPrimitive` oferecendo editor Markdown contínuo vinculado a nós do SQLite, com escrita persistente assíncrona protegida por debounce em `content_md`, preservação do cursor de edição contra sobrescritas concorrentes e overlay flutuante de sugestões para menções tipadas com `@`.
  - Primitiva `PropertyInspectorPrimitive` para geração automática de formulários dinâmicos baseados no `SchemaDefinition` das entidades, permitindo edição atômica de campos com persistência via `patchNode`.
  - Componente vetorial `SvgPathPreview` com parser determinístico de SVG Path (`M`, `L`, `H`, `V`, `C`, `S`, `Q`, `T`, `A`, `Z`) renderizado via `CustomPainter` com cores contextuais de tema (Dark/Light).
- **Primitiva `html_sandbox` & Ponte JavaScript `window.asterism` (#8):**
  - Primitiva `HtmlSandboxPrimitive` para isolamento de código HTML/CSS/JS gerado sob demanda, desacoplando scripts não confiáveis do runtime do Flutter Desktop.
  - Ponte bidirecional `AsterismJsBridge` injetando `window.asterism` no contexto de execução web com as APIs `nodes.get()`, `nodes.patch()`, `nodes.query()`, `edges.link()`, `edges.list()` e `view.set()`, diretamente acopladas ao `IpcCommandDispatcher`.
  - Contenção e proteção contra falhas em scripts JS com banner de erro desacoplado sem interromper a execução do desktop app.
  - Expansão do `asterism-cli` com o comando `asterism-cli view mount-html` aceitando `--panel`, `--title`, `--html`, `--file` e injeção direta de markup via `--stdin`.

#### Testes e Qualidade
- Suíte completa de testes expandida para **79 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 13/13 testes unitários.
  - `packages/core_engine`: 40/40 testes de banco, streams, event sourcing, dispatcher e servidor IPC.
  - `tools/asterism_cli`: 6/6 testes E2E com WebSocket e montagem de HTML na view.
  - `apps/desktop_app`: 20/20 testes cobrindo shell zero-state, renderizador recursivo, split, tabs, rich_buffer, property_inspector, svg_path e html_sandbox com bridge JS.
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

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
