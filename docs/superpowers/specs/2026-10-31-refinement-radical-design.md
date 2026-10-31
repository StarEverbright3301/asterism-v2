# Asterism 2.0 — Especificação de Design: Refinamento Radical & Eliminação de Placebos

> **Status:** Proposta de Engenharia (Aguardando Aprovação do Pedro)  
> **Data:** 31 de Outubro de 2026  
> **Autor:** O Maestro & O Reitor  
> **Alvo:** `apps/desktop_app`, `packages/core_engine`, `packages/cli_protocol`  

---

## 1. Intenção e Motivação (*The Why*)

O Asterism 2.0 foi refundado sobre a tese de um **Motor de Software Maleável (Malleable Software Engine)** e um **Canvas Agêntico em Estado Zero (Zero-State Agentic Canvas)**. No entanto, nas Milestones M1 a M8, diversas entregas foram aceleradas visando apenas "adicionar a função", resultando em **placebos arquiteturais**:
- A primitiva `html_sandbox` exibe um `Text()` estático com fonte monoespaçada em vez de executar código Web/JS real.
- A primitiva `rich_buffer` é um `TextField` cru sem suporte a renderização Markdown, tipografia de livro ou preview.
- O loop de visão computacional gera um PNG sintético desenhado em memória por rotinas matemáticas simples, sem capturar o buffer real da GPU do Flutter.
- O agente ACP apoia-se em respostas pré-fabricadas e detecção ingênua de palavras-chave, sem um loop agêntico real com Function Calling / Tool Calling dinâmico.
- As fontes oficiais do molde de design (`Inter` e `JetBrains Mono`) não estão empacotadas nos assets do aplicativo, deixando a interface sujeita aos fallbacks genéricos do Windows.

Esta especificação define a **Abordagem A (Refinamento Vertical Radical)** para substituir cirurgicamente cada um desses componentes rasos por implementações de padrão de produto comercial (nível Obsidian, Cursor, Linear).

---

## 2. Metas, Não-Metas e Anti-Metas

### 2.1. Metas (*Goals*)
1. **WebView2 Real no Windows para `html_sandbox`:** Integrar motor de WebView nativo do Windows (Edge WebView2) capaz de carregar HTML/CSS/JS procedural e injetar a ponte `window.asterism` funcional conectada ao micro-kernel SQLite.
2. **Editor Markdown Híbrido de Elite para `rich_buffer`:** Oferecer editor com renderização Markdown rica (estilo Typora/Obsidian), modo de leitura/livro elegante, formatação tipográfica proporcional e menções `@node` com chips visuais interativos.
3. **Loop Agêntico Multi-Turn com Tool Calling Nativo:** Implementar protocolo de Function Calling real nos provedores BYOK (Gemini, OpenAI, Anthropic) e Ollama local, onde o modelo decide autonomamente chamar ferramentas atômicas do micro-kernel (`node.upsert`, `edge.link`, `schema.upsert`, `view.set-tree`), inspeciona o retorno estruturado e prossegue até a conclusão.
4. **Empacotamento Tipográfico e Fidelidade ao Molde Visual:** Adicionar os arquivos de fonte `Inter` e `JetBrains Mono` aos assets de `apps/desktop_app`, garantindo renderização idêntica ao molde oficial (`asterism-design-template.html` / `.pdf`).
5. **Cofre Seguro de Credenciais:** Proteger chaves de API com criptografia local transparente no Windows (DPAPI).

### 2.2. Não-Metas (*Non-Goals*)
- **Não** criar novos modelos de nuvem, autenticação remota ou banco Supabase neste ciclo (preservar 100% o isolamento local-first).
- **Não** criar novos domínios fixos de negócio no banco (o SQLite permanece estritamente nas 5 tabelas agnósticas).
- **Não** alterar a arquitetura do monorepo nem a API do protocolo IPC já consolidada no `cli_protocol`.

### 2.3. Anti-Metas (*Anti-Goals*)
- **Zero Placebos:** Nenhuma função ou widget de fachada que apenas simule comportamento sem executá-lo de fato.
- **Zero Mocks em Produção:** O app em execução no Windows deve rodar código real de ponta a ponta (com fallbacks limpos isolados estritamente para o ambiente de testes de unidade/widgets `flutter test`).
- **Zero Slop Visual:** Nenhuma sobrecarga de bordas, gradientes cafonas ou ícones genéricos que destoem da estética minimalista e cirúrgica do molde.

---

## 3. Restrições Técnicas (*Constraints*)

