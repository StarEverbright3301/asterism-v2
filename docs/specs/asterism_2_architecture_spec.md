# Asterism 2.0 — Especificação Arquitetural de Referência (ARS)
**Documento de Engenharia & Arquitetura de Software**  
**Autor:** O Reitor (*The Rector*), Estrategista Máximo de Arquitetura  
**Data:** Outubro de 2026 | **Versão:** 2.0.0-PROPOSAL  
**Status:** Aguardando Aprovação do Gate Humano 1 (Pedro)

---

## 1. Visão Executiva e Mudança de Paradigma

### 1.1. O Problema da Versão Legada (Asterism 1.0)
A primeira tentativa do Asterism caiu na **"Armadilha das Telas Fixas"**:
- Telas rígidas para "Personagens", "Linha do Tempo", "Pastas" e "Editor" codificadas de forma engessada no Flutter.
- Qualquer nova necessidade de escrita ou organização (como sistemas mágicos, linguagens fictícias, mapas fractais ou linhagens) exigia novas telas, novos modelos de dados no SQLite/Supabase e manutenção exponencial.
- O resultado foi um app sobrecarregado, difícil de evoluir e considerado pelo próprio autor como *"malfeito desde o início e abandonado"*.

### 1.2. A Filosofia do Asterism 2.0: Motor de Software Maleável (*Malleable Software Engine*)
O Asterism 2.0 abandona a ideia de ser um "aplicativo de escrita pronto" e assume sua verdadeira identidade:
> *"O Asterism é o céu escuro; os nós de dados são estrelas; e o agente de IA traça as constelações sob demanda enquanto você conversa com ele."*

1. **Estado Zero (*Zero-State Canvas*):** Ao abrir o app pela primeira vez, não há menus pré-definidos, formulários fixos ou dashboards prontos. Apenas um `WorkspaceCanvas` limpo e um `ChatDrawer` lateral.
2. **Manipulação em Tempo Real via ACP & CLI:** O usuário conversa em linguagem natural; o agente decompõe o raciocínio e executa comandos atômicos na ferramenta de linha de comando local (`asterism-cli`) conectada ao app aberto via IPC WebSocket.
3. **Loop Visual Obrigatório (*Set-of-Mark Vision Loop*):** A cada alteração estrutural, o agente invoca `asterism-cli inspect screenshot --annotate`, recebendo uma imagem anotada da GPU (`RepaintBoundary`) com caixas de limites e telemetria de overflow para auto-corrigir a UI antes de responder ao usuário.
4. **Generalização Universal:** Embora comece focado em Escritores e Mestres de RPG (nicho de alta complexidade e engajamento), a arquitetura é agnóstica a domínio — servindo para estudantes de medicina, desenvolvedores de jogos, planejadores financeiros ou pesquisadores acadêmicos.

---

## 2. Estratégia de Negócio Open-Core & Monorepo

```
                                  ┌──────────────────────────────────────────────┐
                                  │            ASTERISM ECOSYSTEM                │
                                  └──────────────────────┬───────────────────────┘
                                                         │
                        ┌────────────────────────────────┴────────────────────────────────┐
                        ▼                                                                 ▼
      ┌───────────────────────────────────┐                             ┌───────────────────────────────────┐
      │  COMMUNITY EDITION (OPEN SOURCE)  │                             │   COMMERCIAL EDITION (PRO/CLOUD)  │
      ├───────────────────────────────────┤                             ├───────────────────────────────────┤
      │ • Repositório Público no GitHub   │                             │ • Repositório Privado             │
      │ • Desktop Windows Nativo          │                             │ • Web, Android, iOS e Windows     │
      │ • SQLite Local-First              │                             │ • Supabase Realtime + Auth        │
      │ • asterism-cli + ACP              │                             │ • Agente Integrado na Nuvem       │
      │ • BYOK / Modelos Locais (Ollama)  │                             │ • Freemium (Créditos) + BYOK Pro  │
      │ • Custo de Infraestrutura: R$ 0   │                             │ • Marketplace de Blueprints       │
      │ • Foco: Devs, Hackers, Autores PC │                             │ • Publicação Web ("Modo Leitor")  │
      └─────────────────┬─────────────────┘                             └─────────────────┬─────────────────┘
                        │                                                                 │
                        └───────────────────────────────┬─────────────────────────────────┘
                                                        │
                                                        ▼
                                        ┌───────────────────────────────┐
                                        │          CORE ENGINE          │
                                        │ (Banco, Primitivas & Protocol)│
                                        └───────────────────────────────┘
```

