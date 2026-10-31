# Asterism 2.0 — Zero-State Agentic Canvas & Malleable Software Engine

> *"O Asterism é o céu escuro; os nós de dados são estrelas; e o agente de IA traça as constelações sob demanda enquanto você conversa com ele."*

Asterism 2.0 é um **Motor de Software Maleável (Malleable Software Engine)** orientado a Agentes de IA. Em vez de aplicativos rígidos com telas fixas ("Personagens", "Linha do Tempo", "Grids"), o Asterism inicia em **Estado Zero (Zero-State Canvas)**: uma tela em branco com uma gaveta de chat lateral.

Através de linguagem natural operada via **ACP (Agent Communication Protocol)** e uma ferramenta de linha de comando local (**`asterism-cli`**), o agente de IA cria schemas dinâmicos, manipula átomos de dados (Nodes e Edges), divide a interface em lentes visuais e verifica a harmonia do layout através de visão computacional contínua (`inspect screenshot --annotate`).

---

## 🏛️ Os 4 Átomos Agnósticos de Dados (SQLite)

O banco de dados SQLite é construído sobre 5 tabelas agnósticas:
1. **`schemas`**: Formatos dinâmicos (`string`, `text`, `number`, `boolean`, `enum`, `svg_path`, `image_uri`, `node_ref`, `time_point`).
2. **`nodes`**: Entidades e documentos agnósticos com metadados livres (`data_json`) e corpo longo em Markdown (`content_md`).
3. **`edges`**: Relações semânticas, sequências temporais (`order`) e **pinos de mapa** coordenados (`x, y, drill_down_node`).
4. **`views`**: Árvore JSON reativa de layout projetada na tela.
5. **`events_log`**: Log imutável para Undo/Redo atômico e sincronização delta.

---

## 🧩 As 8 Primitivas Visuais da Engine

1. **`split`**: Divisor horizontal e vertical com divisores redimensionáveis (`ratio`).
2. **`tabs`**: Agrupamento de módulos em abas alternáveis.
3. **`rich_buffer`**: Editor Markdown focado em escrita longa vinculado a um nó ou sequência de nós.
4. **`property_inspector`**: Ficha dinâmica de campos e metadados com renderização vetorial (`svg_path`).
5. **`html_sandbox`**: WebView isolada capaz de carregar qualquer HTML/CSS/JS com injeção da bridge JavaScript **`window.asterism`** (`nodes.query`, `nodes.patch`, `edges.link`).
6. **`spatial_canvas`**: Mapas 2D interativos (imagens, SVG procedural) com pinos baseados em Edges e navegação fractal (drill-down).
7. **`graph_canvas`**: Grafo de nós e arestas para relações, intrigas e linhagens conceituais.
8. **`axis_track`**: Linha do tempo horizontal/vertical com suporte a raias (*swimlanes*).

---

## 📦 Estrutura do Monorepo

```text
asterism/
├── packages/
│   ├── core_engine/          # SQLite agnóstico, Event Sourcing, Streams Reativas e Servidor IPC
│   └── cli_protocol/         # DTOs, schemas de comandos JSON e validação IPC
├── apps/
│   └── desktop_app/          # Flutter Desktop Windows (WorkspaceCanvas + ChatDrawer + Runner IPC)
├── tools/
│   └── asterism_cli/         # Binário de linha de comando para agentes ACP e automação via IPC
└── docs/
    ├── specs/                # Especificações técnicas e manuais de primitivas
    └── adrs/                 # Architecture Decision Records
```

---

## 🚀 Ferramenta de Linha de Comando (`asterism-cli`)

A CLI local (`tools/asterism_cli`) é o canal direto de orquestração utilizado por agentes autônomos (ACP) e scripts externos para manipular o runtime do Asterism sem necessidade de intervenção manual na interface gráfica.

### Descoberta e Transporte
Ao ser invocado, o `asterism-cli` localiza o arquivo `~/.asterism/runtime.json` (com suporte a variáveis de ambiente `ASTERISM_RUNTIME_DIR`, `%USERPROFILE%` e `$HOME`), obtém a porta local do WebSocket e o token criptográfico de autenticação gerado na inicialização do `desktop_app`, estabelecendo a conexão IPC com o header `Authorization: Bearer <token>`.

