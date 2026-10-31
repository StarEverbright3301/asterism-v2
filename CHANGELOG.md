# Changelog — Asterism 2.0

Todas as alterações notáveis neste projeto serão documentadas neste arquivo.
O formato é baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/)
e este projeto adere ao [Versionamento Semântico](https://semver.org/lang/pt-BR/).

---

## [0.10.0+10] - 2026-10-31 — Milestone 9: Refinamento Radical & Eliminação de Placebos (#27)

Décimo release do Asterism 2.0, executando a Abordagem A (Refinamento Radical) e erradicando 100% dos stubs e placebos arquiteturais identificados nas Milestones 1 a 8: tipografia nativa oficial embutida, editor Markdown híbrido com modo livro (*Book View*), Edge WebView2 real no Windows com bridge procedural bidirecional e cérebro agêntico ACP com catálogo formal de ferramentas e loop multi-turn real.

#### Adicionado
- **Pilar 1 — Tipografia Nativa Oficial (`Inter` + `JetBrains Mono` — #27):**
  - Integração do pacote `google_fonts: ^8.2.1` no `apps/desktop_app`.
  - Configuração do `AsterismTokens.sans()` com fallback para tipografia de alta legibilidade de livro e `AsterismTokens.mono()` com `JetBrains Mono` para código, IDs e telemetria.
  - Atualização dos temas claro e escuro (`AsterismTokens.dark` / `AsterismTokens.light`) com `TextTheme` proporcional em conformidade com o design template.
- **Pilar 2 — Editor Markdown Híbrido com Modo Livro (`rich_buffer_primitive.dart` — #27):**
  - Barra superior de alternância fluida entre **Modo Escrita** (edição contínua em prosa com debounce, autosave e menu de menções `@`) e **Modo Livro** (leitura imersiva com renderização Markdown rica via `flutter_markdown`).
  - Flush atômico de alterações pendentes ao alternar modos e restauração de foco ao retornar à escrita.
  - Estilização tipográfica proporcional para títulos (`h1`, `h2`, `h3`), parágrafos, blocos de citação e blocos de código com cores e bordas derivadas da paleta `AsterismPalette`.
  - Layout resiliente em painéis estreitos com tratamento de overflow em divisões fracionárias de viewport.
- **Pilar 3 — Edge WebView2 Nativo Real no Windows & Adapter Headless (`html_sandbox_primitive.dart`, `webview_adapter.dart` — #27):**
  - Integração do plugin `webview_windows: ^0.4.0` para execução real de scripts JavaScript procedurais no Windows Desktop.
  - Criação da abstração `AsterismWebviewAdapter` com implementações `WindowsWebviewAdapter` (Edge WebView2 em produção) e `HeadlessWebviewAdapter` (execução determinística sem GPU para `flutter test`).
  - Injeção automática da ponte `window.asterism` via `AsterismJsBridge.injectionScript` e despacho bidirecional assíncrono via `postMessage` conectado ao `IpcCommandDispatcher` e persistência SQLite.
- **Pilar 4 — Catálogo Unificado de Tools & Loop Agêntico Multi-Turn (`packages/core_engine/lib/acp/` — #27):**
  - Criação do `AcpToolsCatalog` formalizando os schemas JSON Schema das ferramentas nos 5 domínios fundamentais (`schema_upsert`, `node_upsert`, `node_patch`, `node_query`, `node_get`, `edge_link`, `edge_unlink`, `view_set_tree`, `view_mount_html`, `state_undo`, `inspect_screenshot`).
  - Conversores de formato nativo para APIs de terceiros: `toOpenAiTools()`, `toGeminiTools()` e `toAnthropicTools()`.
  - Mapeamento determinístico de tool calls para `CommandRequest` via `mapToolCallToCommand`.
  - Implementação do loop multi-turn com tool calling iterativo no `AcpAgentController.sendUserMessage()`: processamento encadeado de ferramentas (até 5 passos) com execução factual no SQLite e disparo automático do Loop Obrigatório de Visão em mutações de layout.
  - Atualização do `ByokHttpAcpTransport` para despacho de ferramentas nativas e recepção de `tool_calls` / `functionCall` / `tool_use`.

#### Testes e Qualidade
- Suíte completa de testes expandida para **147 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 69/69 testes (incluindo `acp_multi_turn_tool_calling_test.dart` e `ipc_server_test.dart` com polling anti-flaky).
  - `tools/asterism_cli`: 8/8 testes E2E.
  - `apps/desktop_app`: 54/54 testes (incluindo `asterism_typography_test.dart`, `rich_buffer_hybrid_test.dart` e `html_sandbox_webview_test.dart`).
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente com `dart format .`.

---

## [0.9.0+9] - 2026-10-31 — Milestone 8: View de Configurações Completa, Cofre BYOK Mascarado & Manutenção SQLite VACUUM (#23)

Nono release do Asterism 2.0, entregando a view dedicada de Configurações em duas colunas (`SettingsWorkspaceView` — Página 3 do molde *Asterism Core — Workspace Shell*) com 4 categorias integradas ao runtime real: **Geral e Agente**, **Aparência** (Dark/Light em tempo real), **Modelos BYOK** (cofre isolado em `~/.asterism/credentials.json` com máscara `sk-...` e zero vazamento em `acp_config.json`) e **Banco e armazenamento** (manutenção `VACUUM` + `PRAGMA wal_checkpoint(TRUNCATE)` pausando watchers sem `SQLITE_BUSY`, gerenciamento de Snapshots e exportação JSON).

#### Adicionado
- **Fatia 8.1 — `SettingsWorkspaceView` em 2 Colunas & Aba `Geral e Agente` (`apps/desktop_app/lib/ui/settings/settings_workspace_view.dart`, `shell_scaffold.dart` e `acp_settings_dialog.dart` — #23):**
  - Layout em 2 colunas fiel à Página 3 do molde: menu lateral de `240px` com botão `← Voltar ao workspace`, busca local instantânea (`Buscar configurações...`) e as 4 categorias (`⚙ Geral e Agente`, `◐ Aparência`, `⬡ Modelos BYOK`, `▤ Banco e armazenamento`) + área de conteúdo com cabeçalho breadcrumb (`Configurações / <Categoria Ativa>`).
  - Acionamento direto pelo rodapé `Configurações & Perfil` da `NodeExplorerSidebar`, pela pílula `⚙ Configurações` na `WorkspaceTaskbar` e pelo atalho **"Abrir painel completo"** no `AcpSettingsDialog`.
  - **Aba 1 (`Geral e Agente`):**
    - Seção **NOVAS THREADS DO AGENTE:** seletor do Agente padrão (`Built-in`, `Ollama Local`, `Claude Code CLI`, `Gemini CLI`, `Codex CLI`, `BYOK HTTP`) com botão **"Auto-Detectar no PC"**, input de modelo customizado + chips rápidos (`claude-opus-4-7`, `gpt-5.3-codex`, `gemini-2.5-pro`, `llama-3.3-70b-local`), pílulas segmentadas de Esforço de Raciocínio (`Baixo`, `Médio`, `Alto`, `Extra alto`), Permissões padrão (`Acesso total`, `Perguntar antes`, `Somente leitura`) e toggle funcional **"Confirmar antes de aplicar diff no grafo"** (`confirmBeforeApplyDiff`) persistido em `acp_config.json` e respeitado no `ChatDrawer`.
    - Seção **ORGANIZAÇÃO:** seletor de pasta padrão para novos nós (`folder:Personagens`, `folder:Facções`, `folder:Locais`, `folder:Cenas`, `folder:Notas`) e toggle de auto-layout do grafo (`autoLayoutGraphOnCreate`).
- **Fatia 8.2 — Aba `Aparência` (Dark/Light Real-Time) & Aba `Modelos BYOK` com Cofre Isolado (`settings_workspace_view.dart` — #23):**
  - **Aba 2 (`Aparência`):** Alternância reativa imediata entre **Escuro** (`#09090B`, surface `#18181B`, acento âmbar `#F59E0B`) e **Claro** (`#FAFAFA`, surface `#FFFFFF`, acento âmbar `#D97706`) refletida instantaneamente em toda a moldura do `AsterismApp`, além de indicador de tipografia ativa (`Geist Sans · Geist Mono · 13px`).
  - **Aba 3 (`Modelos BYOK`):** Gerenciamento de credenciais para **OpenAI API Key**, **Anthropic API Key**, **Google Gemini API Key** e **Endpoint Ollama Local** (`http://127.0.0.1:11434`), com exibição mascarada (`AcpCredentials.maskKey`, ex.: `sk-...9f4a`), botão Mostrar/Ocultar e gravação exclusiva em `~/.asterism/credentials.json` via `AcpCredentialsStore` (garantindo que `acp_config.json` jamás armazene chaves secretas em texto puro).
- **Fatia 8.3 — Aba `Banco e armazenamento`: `VACUUM` Seguro Pausando Watchers, Snapshots & Exportação JSON (`settings_workspace_view.dart` — #23):**
  - **Aba 4 (`Banco e armazenamento`):** Cartão de diagnóstico do arquivo `.asterism.db` ativo (`SQLite 3 · WAL · FTS5`, caminho completo, tamanho em bytes/KB e contadores de nós e schemas), botão **"Compactar banco (VACUUM)"** que executa `PRAGMA wal_checkpoint(TRUNCATE); VACUUM;` via `WorkspaceManager.compactActiveWorkspace()` / `repository.compactDatabase()` sem disparar `SQLITE_BUSY` com streams ativas, criação e restauração de Snapshots nomeados (`state.create_snapshot`, `state.list_snapshots`, `state.restore_snapshot`) e exportação integral do mundo em JSON.

#### Testes e Qualidade
- Suíte completa de testes expandida para **142 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 67/67 testes.
  - `tools/asterism_cli`: 8/8 testes E2E.
  - `apps/desktop_app`: 51/51 testes (incluindo os 5 novos testes de widget e integração em `settings_workspace_view_test.dart` validando navegação pelas 4 abas, persistência em `acp_config.json`, alternância Dark/Light em tempo real, isolamento estrito de chaves BYOK em `credentials.json` com máscara `sk-...` e manutenção SQLite `VACUUM` + Snapshots + Exportação JSON).
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

---

## [0.8.0+8] - 2026-10-31 — Milestone 7: Workspace Shell Chrome, Manipulação Direta & Time Machine FK Guard (#22)

Oitavo release do Asterism 2.0, entregando a moldura completa de sistema operacional maleável (*Workspace Shell Chrome*) em conformidade com o design system OKLCH (`AsterismTokens`), autonomia humana via diálogos de manipulação direta (criação de nós, schemas e views sem depender de um agente ACP ativo) e a máquina do tempo interativa (`Time Machine`) com reversão LIFO sequencial (`revertToEvent`) e reversão cirúrgica (`cherryPickRevertEvent`) protegida por guarda de integridade referencial (*FK Guard*).

#### Adicionado
- **Fatia 7.1 — TopBar 40px, Paleta Global `Ctrl+K`, Node Explorer Sidebar 248px & Manipulação Direta (`apps/desktop_app/lib/ui/shell/` e `ui/dialogs/` — #22):**
  - Barra superior `AsterismTopBar` (`40px`, `asterism_top_bar.dart`) com marca **Asterism** (`v0.8`), seletor do mundo ativo com atalho para o `WelcomeHubView`, gatilho central da paleta global (`Buscar nós, comandos, schemas... Ctrl+K`), pílula de status IPC (`ws://127.0.0.1:42100 · WAL`), alternador de tema (`Dark` / `Light`) e botão de abertura/fechamento da gaveta do Agente ACP (`Ctrl+J`).
  - Paleta de comandos global `CommandPaletteDialog` (`command_palette_dialog.dart`) acionada via atalho `Ctrl+K` (ou clique na TopBar), com filtragem instantânea em tempo real dos nós do grafo SQLite e catálogo de ações rápidas de workspace.
  - Barra lateral `NodeExplorerSidebar` (`248px`, `node_explorer_sidebar.dart`) exibindo a árvore reativa de pastas derivadas das tags `folder:<Nome>` com contadores de itens, seleção sincronizada via `WorkspaceSelectionScope`, rodapé com estatísticas de `schemas`, `views` e `event_log`, e botões de criação rápida (`＋ Nó`, `＋ Schema`).
  - Diálogos de manipulação direta humana (`quick_entity_dialogs.dart`) permitindo operar o workspace com 100% de autonomia mesmo com o Agente ACP offline: `QuickNodeDialog` (criação/edição de nós com pasta `folder:*`, schema opcional e conteúdo Markdown), `QuickSchemaDialog` (definição de schemas tipados) e `QuickViewManagerDialog` (alternância e criação de views Split, Grafo, Editor ou Mapa).
- **Fatia 7.2 — Workspace Taskbar 38px, StatusBar 26px & Alinhamento Visual do `ChatDrawer` (`apps/desktop_app/lib/ui/shell/` e `ui/chat_drawer.dart` — #22):**
  - Barra de janelas `WorkspaceTaskbar` (`38px`, `workspace_taskbar.dart`) apresentando pílulas dos painéis abertos na `ViewDefinition` ativa (`Grafo`, `Editor`, `Mapa`, `Timeline`, `Inspector`, `Sandbox`), botão `＋ Painel` e controles de preset de layout (`Split`, `Grid`, `Focus`) que persistem a árvore de layout diretamente no SQLite.
  - Barra de status inferior `WorkspaceStatusBar` (`26px`, `workspace_status_bar.dart`) com indicadores em tempo real do motor SQLite (`WAL · FTS5`), contagem de nós e arestas do mundo, status do loop visual (`inspect.screenshot --annotate`) e modelo ACP ativo.
  - Alinhamento visual do `ChatDrawer` com os tokens `AsterismTokens` (cabeçalho `Agent Console`, sub-rótulo `ACP · JSON-RPC stdio`, indicador `live` e estilização harmônica com a moldura do shell).
- **Fatia 7.3 — Floating Utility Dock, `Time Machine` com FK Guard & Card `PREVIEW` no Grafo (`packages/core_engine/lib/events/` e `apps/desktop_app/lib/ui/` — #22):**
  - Dock flutuante `FloatingUtilityDock` (`floating_utility_dock.dart`) no canto inferior direito do canvas com atalhos para `Time Machine`, `Visual Inspect`, `＋ Nó` e `Views`.
  - Motor de reversão no `EventSourcingManager` (`event_sourcing_manager.dart`) com dois modos de operação atômica e emissão reativa automática (`notifyGraphChanged()`):
    - **Rollback até este ponto (`revertToEvent`):** Desfaz sequencialmente na ordem inversa estrita (`LIFO`, do evento mais recente até o alvo), garantindo que nós e arestas filhos sejam revertidos antes de seus schemas ou nós pais.
    - **Reversão cirúrgica (`cherryPickRevertEvent`) com FK Guard:** Verifica dependências antes de desfazer um único evento isolado (bloqueando a remoção de um `schema` que possua nós dependentes ou de um `node` que possua arestas conectadas) e retorna `TimeMachineRevertResult` com a lista de dependências bloqueadoras.
  - Card flutuante `PREVIEW` no `GraphCanvasPrimitive` (`graph_canvas_primitive.dart`) exibindo metadados, pasta e resumo Markdown do nó selecionado, com ações rápidas **Abrir no Editor** (montando automaticamente uma view dividida `graph_canvas` + `rich_buffer` se necessário) e **＋ Conectar** (criação direta de arestas tipadas).

#### Testes e Qualidade
- Suíte completa de testes expandida para **137 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 67/67 testes (incluindo `time_machine_revert_test.dart` validando o bloqueio por FK Guard no cherry-pick de schema com nós dependentes, rollback sequencial LIFO de 4 eventos encadeados com notificação reativa e cherry-pick de edição isolada).
  - `tools/asterism_cli`: 8/8 testes E2E.
  - `apps/desktop_app`: 46/46 testes (incluindo `workspace_shell_chrome_test.dart` validando a renderização completa do Shell Chrome, fluxo de manipulação direta humana sem agente, filtragem em tempo real na paleta `Ctrl+K` e o popover `Time Machine` com banner de FK Guard e rollback completo).
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

---

## [0.7.0+7] - 2026-10-31 — Milestone 6: Scanner de Runtime Local, Persistência `.asterism.db` em WAL & Welcome Hub (#21)

Sétimo release do Asterism 2.0, introduzindo descoberta automática de runtimes de IA no PC (`AcpRuntimeScanner`), transportes nativos para Ollama local (`OllamaAcpTransport` com JSON Schema estruturado e streaming NDJSON) e provedores BYOK HTTP (`ByokHttpAcpTransport` com armazenamento isolado em `credentials.json`), gerenciador de sessões multi-mundo com persistência real em arquivos `.asterism.db` em modo SQLite WAL (`WorkspaceManager`) e tela inicial de boas-vindas (`WelcomeHubView`) fiel aos tokens visuais OKLCH do molde (`AsterismTokens`).

#### Adicionado
- **Fatia 6.1 — Scanner de Runtimes no PC, Transportes Ollama/BYOK & Resolução Nativa Windows (`packages/core_engine/lib/acp/` — #21):**
  - Utilitário `AsterismPaths` com resolução determinística de diretório de configuração priorizando `%USERPROFILE%`, `%APPDATA%` e `$HOME` sem depender apenas de variáveis POSIX no Windows.
  - Resolução de executáveis no `PATH` via `PATHEXT` (`.exe`, `.cmd`, `.bat`, `.ps1`) em Dart puro (`AcpCliConfigStore.resolveExecutablePath`) e invocação de processos com `runInShell: false` no `CliSubprocessAcpTransport`, eliminando janelas piscando (*CMD flash*) no Windows.
  - Cofre local `AcpCredentialsStore` (`~/.asterism/credentials.json`) isolado de `acp_config.json`, com mascaramento seguro de chaves (`AcpCredentials.maskKey`) e fallback transparente para variáveis de ambiente (`GEMINI_API_KEY`, `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`).
  - Serviço `AcpRuntimeScanner` capaz de inspecionar o PC em busca de modelos ativos no daemon local do Ollama (`GET http://127.0.0.1:11434/api/tags`), binários CLI no `PATH` (`gemini`, `claude`, `codex`, `ollama`) e chaves BYOK, selecionando automaticamente a melhor configuração disponível (`selectBestDefaultConfig`).
  - Transporte `OllamaAcpTransport` com suporte a *Structured Outputs* via JSON Schema no campo `format`, streaming assíncrono em NDJSON (`utf8.decoder.bind(response).transform(const LineSplitter())`) sem bloqueio de UI, telemetria de carregamento de modelo na VRAM e fallback seguro para extração de blocos JSON.
  - Transporte `ByokHttpAcpTransport` comunicando diretamente via HTTPS com as APIs REST do Google Gemini (`generateContent`), OpenAI (`v1/chat/completions`) e Anthropic (`v1/messages`), integrado ao roteamento automático de transportes no `AcpAgentController` e ao botão **"Auto-Detectar no PC"** no `AcpSettingsDialog`.
- **Fatia 6.2 — Persistência `.asterism.db` em Modo SQLite WAL, Hot-Swap Seguro & Starter Presets (`packages/core_engine/lib/workspace/workspace_manager.dart` — #21):**
  - Ativação nativa de `PRAGMA journal_mode = WAL;`, `PRAGMA synchronous = NORMAL;` e `PRAGMA busy_timeout = 5000;` em bancos SQLite baseados em arquivo (`SqliteEngine.fromFile`).
  - Método `compactDatabase()` no `SqliteGraphRepository` executando `PRAGMA wal_checkpoint(TRUNCATE);` seguido de `VACUUM;` fora de blocos transacionais abertos para evitar `SQLITE_BUSY` durante streams `watchNodes` ativas.
  - `WorkspaceManager` gerenciando o ciclo de vida completo de arquivos `.asterism.db`, histórico persistente de mundos recentes (`~/.asterism/recent_workspaces.json` com contagem de nós, tamanho formatado e tempo relativo), exportação/importação integral do grafo em JSON e protocolo estrito de *Hot-Swap* no Windows (`PRAGMA wal_checkpoint(TRUNCATE)` + fechamento de streams + `engine.close()` antes de abrir novo mundo, prevenindo *file locks* do SO).
  - 4 *Starter Presets* pré-populados com os 4 átomos (`schemas`, `nodes` com tags `folder:*`, `edges` e `ViewDefinition` dividida `graph_canvas` + `rich_buffer`): **Escritor de Fantasia** (*Crônicas de Vhal*), **Mestre de RPG** (*Campanha de Valdoria*), **Pesquisador de Lore** (*Arquivo de Kyralin*) e **Sistema de Magia** (*Sistema de Magia Runa*).
- **Fatia 6.3 — Design System `AsterismTokens` & Tela Inicial `WelcomeHubView` (`apps/desktop_app/lib/` — #21):**
  - Tokens de tema `AsterismTokens` (`apps/desktop_app/lib/theme/asterism_tokens.dart`) traduzindo a paleta *Warm Paper / Ink* (Light) e *Deep Warm Charcoal* (Dark) com acento âmbar/ouro (`#D99B26` / `#B87D14`) e cores semânticas de pastas e badges.
  - Tela inicial `WelcomeHubView` (`apps/desktop_app/lib/ui/welcome/welcome_hub_view.dart`) projetada automaticamente no *Zero-State* do `WorkspaceCanvas` quando nenhuma view ativa está montada, apresentando cabeçalho com badge de versão `v0.7 · local-first`, coluna de ações primárias (**Novo mundo em branco**, **Abrir workspace local (.asterism.db)**, **Importar JSON / Markdown**) + grade 2x2 de *Starter Presets*, coluna de mundos **RECENTES** com metadados reais e rodapé de status do runtime ACP detectado.
  - Reconexão reativa em tempo real no `AsterismApp` (`ListenableBuilder` acoplado ao `WorkspaceManager`), permitindo alternar entre mundos `.asterism.db` sem reiniciar o aplicativo.

#### Testes e Qualidade
- Suíte completa de testes expandida para **130 testes automatizados** com 100% de aprovação nos 4 pacotes do monorepo:
  - `packages/cli_protocol`: 16/16 testes unitários.
  - `packages/core_engine`: 64/64 testes (incluindo `acp_runtime_scanner_and_transports_test.dart` e `workspace_manager_test.dart` validando hot-swap sem *file lock* no Windows, `compactDatabase` com `VACUUM`, exportação/importação JSON e os 4 Starter Presets).
  - `tools/asterism_cli`: 8/8 testes E2E.
  - `apps/desktop_app`: 42/42 testes (incluindo `welcome_hub_view_test.dart` cobrindo temas Dark/Light, criação de mundo via Starter Preset e em branco, abertura de recentes e auto-detecção de runtime no `AcpSettingsDialog`).
- Análise estática limpa com 0 avisos e 0 erros no `dart analyze .`.
- Formatação de código 100% aderente às diretrizes oficiais com `dart format`.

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