### 2.1. Estrutura do Monorepo
Para garantir que 100% das melhorias na engine beneficiem tanto a versão comunitária quanto a comercial sem duplicação de esforço:

```text
asterism/
├── packages/
│   ├── core_engine/          # SQLite agnóstico, Event Sourcing, Streams Reativas e as 8 Primitivas
│   └── cli_protocol/         # Definições de comandos JSON, DTOs, schemas de entrada/saída e validações
├── apps/
│   └── desktop_app/          # Executável Windows Desktop (WorkspaceCanvas + ChatDrawer + Servidor IPC)
├── tools/
│   └── asterism-cli/         # Binário de linha de comando Dart/AOT compilado para Windows (.exe)
└── docs/
    ├── specs/                # Especificações das 8 primitivas e protocolo IPC
    └── adrs/                 # Architecture Decision Records
```

---

## 3. Os 4 Átomos Agnósticos e o Event Sourcing (SQLite)

O banco de dados SQLite do Asterism 2.0 possui **estritamente 5 tabelas**. Nenhuma tabela de domínio de negócio (ex: "personagem", "capítulo", "tarefa") é codificada no banco.

```
                      ┌────────────────┐
                      │    schemas     │
                      │ (id, fields)   │
                      └───────┬────────┘
                              │ 1:N
                              ▼
                      ┌────────────────┐       source:target       ┌────────────────┐
                      │     nodes      │◄─────────────────────────►│     edges      │
                      │ (data, content)│           N:M             │(coords, rels)  │
                      └───────┬────────┘                           └────────────────┘
                              │
                              │ lido por
                              ▼
                      ┌────────────────┐                           ┌────────────────┐
                      │     views      │                           │   events_log   │
                      │(layout_tree)   │                           │(undo / redo)   │
                      └────────────────┘                           └────────────────┘
```

### 3.1. DDL das 5 Tabelas Relacionais-Grafo

```sql
-- 1. SCHEMAS: Moldes conceituais criados pelo usuário ou agente sob demanda
CREATE TABLE IF NOT EXISTS schemas (
  id TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  fields_json TEXT NOT NULL DEFAULT '{}', -- Definição de tipos: string, text, number, boolean, enum, svg_path, image_uri, node_ref, time_point
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

-- 2. NODES: Qualquer entidade crua do universo (personagem, cena, runa, mapa, nota)
CREATE TABLE IF NOT EXISTS nodes (
  id TEXT PRIMARY KEY,
  schema_id TEXT REFERENCES schemas(id) ON DELETE SET NULL,
  label TEXT NOT NULL,
  tags_json TEXT NOT NULL DEFAULT '[]',   -- Tags livres para busca rápida
  data_json TEXT NOT NULL DEFAULT '{}',   -- Metadados flexíveis tipados pelo schema
  content_md TEXT NOT NULL DEFAULT '',    -- Texto longo / corpo de escrita Markdown
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

-- 3. EDGES: Conexões, relações semânticas, cronologia e coordenadas espaciais
CREATE TABLE IF NOT EXISTS edges (
  id TEXT PRIMARY KEY,
  source_id TEXT NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
  target_id TEXT NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
  relation TEXT NOT NULL,                -- Ex: "encontrada_em", "falsificada_de", "proximo_capitulo", "odeia"
  meta_json TEXT NOT NULL DEFAULT '{}',  -- Ex: {"x": 0.42, "y": 0.35, "order": 1, "drill_down_node": "map_02"}
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_edges_source ON edges(source_id);
CREATE INDEX IF NOT EXISTS idx_edges_target ON edges(target_id);
CREATE INDEX IF NOT EXISTS idx_edges_relation ON edges(relation);

-- 4. VIEWS: Árvore JSON de layout da tela renderizada pelo motor
CREATE TABLE IF NOT EXISTS views (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  layout_tree_json TEXT NOT NULL,        -- Árvore recursiva das 8 primitivas visuais
  is_active INTEGER NOT NULL DEFAULT 0,  -- View atualmente projetada no WorkspaceCanvas
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

-- 5. EVENTS_LOG: Máquina do tempo, Undo/Redo atômico e sincronização delta
CREATE TABLE IF NOT EXISTS events_log (
  event_id TEXT PRIMARY KEY,
  command TEXT NOT NULL,                 -- Ex: "node.upsert", "view.set-tree", "edge.link"
  affected_ids TEXT NOT NULL,            -- Array JSON de IDs modificados
  before_state_json TEXT,                -- Snapshot do estado anterior para reversão reversa
  after_state_json TEXT,                 -- Snapshot do novo estado
  timestamp INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_events_timestamp ON events_log(timestamp);
```