### Domínios Suportados
O cliente roteia operações em 6 domínios fundamentais:
- **`schema`**: `create`, `list`, `get`, `delete`.
- **`node`**: `create`, `get`, `patch`, `delete`, `search`.
- **`edge`**: `create`, `list`, `delete`.
- **`view`**: `set`, `get_active`, `list`, `mount-html`.
- **`state`**: `undo`, `create_snapshot`, `list_snapshots`, `restore_snapshot`.
- **`inspect`**: `screenshot` (`--annotate`, `--output`), `telemetry`.

### Modos de Entrada (`--json` e `--stdin`)
Os parâmetros podem ser enviados inline via flag `--json` ou canalizados através do fluxo de entrada padrão com `--stdin`:

```bash
# Inserção de schema via JSON inline
dart run tools/asterism_cli/bin/asterism_cli.dart schema create --json "{\"id\":\"character\",\"label\":\"Personagem\"}"

# Criação de nó com payload via --stdin
echo '{"id":"hero-1","schema_id":"character","label":"Astraea"}' | dart run tools/asterism_cli/bin/asterism_cli.dart node create --stdin

# Injeção inteligente de Markdown bruto diretamente no content_md
echo "# Crônicas de Kyralin\nO céu se abriu em três constelações..." | dart run tools/asterism_cli/bin/asterism_cli.dart node patch --json "{\"id\":\"hero-1\"}" --stdin

# Montagem de painel HTML dinâmico na árvore de layout ativa
dart run tools/asterism_cli/bin/asterism_cli.dart view mount-html --panel main --title "Relatório Astral" --html "<h1>Constelação de Kyralin</h1><p>Primitiva ativa.</p>"

# Captura visual anotada com caixas delimitadoras e diagnóstico de overflow/painéis espremidos
dart run tools/asterism_cli/bin/asterism_cli.dart inspect screenshot --annotate --output ./workspace_annotated.png
```

### Formato de Saída (`CommandEnvelope`) & Códigos POSIX
O comando emite exclusivamente JSON estruturado no `stdout` no padrão `CommandEnvelope`:
```json
{
  "success": true,
  "data": { ... },
  "error": null
}
```

Códigos de saída (*Exit Codes*):
- `0`: Sucesso.
- `1`: Erro de domínio, validação de schema ou parâmetros inválidos.
- `2`: Falha de conexão IPC ou transporte (ex.: `desktop_app` inativo ou token recusado).

---

## 🖥️ Motor de Layout Recursivo & Primitivas Visuais (Milestone 3)

O Asterism 2.0 substitui layouts rígidos e pré-fabricados por uma árvore JSON reativa projetada sob demanda pelo agente via `LayoutNode`:

### 1. `split` e `tabs`
- **`split`:** Divisor recursivo (horizontal/vertical) com divisores arrastáveis. O `ratio` ajustado pelo usuário é imediatamente persistido na View ativa no SQLite. Para telas ou janelas com largura inferior a **768px**, o divisor se converte automaticamente de forma responsiva em abas (`tabs`), mantendo a integridade visual em resoluções menores.
- **`tabs`:** Alternância fluida entre nós com suporte a fechamento e preservação rigorosa de estado/foco interno via `IndexedStack` e `KeyedSubtree`.

### 2. Primitivas Base: `rich_buffer` e `property_inspector`
- **`rich_buffer`:** Editor de escrita longa contínuo em Markdown vinculado ao nó (`nodes.content_md`). Implementa debounce assíncrono para gravações atômicas, blindagem contra reposicionamento involuntário do cursor de digitação durante re-renders e overlay com menu de autocomplete para menções `@`.
- **`property_inspector`:** Ficha dinâmica orientada ao `SchemaDefinition` da entidade. Suporta campos tipados (`string`, `text`, `number`, `boolean`, `enum`, etc.) com mutação via `patchNode`.
- **`svg_path` (`SvgPathPreview`):** Parser procedural de caminhos SVG renderizados diretamente via `CustomPainter` com cores contextuais de tema Dark/Light.

