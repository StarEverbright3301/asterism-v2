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
O cliente roteia operações em 5 domínios fundamentais:
- **`schema`**: `create`, `list`, `get`, `delete`.
- **`node`**: `create`, `get`, `patch`, `delete`, `search`.
- **`edge`**: `create`, `list`, `delete`.
- **`view`**: `set`, `get_active`, `list`.
- **`state`**: `undo`, `create_snapshot`, `list_snapshots`, `restore_snapshot`.

### Modos de Entrada (`--json` e `--stdin`)
Os parâmetros podem ser enviados inline via flag `--json` ou canalizados através do fluxo de entrada padrão com `--stdin`:

```bash
# Inserção de schema via JSON inline
dart run tools/asterism_cli/bin/asterism_cli.dart schema create --json "{\"id\":\"character\",\"label\":\"Personagem\"}"

# Criação de nó com payload via --stdin
echo '{"id":"hero-1","schema_id":"character","label":"Astraea"}' | dart run tools/asterism_cli/bin/asterism_cli.dart node create --stdin

# Injeção inteligente de Markdown bruto diretamente no content_md
echo "# Crônicas de Kyralin\nO céu se abriu em três constelações..." | dart run tools/asterism_cli/bin/asterism_cli.dart node patch --json "{\"id\":\"hero-1\"}" --stdin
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

## 🧪 Qualidade de Software & Testes

O monorepo é integralmente coberto por testes automatizados executados de ponta a ponta:
- **Suíte Total:** **59 testes automatizados** (100% de aprovação).
  - `packages/cli_protocol`: 9 testes (DTOs, envelopes, validação de requisições).
  - `packages/core_engine`: 40 testes (banco SQLite, integridade referencial, streams reativas, event sourcing e despachante IPC).
  - `apps/desktop_app`: 7 testes (widgets de shell, ciclo de vida e runner IPC).
  - `tools/asterism_cli`: 3 testes E2E (handshake WebSocket real, fallback de portas e execução de comandos).
- **Análise Estática:** 0 avisos e 0 erros via `dart analyze .`.
- **Formatação:** 100% conforme o guia oficial do Dart (`dart format`).

---

## 🗺️ Roadmap de Milestones (GitHub)

- [x] **M1: Micro-Kernel & Grafo SQLite (v0.1):** Shell Zero-State + Banco SQLite (5 tabelas) + Event Sourcing.
- [x] **M2: Ponte IPC & asterism-cli (v0.2):** Servidor WebSocket local + CLI com suporte a `--stdin` e JSON Envelope.
- [ ] **M3: Motor de Layout & html_sandbox (v0.3):** Renderizador recursivo JSON-to-Widget + Editor Markdown + WebView com bridge JS.
- [ ] **M4: Olhos do Agente (Visão) & ACP (v0.4):** Captura anotada da GPU com `RepaintBoundary` + telemetria de overflow + integração de chat.
- [ ] **M5: Primitivas Espaciais & Grafos (v0.5):** Mapas fractais 2D (`SpatialCanvas`), grafos relacionais e suporte a glifos SVG (caso "Kyralin").

---

## 📜 Licença
Community Edition licenciada sob [MIT License](LICENSE).