---

## 4. O Catálogo das 8 Primitivas Visuais (`core_engine`)

O motor de interface (*JSON-to-Widget*) lê o nó raiz da View ativa e compõe a tela recursivamente combinando 8 primitivas:

| # | Primitiva | Propósito | Comportamento Reativo & Recursos |
|---|---|---|---|
| 1 | **`split`** | Divisor de layout | Divide espaço na horizontal ou vertical (`ratio: 0.0-1.0`). Divisores arrastáveis que persistem proporção. Em telas < 768px (mobile), converte-se em abas deslizantes. |
| 2 | **`tabs`** | Agrupador em abas | Agrupa múltiplos módulos ocupando o mesmo espaço físico, alternando por abas superiores elegantes. |
| 3 | **`rich_buffer`** | Editor de escrita longa | Editor Markdown imersivo vinculado a um nó ou sequência de nós (`order`). Suporte a menções `@` rápidas que criam `edges` automáticas. |
| 4 | **`property_inspector`**| Ficha dinâmica de propriedades | Renderizador de formulário/cards a partir do schema do nó. Suporta inputs numéricos, enums coloridos, links para outros nós e renderização de vetores `svg_path`. |
| 5 | **`html_sandbox`** | Sandbox Web com Bridge JS | WebView isolado que renderiza qualquer HTML/CSS/JS (gerado por IA ou importado). Injeta nativamente a ponte **`window.asterism`** para queries e mutações em tempo real no SQLite! |
| 6 | **`spatial_canvas`** | Mapa 2D Fractal Interativo | Canvas com pan/zoom (`InteractiveViewer`). Fundo com imagem importada, gerada por IA ou `procedural_svg`. Pinos derivados de `edges` com coordenadas `(x, y)` e navegação fractal (`drill_down_node`). |
| 7 | **`graph_canvas`** | Grafo de relações / Linhagem | Visualizador dinâmico de nós e conexões com física de repulsão ou hierarquia em árvore (árvores genealógicas, relações de intriga, linhagem de runas). |
| 8 | **`axis_track`** | Linha do tempo / Cronologia | Eixo horizontal ou vertical com suporte a múltiplas raias (*swimlanes* por personagem, facção ou localização) baseado em propriedades temporais ou ordem. |

---

## 5. A Ponte JavaScript (`window.asterism`) no `html_sandbox`

A primitiva `html_sandbox` é o "coringa infinito" do Asterism 2.0. Qualquer ferramenta que ainda não tenha primitiva nativa (calculadora financeira, teclado rúnico, simulador de combate de RPG) pode ser montada pelo agente em segundos gerando HTML/JS acoplado ao banco:

