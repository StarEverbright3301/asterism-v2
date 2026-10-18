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
│   ├── core_engine/          # SQLite agnóstico, Event Sourcing, Streams Reativas e as 8 Primitivas
│   └── cli_protocol/         # DTOs, schemas de comandos JSON e validação IPC
├── apps/
│   └── desktop_app/          # Flutter Desktop Windows (WorkspaceCanvas + ChatDrawer + IPC Server)
├── tools/
│   └── asterism-cli/         # Binário de linha de comando para agentes ACP
└── docs/
    ├── specs/                # Especificações técnicas e manuais de primitivas
    └── adrs/                 # Architecture Decision Records
```

---

## 🗺️ Roadmap de Milestones (GitHub)

- **M1: Micro-Kernel & Grafo SQLite (v0.1):** Shell Zero-State + Banco SQLite (5 tabelas) + Event Sourcing.
- **M2: Ponte IPC & asterism-cli (v0.2):** Servidor WebSocket local + CLI com suporte a `--stdin` e JSON Envelope.
- **M3: Motor de Layout & html_sandbox (v0.3):** Renderizador recursivo JSON-to-Widget + Editor Markdown + WebView com bridge JS.
- **M4: Olhos do Agente (Visão) & ACP (v0.4):** Captura anotada da GPU com `RepaintBoundary` + telemetria de overflow + integração de chat.
- **M5: Primitivas Espaciais & Grafos (v0.5):** Mapas fractais 2D (`SpatialCanvas`), grafos relacionais e suporte a glifos SVG (caso "Kyralin").

---

## 📜 Licença
Community Edition licenciada sob [MIT License](LICENSE).