### 3. `html_sandbox` & Ponte JavaScript (`window.asterism`)
- **Isolamento e Segurança:** Container isolado para injeção de HTML/CSS/JS dinâmico gerado pelo agente ou usuário.
- **Ponte JavaScript Bidirecional:** Injeta `window.asterism` diretamente no runtime web com APIs conectadas ao despachante IPC:
  - `window.asterism.nodes.get(id)` / `patch(id, delta)` / `query(filter)`
  - `window.asterism.edges.link(source, target, relation)` / `list(nodeId)`
  - `window.asterism.view.set(layoutTree)`
- **Banner de Diagnóstico:** Erros e exceções no código JavaScript do sandbox são capturados e renderizados em um banner flutuante sem crashar a aplicação Flutter Desktop.

---

## 👁️ Olhos do Agente (Visão Computacional) & Chat ACP Ontológico (Milestone 4)

### 1. Inspetor Visual Anotado (`inspect screenshot --annotate`)
- **Telemetria Espacial (`TelemetryReport`):** Cada painel renderizado no `WorkspaceCanvas` é envolvido por um `InspectablePanelBoundary` (com `RepaintBoundary`), coletando coordenadas `(x, y)`, dimensões `(width, height)`, primitiva ativa e estado de `has_text_overflow`.
- **Renderização PNG Anotada (`VisualInspectorService`):** Gera uma imagem PNG válida (encoder RFC 2083 nativo em Dart) com caixas delimitadoras coloridas e badges `[#view_id | LxA]` desenhados via fonte bitmap 5x7, destacando anomalias em vermelho.
- **Diagnóstico Automático (`ui_warnings`):** Detecta painéis espremidos (`width < 180px`) e estouros de texto (`text_overflow`), instruindo o agente a converter `split` em `tabs` ou ajustar o `ratio`.

### 2. Protocolo ACP & System Prompt Ontológico (`SYSTEM_PROMPT.md`)
- **Decomposição nos 4 Átomos:** O `AcpAgentController` e o `OntologicalPromptParser` guiados pelo [`SYSTEM_PROMPT.md`](SYSTEM_PROMPT.md) decompõem pedidos em linguagem natural enviados no `ChatDrawer` diretamente em mutações atômicas de `schemas`, `nodes`, `edges` e `views`.
- **Loop Obrigatório de Visão:** Após qualquer criação ou alteração de layout (`view.set` / `view.mount-html`), o agente executa automaticamente `inspect.screenshot --annotate`, analisa `ui_warnings` e aplica auto-correção de layout antes de apresentar a resposta final ao usuário no `ChatDrawer`.

### 3. Configuração de ACP CLI & Barra Rica do Composer (`ChatDrawer`)
- **Runtime ACP Inicializado no Boot (`AsterismApp`):** O `desktop_app` inicializa automaticamente o `AcpAgentController`, `VisualInspectorService` e `AcpConfigStore` (`~/.asterism/acp_config.json`), habilitando o chat ontológico imediatamente ao abrir o aplicativo.
- **Provedores ACP CLI (`AcpSettingsDialog` & `CliSubprocessAcpTransport`):** Modal de configuração acessível pelo ícone de engrenagem no `ChatDrawer` com presets para **Motor Ontológico Integrado**, **Claude Code CLI (`claude`)**, **Gemini CLI (`gemini`)**, **OpenAI Codex CLI (`codex`)** ou executável customizado via subprocesso.
- **Barra Rica do Composer:**
  - **Importar Contexto (`+`):** Anexa arquivos locais (`.md`, `.json`, `.csv`, `.txt`) ou trechos de texto como chips de contexto no prompt.
  - **Mencionar Nó (`@`):** Busca nós do grafo SQLite em tempo real e insere referências `@[Label](node:id)` com injeção automática do payload do nó no contexto do agente.
  - **Skills Ontológicas (`/`):** Menu rápido de comandos estruturados (`/kyralin`, `/rpg-sheet`, `/bug-tracker`, `/inspect-layout`, `/snapshot`).
  - **Query Rápida no Grafo (Lupa):** Inspeciona entidades do banco SQLite sem sair do composer.
  - **Seletores de Modelo e Raciocínio (`Reasoning Effort`):** Permite escolher o modelo ativo e o nível de esforço de raciocínio (`low`, `medium`, `high`, `max`) de acordo com o provedor ACP configurado.