```javascript
// Contrato exposto nativamente no contexto do WebView:
window.asterism = {
  nodes: {
    query: async (filter) => { /* Retorna nós por schema, tag ou busca textual */ },
    get: async (nodeId) => { /* Retorna dados completos do nó */ },
    upsert: async (nodeData) => { /* Cria ou atualiza nó */ },
    patch: async (nodeId, dataPatch) => { /* Modifica propriedades do data_json */ }
  },
  edges: {
    link: async (fromId, toId, relation, meta) => { /* Cria aresta com metadados */ },
    unlink: async (fromId, toId, relation) => { /* Remove aresta */ },
    query: async (filter) => { /* Busca arestas conectadas */ }
  },
  view: {
    selectNode: (nodeId) => { /* Notifica painéis adjacentes para focar no nó */ },
    patchProps: (viewId, props) => { /* Ajusta propriedades visuais */ }
  }
};
```

---

## 6. Loop de Visão Computacional (*Set-of-Mark*) & CLI

### 6.1. Contrato da CLI (`asterism-cli`)
- **Comunicação:** WebSocket local em `127.0.0.1:49152` com discovery em `~/.asterism/runtime.json`.
- **Entrada Segura (Windows Safe):** Aceita argumentos inline ou `--stdin` (essencial para scripts PowerShell e payloads JSON complexos sem conflitos de escape de aspas).
- **Saída Padronizada (JSON Envelope):**
```json
{
  "ok": true,
  "event_id": "evt_01J9X8A2B",
  "command": "node.upsert",
  "affected_ids": ["rm_vael"],
  "data": { "id": "rm_vael", "schema": "runa_mae" },
  "ui_warnings": []
}
```

### 6.2. Inspeção Visual com RepaintBoundary
Com o comando `asterism-cli inspect screenshot --annotate`:
1. O Flutter captura o buffer da GPU da janela principal via `RenderRepaintBoundary.toImage()`.
2. Quando a flag `--annotate` é fornecida, um layer temporário desenha caixas delimitadoras e etiquetas com `[#view_id | LxA | Status]` sobre cada módulo antes da gravação do PNG.
3. O comando retorna o caminho absoluto da imagem e uma matriz de telemetria identificando:
   - Alertas de overflow horizontal e vertical.
   - Painéis com largura ou altura crítica (< 180px).
   - Elementos sobrepostos no `spatial_canvas`.

---

## 7. Reutilização de Infraestrutura (Supabase & Google Cloud)

O Pedro já possui configurações legadas no Google Cloud e Supabase. O diagnóstico arquitetural d'O Reitor confirma a recomendação:
- **MANTER & REUTILIZAR:**
  1. Google Cloud Project com OAuth 2.0 (Login Google já homologado para Web/Android/iOS).
  2. Vertex AI / Gemini API Keys no Google Cloud para o Agente Integrado.
  3. Projeto Supabase (Auth, Storage para imagens de mapas e infraestrutura global).
- **DESCARTAR / RECRIAR:**
  1. Dropar todas as tabelas legadas com esquemas engessados no esquema `public` do Supabase.
  2. Aplicar o novo schema relacional com suporte a `JSONB` nativo, multi-workspace e Row Level Security (RLS) para publicação de links com modo leitor (`is_public_readonly`).
- **ISOLAMENTO TEMPORAL:** A infraestrutura em nuvem fica preservada e é ativada apenas na Milestone Comercial (M6). As Milestones M1 a M5 rodam **100% locais** para acelerar o ciclo de desenvolvimento em 10x sem dependências de rede ou login.

---

## 8. Plano de Transição do Repositório GitHub