1. **Plataforma Principal:** Windows 10/11 Desktop 64-bit nativo (Flutter Desktop Runner C++ / CMake).
2. **Ambiente de Testes:** A suíte de testes automatizados (`flutter test` e `dart test`) deve continuar passando com 100% de sucesso sem depender da presença de GPU nativa ou janelas abertas do sistema operacional.
3. **Compatibilidade de Dados:** Os arquivos `.asterism.db` existentes e os Starters Presets criados nas milestones anteriores devem continuar abrindo normalmente sem quebra de esquema.
4. **Resolução de Path no Windows:** Respeitar caminhos Windows com espaços e barras invertidas via `AsterismPaths`.

---

## 4. Abordagens Consideradas e Decisão Tomada

Durante o alinhamento estratégico, foram avaliadas três abordagens:
- **Abordagem A (Refinamento Vertical Radical):** Pausar a adição de novas telas e substituir cirurgicamente os 4 placebos identificados (`html_sandbox`, `rich_buffer`, cérebro ACP agêntico e tipografia).
- **Abordagem B (Evolução Mista com Tiled Docking):** Tentar reconstruir o sistema de janelas simultaneamente com a correção das primitivas.
- **Abordagem C (Modo Rápido com Expansão de Features):** Seguir para as próximas milestones da nuvem deixando os componentes atuais como estão.

**Decisão do Pedro:** **Abordagem A**. Prioridade absoluta para profundidade, qualidade extrema e fidelidade à ideia original antes de expandir novas áreas de produto.

---

## 5. Desenho Técnico da Solução

```
                          ARQUITETURA DE REFINAMENTO (FASE A)
                          
┌─────────────────────────────────────────────────────────────────────────────────┐
│                           APPS / DESKTOP_APP (UI & SHELL)                       │
│                                                                                 │
│  ┌─────────────────────────┐  ┌───────────────────────────┐  ┌───────────────┐  │
│  │   html_sandbox (NOVA)   │  │    rich_buffer (NOVO)     │  │  ChatDrawer   │  │
│  │   WebView2 Nativo       │  │    Markdown Híbrido       │  │  Agent Console│  │
│  │   + Script Injection    │  │    Tipografia de Livro    │  │  Multi-Turn   │  │
│  │   + postMessage Channel │  │    + Autocomplete @Inline │  │  Tool Calling │  │
│  └────────────┬────────────┘  └─────────────┬─────────────┘  └───────┬───────┘  │
│               │                             │                        │          │
└───────────────┼─────────────────────────────┼────────────────────────┼──────────┘
                │ IPC bridge                  │ Persistência           │ Tool Execution
                ▼                             ▼                        ▼
┌─────────────────────────────────────────────────────────────────────────────────┐
│                           PACKAGES / CORE_ENGINE                                │
│                                                                                 │
│  ┌───────────────────────────┐                  ┌────────────────────────────┐  │
│  │     ToolCallingAgent      │                  │    IpcCommandDispatcher    │  │
│  │ (Gemini/OpenAI/Anthropic) │                  │    (5 Domínios: node,      │  │
│  │ Catalogo JSON Tools       │                  │     edge, schema, view,    │  │
│  │ Loop Raciocínio multi-turn│                  │     state)                 │  │
│  └─────────────┬─────────────┘                  └─────────────┬──────────────┘  │
│                │                                              │                 │
│                └──────────────────────┬───────────────────────┘                 │
│                                       ▼                                         │
│                      ┌─────────────────────────────────┐                        │
│                      │   SqliteGraphRepository & Event │                        │
│                      │   Sourcing (5 Tabelas SQLite)   │                        │
│                      └─────────────────────────────────┘                        │
└─────────────────────────────────────────────────────────────────────────────────┘
```

### 5.1. Pilar 1: `html_sandbox` com Edge WebView2 Real
1. **Dependência:** Adicionar o pacote `webview_windows` (ou `desktop_webview_window`) ao `apps/desktop_app/pubspec.yaml`.
2. **Isolamento de Plataforma & Modo Teste:**
   - Criar uma abstração `AsterismWebviewAdapter` que instancie a janela/controlador nativo no Windows quando não estiver rodando sob `flutter test`.
   - Em testes de widget (onde o WebView2 C++ do Windows não pode subir), o adapter ativa um modo *Headless Mock* que mantém a árvore de widgets estável e permite validar a injeção do HTML e o envio de mensagens.