## 🗺️ Primitivas Espaciais, Grafos & Caso de Uso "Kyralin" (Milestone 5)

### 1. `spatial_canvas` (Mapas 2D Fractais & Pinos Coordenados)
- **Mapas Vetoriais em `InteractiveViewer`:** Renderiza mapas procedurais (`svg_path` via `SvgPathPreview`) com suporte a pan/zoom contínuos (`0.5x` a `4.0x`) e grade cartográfica adaptativa ao tema.
- **Pinos Normalizados (`meta.x`, `meta.y`):** As arestas (`edges`) que partem do nó de mapa ativo com coordenadas normalizadas `0.0`..`1.0` são projetadas como pinos interativos posicionados proporcionalmente sobre o canvas.
- **Drill-Down Fractal & Breadcrumbs:** Pinos com `meta.drill_down_node` permitem mergulhar em sub-mapas (ex.: Continente de Kyralin ➔ Cidade de Aethelgard) mantendo uma barra superior de *breadcrumbs* para retorno imediato a qualquer nível ancestral.

### 2. `graph_canvas`, `axis_track` e `WorkspaceSelectionScope`
- **`graph_canvas`:** Grafo direcionado de nós e arestas com algoritmos determinísticos BFS `hierarchical` e `radial` em $O(V + E)$ para 100+ nós, curvas Bézier com setas direcionais, rótulos de relação e glifos vetoriais `SvgPathPreview` renderizados dentro dos cards dos nós.
- **`axis_track`:** Linha do tempo distribuída em raias (*swimlanes*) categorizadas, ordenando eventos por propriedades temporais (`time_point`, `year`, `epoch` ou `order`) com rolagem fluida.
- **`WorkspaceSelectionScope`:** Barramento reativo no `WorkspaceCanvas` que sincroniza instantaneamente cliques em pinos do `spatial_canvas`, nós do `graph_canvas` ou marcos do `axis_track` com painéis irmãos de `property_inspector` e `rich_buffer`.
- **Caso de Uso "Kyralin":** O `OntologicalPromptParser` sintetiza mundos completos (mapas fractais, facções com glifos SVG, relações políticas e cronologia histórica) a partir de um único comando em linguagem natural no `ChatDrawer`.

---

## 🏛️ Runtime Local, Persistência `.asterism.db` (WAL), Shell Chrome & Settings (Milestones 6, 7 & 8)

### 1. Scanner de Runtime no PC, Persistência SQLite WAL & `WelcomeHubView` (Milestone 6 — #21)
- **Auto-Detecção de Runtimes (`AcpRuntimeScanner`):** Inspeciona o PC em busca do daemon local do Ollama (`127.0.0.1:11434/api/tags`), binários CLI no `PATH` via `PATHEXT` (`gemini`, `claude`, `codex`, `ollama`) sem janelas piscando (*CMD flash*, `runInShell: false`) e chaves BYOK, selecionando automaticamente o melhor runtime disponível.
- **Transportes Nativos (`OllamaAcpTransport` & `ByokHttpAcpTransport`):** Suporte a *Structured Outputs* JSON Schema e streaming NDJSON assíncrono para modelos locais no Ollama, além de chamadas REST HTTPS diretas para Gemini, OpenAI e Anthropic com chaves isoladas em `~/.asterism/credentials.json`.
- **`WorkspaceManager` & Modo SQLite WAL:** Persistência real em arquivos `.asterism.db` com `PRAGMA journal_mode = WAL;`, `PRAGMA synchronous = NORMAL;`, protocolo de *Hot-Swap* seguro no Windows (`PRAGMA wal_checkpoint(TRUNCATE)` antes de fechar o arquivo) e 4 *Starter Presets* pré-populados (*Escritor de Fantasia*, *Mestre de RPG*, *Pesquisador de Lore*, *Sistema de Magia*).
- **`WelcomeHubView` & `AsterismTokens`:** Tela inicial no *Zero-State* com ações de criação/abertura/importação de mundos, grade 2x2 de *Starter Presets*, lista de mundos recentes e rodapé de status do runtime ACP.