### 8.1. Diagnóstico do Repositório Atual
- O repositório atual `StarEverbright3301/asterism` é privado e contém 27 issues abertas de uma versão legada baseada no paradigma antigo de telas fixas.
- **Diretriz de Transição Recomendada:**
  1. Renomear o repositório atual para `StarEverbright3301/asterism-legacy` e arquivá-lo (Archive repository).
  2. Criar um repositório novo e limpo: `StarEverbright3301/asterism` (público ou privado conforme preferência do Pedro).
  3. Configurar as 8 Labels arquiteturais, as 5 Milestones e as 12 Issues estruturais com DoD via script automatizado `gh`.

### 8.2. As 8 Labels Padronizadas
1. `core:database` (`#1D76DB`) — SQLite, Grafo de Nodes/Edges, Schemas e Event Sourcing.
2. `core:ipc-cli` (`#0E8A16`) — Servidor WebSocket local e executável `asterism-cli`.
3. `ui:engine` (`#5319E7`) — Motor JSON-to-Widget, SplitPanes, Tabs e Layout Tree.
4. `ui:primitives` (`#D93F0B`) — RichBuffer, PropertyInspector, SpatialCanvas, GraphCanvas, AxisTrack.
5. `ui:html-sandbox` (`#FBCA04`) — WebView local e ponte JS `window.asterism`.
6. `ai:vision-acp` (`#E99695`) — Captura de viewport (screenshot), overlays e System Prompt ACP.
7. `priority:P0` (`#B60205`) — Crítico / Bloqueante para o fluxo principal.
8. `priority:P1` (`#FF9F1C`) — Essencial para fechar a Milestone.

### 8.3. As 5 Milestones do Asterism 2.0
- **M1: Micro-Kernel & Grafo SQLite (v0.1)** — Shell em branco no Windows + Banco SQLite agnóstico + Event Sourcing com Undo.
- **M2: Ponte IPC & asterism-cli (v0.2)** — Comunicação externa via WebSocket local + CLI funcional com payloads via `--stdin`.
- **M3: Motor de Layout & html_sandbox (v0.3)** — Renderizador recursivo de layouts + editor Markdown + WebView conectado com `window.asterism`.
- **M4: Olhos do Agente (Visão) & ACP (v0.4)** — Captura de prints anotados da GPU + integração de chat com protocolo de agente.
- **M5: Primitivas Espaciais & Grafos (v0.5)** — Mapas fractais 2D (`SpatialCanvas`), grafos relacionais (`GraphCanvas`) e suporte vetorial SVG (caso de uso "Kyralin" 100% funcional).

---

## 9. Fatiamento Vertical Atômico da Milestone 1 (M1)

Para execução cirúrgica pelo **Artífice** (`the-craftsman`) e auditoria factual pelo **Auditor** (`the-auditor`), a M1 é decomposta em 3 fatias verticais curtas e independentes:

### Fatia 1.1: Setup do Monorepo e Shell Zero-State
- **Escopo:** Tamanho M (3-4 arquivos)
- **Objetivo Único:** Inicializar a estrutura de pacotes Flutter/Dart e exibir a janela principal Windows limpa contendo apenas o `WorkspaceCanvas` (vazio) e o `ChatDrawer` (retrátil).
- **Arquivos Alvo:**
  - `packages/core_engine/pubspec.yaml` `[NEW]`
  - `packages/cli_protocol/pubspec.yaml` `[NEW]`
  - `apps/desktop_app/pubspec.yaml` `[NEW]`
  - `apps/desktop_app/lib/main.dart` `[NEW]`
  - `apps/desktop_app/lib/ui/workspace_canvas.dart` `[NEW]`
  - `apps/desktop_app/lib/ui/chat_drawer.dart` `[NEW]`
- **Contrato Técnico:**
  ```dart
  class WorkspaceCanvas extends StatelessWidget {
    final Widget? child;
    const WorkspaceCanvas({super.key, this.child});
  }
  class ChatDrawer extends StatefulWidget {
    final bool isOpen;
    final ValueChanged<bool> onToggle;
  }
  ```
- **Critério de Verificação (DoD):**
  - Janela Windows abre em tela cheia/dimensionada com fundo neutro.
  - O `ChatDrawer` expande e retrai sem quebra de renderização nem travamento.
  - Análise estática `flutter analyze` 100% limpa.
  - Widget test validando o comportamento do drawer e canvas.