3. **Ponte JavaScript Nativa (`window.asterism`):**
   - A página HTML renderizada pelo WebView recebe o script de injeção da `AsterismJsBridge`.
   - O objeto `window.chrome.webview.postMessage` encaminha comandos para o host Flutter.
   - O Flutter recebe o evento, despacha para `AsterismJsBridge.handleJsMessageJson()`, executa no `IpcCommandDispatcher` e devolve o resultado assíncrono via `executeScript('window._asterismReceive(...)')`.

### 5.2. Pilar 2: `rich_buffer` — Editor Markdown Híbrido e Tipografia Literária
1. **Arquitetura de Visualização:**
   - Modo Dual com alternância rápida ou visualização híbrida:
     - **Modo Edição:** TextField com realce de sintaxe de títulos, itálicos, tags e menções inline.
     - **Modo Leitura (Livro):** Renderizador Markdown nativo com tipografia confortável (`Inter`, line-height 1.7, tamanhos proporcionais de `H1`, `H2`, `H3`, blocos de citação e tabelas).
2. **Autocomplete Inline de Menções `@`:**
   - Calcular a posição real do cursor para posicionar o popover de sugestões flutuante junto ao texto onde o `@` foi digitado, com busca instantânea em tempo real no `GraphRepository`.
   - Inserir a menção formatada como chip clicável que dispara a seleção do nó no `WorkspaceSelectionScope`.

### 5.3. Pilar 3: Cérebro Agêntico — Loop Multi-Turn com Tool Calling Real
1. **Catálogo Unificado de Tools:**
   - Formalizar o schema de ferramentas nos 5 domínios fundamentais:
     - `schema_upsert`: Criação/atualização de moldes conceituais.
     - `node_upsert`, `node_patch`, `node_delete`, `node_query`: Manipulação do grafo.
     - `edge_link`, `edge_unlink`, `edge_query`: Relações entre nós.
     - `view_set_tree`, `view_mount_html`: Composição e alteração da interface.
     - `state_undo`, `state_snapshot`: Histórico e reversão.
2. **Loop de Raciocínio Multi-Turn:**
   - O `AcpAgentController` passa a operar em loop assíncrono com limite configurável de passos (ex: até 5 voltas):
     ```
     [User Prompt] ➔ [LLM: Tool Call Request] ➔ [Dispatcher Executa] ➔ [LLM: Avalia Resultado] ➔ [Resposta Final]
     ```
   - O Loop Obrigatório de Visão é acionado sempre que houver tool calls com mutação de view (`view_set_tree` ou `view_mount_html`).

### 5.4. Pilar 4: Tipografia Oficial e Estética de Elite
1. **Assets de Fontes:**
   - Incluir as fontes `Inter-Regular.ttf`, `Inter-Medium.ttf`, `Inter-SemiBold.ttf`, `Inter-Bold.ttf` e `JetBrainsMono-Regular.ttf`, `JetBrainsMono-Medium.ttf` na pasta `apps/desktop_app/assets/fonts/`.
   - Declarar as famílias no `apps/desktop_app/pubspec.yaml`.
2. **Tokens Visuais Refinados:**
   - Garantir que o `AsterismTokens` utilize a família carregada nos assets como prioridade máxima, garantindo renderização idêntica em qualquer instalação Windows.

---

## 6. O que Fica a Cargo do Construtor (*What's Left to the Builder*)

O implementador do plano de trabalho terá autonomia para:
1. Escolher a biblioteca de renderização Markdown que melhor se integre com a paleta de temas do Flutter Desktop (ex: `flutter_markdown` com custom stylesheet ou renderizador com syntax highlight).
2. Definir os detalhes de animação e transição de abas na alternância de modos do `rich_buffer`.
3. Ajustar os limites de timeout e retry nas chamadas HTTP dos provedores BYOK durante o loop de tool calling.

---

## 7. Critérios de Aceitação e Definição de Pronto (DoD)

- [ ] `html_sandbox` carrega uma página HTML com JS no Windows e executa uma query ao SQLite via `window.asterism.nodes.query()`, exibindo o resultado em tela.
- [ ] `rich_buffer` renderiza conteúdo Markdown formatado e permite alternância fluida entre escrita e leitura.
- [ ] O `AcpAgentController` com provedor BYOK ou Ollama executa pelo menos 2 ferramentas encadeadas sem depender de strings hardcoded no código Dart.
- [ ] As fontes `Inter` e `JetBrains Mono` são carregadas a partir dos assets locais do app.
- [ ] A suíte de testes de todos os pacotes roda limpa (`flutter test` / `dart test`) com zero falhas.
- [ ] Análise estática limpa (`dart analyze .`) com zero advertências e formatação oficial (`dart format`).