### 2. Workspace Shell Chrome, Manipulação Direta & `Time Machine` com FK Guard (Milestone 7 — #22)
- **Moldura Completa do Sistema Operacional Maleável:**
  - `AsterismTopBar` (`40px`): Marca Asterism, seletor de mundo ativo, gatilho da paleta de comandos global (`Ctrl+K`), pílula IPC (`ws://127.0.0.1:42100 · WAL`), alternador Dark/Light e botão da gaveta do Agente (`Ctrl+J`).
  - `NodeExplorerSidebar` (`248px`): Árvore reativa de pastas derivadas de tags `folder:<Nome>` com contadores, rodapé de métricas (`schemas`, `views`, `event_log`), botões de criação rápida (`＋ Nó`, `＋ Schema`) e botão `Configurações & Perfil`.
  - `WorkspaceTaskbar` (`38px`) & `WorkspaceStatusBar` (`26px`): Pílulas de janelas abertas na view ativa, controles de preset de layout (`Split`, `Grid`, `Focus`) e telemetria inferior em tempo real.
- **Autonomia Humana (Manipulação Direta sem Agente):** Diálogos `QuickNodeDialog`, `QuickSchemaDialog` e `QuickViewManagerDialog`, além do card flutuante `PREVIEW` no `GraphCanvasPrimitive` com ações rápidas **Abrir no Editor** e **＋ Conectar**.
- **`Time Machine` com Guarda de Integridade Referencial (*FK Guard*):** Popover no `FloatingUtilityDock` conectado ao `EventSourcingManager` com dois modos de reversão: **Rollback até este ponto (`revertToEvent`)** em ordem estrita `LIFO` e **Reversão cirúrgica (`cherryPickRevertEvent`)** que verifica dependências (`FK Guard`) antes de desfazer eventos isolados.

### 3. `SettingsWorkspaceView`, Cofre BYOK Mascarado & Manutenção SQLite `VACUUM` (Milestone 8 — #23)
- **View de Configurações em 2 Colunas (`SettingsWorkspaceView`):** Menu lateral de `240px` com busca instantânea e 4 abas integradas ao runtime real:
  1. **`⚙ Geral e Agente`:** Escolha do provedor ACP padrão, auto-detecção no PC, chips de modelo, esforço de raciocínio (`Baixo`, `Médio`, `Alto`, `Extra alto`), permissões, toggle **"Confirmar antes de aplicar diff no grafo"** (`confirmBeforeApplyDiff`) e pasta padrão de organização (`folder:*`).
  2. **`◐ Aparência`:** Alternância em tempo real entre os temas **Escuro** (`#09090B`) e **Claro** (`#FAFAFA`) com tokens OKLCH (`AsterismTokens`).
  3. **`⬡ Modelos BYOK`:** Cofre de chaves (`OpenAI`, `Anthropic`, `Google Gemini` e endpoint `Ollama`) gravado exclusivamente em `~/.asterism/credentials.json` com máscara visual (`sk-...`) e zero vazamento em `acp_config.json`.
  4. **`▤ Banco e armazenamento`:** Diagnóstico do arquivo `.asterism.db` ativo, compactação segura (`PRAGMA wal_checkpoint(TRUNCATE); VACUUM;`) sem conflito `SQLITE_BUSY`, criação/restauração de Snapshots nomeados e exportação completa do grafo em JSON.

---

## 🧪 Qualidade de Software & Testes