### Fatia 1.2: Banco Grafo-Relacional SQLite (5 Tabelas) + Streams Reativas
- **Escopo:** Tamanho M (4-5 arquivos)
- **Objetivo Único:** Criar a camada de banco agnóstico no `core_engine` com as tabelas `schemas`, `nodes`, `edges`, `views` e `events_log`, expondo Streams reativas para a UI.
- **Arquivos Alvo:**
  - `packages/core_engine/lib/database/sqlite_engine.dart` `[NEW]`
  - `packages/core_engine/lib/database/schema_definition.dart` `[NEW]`
  - `packages/core_engine/lib/repositories/graph_repository.dart` `[NEW]`
  - `packages/core_engine/lib/models/node_entity.dart` `[NEW]`
  - `packages/core_engine/lib/models/edge_entity.dart` `[NEW]`
  - `packages/core_engine/lib/models/view_definition.dart` `[NEW]`
- **Contrato Técnico:**
  ```dart
  abstract class GraphRepository {
    Future<void> upsertSchema(SchemaDefinition schema);
    Future<void> upsertNode(NodeEntity node);
    Future<void> patchNode(String id, Map<String, dynamic> dataPatch);
    Future<void> linkEdge(EdgeEntity edge);
    Future<void> unlinkEdge(String sourceId, String targetId, String relation);
    Future<void> setActiveView(ViewDefinition view);
    Stream<List<NodeEntity>> watchNodes({String? schemaId, String? tag});
    Stream<ViewDefinition?> watchActiveView();
  }
  ```
- **Critério de Verificação (DoD):**
  - Execução de testes unitários com banco in-memory (`:memory:`).
  - Teste de integridade referencial: deletar um nó remove automaticamente as arestas ligadas a ele (`ON DELETE CASCADE`).
  - Teste de Streams: mutação em nó emite novo evento na Stream correspondente em menos de 10ms.

### Fatia 1.3: Event Sourcing, Undo/Redo Atômico e Snapshots
- **Escopo:** Tamanho S (2-3 arquivos)
- **Objetivo Único:** Registrar cada comando de mutação no `events_log` com snapshot reverso e implementar reversão atômica (`undo`).
- **Arquivos Alvo:**
  - `packages/core_engine/lib/events/event_sourcing_manager.dart` `[NEW]`
  - `packages/core_engine/lib/events/mutation_event.dart` `[NEW]`
  - `packages/core_engine/test/events/event_sourcing_test.dart` `[NEW]`
- **Contrato Técnico:**
  ```dart
  class EventSourcingManager {
    Future<String> recordEvent({
      required String command,
      required List<String> affectedIds,
      required Map<String, dynamic>? beforeState,
      required Map<String, dynamic>? afterState,
    });
    Future<bool> undo({int steps = 1});
    Future<String> createSnapshot(String snapshotName);
    Future<bool> restoreSnapshot(String snapshotName);
  }
  ```
- **Critério de Verificação (DoD):**
  - Teste unitário criando um nó via repositório, disparando `undo()` e comprovando factual e deterministicamente que o nó deixou de existir no SQLite.
  - Teste unitário de alteração de campo (`patch`), disparando `undo()` e comprovando que o valor anterior foi restaurado com perfeição.

---

## 10. Conclusão & Próximo Passo do Sexteto
Esta especificação estabelece as bases científicas e arquiteturais para o Asterism 2.0. Com a aprovação formal do Pedro no **Gate Humano 1**, O Maestro poderá:
1. Executar a transição do repositório no GitHub via `setup-asterism-v2.ps1`.
2. Acionar O Artífice (`the-craftsman`) para implementar a Fatia 1.1 da Milestone 1.
3. Acionar O Auditor (`the-auditor`) para auditoria factual contra stubs e análise estática 100% limpa.