O monorepo é integralmente coberto por testes automatizados executados de ponta a ponta:
- **Suíte Total:** **142 testes automatizados** (100% de aprovação).
  - `packages/cli_protocol`: 16 testes (DTOs, envelopes, validação, nós de layout e telemetria visual).
  - `packages/core_engine`: 67 testes (banco SQLite WAL, integridade referencial, streams reativas, event sourcing e `Time Machine` com FK Guard, despachante IPC, encoder PNG anotado, scanner de runtime local, transportes CLI/Ollama/BYOK, `WorkspaceManager` com hot-swap e controlador ACP ontológico com Loop Obrigatório de Visão).
  - `tools/asterism_cli`: 8 testes E2E (handshake WebSocket real, códigos POSIX, montagem de HTML e captura `inspect screenshot --annotate` via IPC).
  - `apps/desktop_app`: 51 testes (shell zero-state, `WelcomeHubView`, `WorkspaceShellChrome`, manipulação direta sem agente, paleta `Ctrl+K`, `Time Machine` popover, `SettingsWorkspaceView` com 4 abas/BYOK/VACUUM, barra rica do composer com `+`/`@`/`/`/query/modelo/raciocínio, layout recursivo e todas as 8 primitivas visuais).
- **Análise Estática:** 0 avisos e 0 erros via `dart analyze .`.
- **Formatação:** 100% conforme o guia oficial do Dart (`dart format`).

---

## 🗺️ Roadmap de Milestones (GitHub)

- [x] **M1: Micro-Kernel & Grafo SQLite (v0.1):** Shell Zero-State + Banco SQLite (5 tabelas) + Event Sourcing.
- [x] **M2: Ponte IPC & asterism-cli (v0.2):** Servidor WebSocket local + CLI com suporte a `--stdin` e JSON Envelope.
- [x] **M3: Motor de Layout & html_sandbox (v0.3):** Renderizador recursivo JSON-to-Widget + Editor Markdown + WebView com bridge JS.
- [x] **M4: Olhos do Agente (Visão) & ACP (v0.4):** Captura anotada da GPU com `RepaintBoundary` + telemetria de overflow + integração de chat ACP ontológico.
- [x] **M5: Primitivas Espaciais & Grafos (v0.5):** Mapas fractais 2D (`SpatialCanvas`), grafos relacionais (`GraphCanvas`), linhas do tempo (`AxisTrack`), `WorkspaceSelectionScope` e suporte a glifos SVG (caso "Kyralin").
- [x] **M6: Runtime Local, Persistência `.asterism.db` (WAL) & Welcome Hub (v0.7):** Scanner de runtimes no PC, transportes Ollama/BYOK, `WorkspaceManager` com hot-swap em SQLite WAL e `WelcomeHubView` (#21).
- [x] **M7: Workspace Shell Chrome, Manipulação Direta & Time Machine (v0.8):** TopBar `40px`, Paleta `Ctrl+K`, Sidebar `248px`, Taskbar `38px`, StatusBar `26px`, diálogos CRUD sem agente e `Time Machine` com FK Guard (#22).
- [x] **M8: View de Configurações Completa, BYOK & Manutenção SQLite (v0.9):** `SettingsWorkspaceView` em 2 colunas com 4 abas, tema Dark/Light em tempo real, cofre BYOK mascarado em `credentials.json` e `VACUUM` seguro (#23).

---

## 📜 Licença

O **Asterism Core** (Community Edition) é distribuído sob a **[Business Source License 1.1 (BSL 1.1)](LICENSE)**:
- **Livre e gratuito** para uso pessoal, educacional, escrita e worldbuilding.
- **Uso comercial reservado:** É expressamente proibido revender, empacotar comercialmente ou hospedar como serviço em nuvem concorrente (SaaS/Cloud) sem licença comercial concedida pelo autor (**Star Studios / Pedro**).
- Para a versão comercial com sincronização em nuvem, autenticação multi-dispositivo e IA gerenciada, consulte o **Asterism Studio / Cloud**.


Community Edition licenciada sob [MIT License](LICENSE).
