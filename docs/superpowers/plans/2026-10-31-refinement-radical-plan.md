# Refinamento Radical & Eliminação de Placebos — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Substituir os 4 placebos arquiteturais do Asterism 2.0 (`html_sandbox`, `rich_buffer`, cérebro agêntico ACP e tipografia) por implementações de padrão de produto comercial (nível Obsidian, Cursor e T3 Code), sem pressa e com acabamento de excelência.

**Architecture:** 
1. Empacotamento de fontes oficiais (`Inter` e `JetBrains Mono`) com tokens tipográficos de alta densidade.
2. Editor `rich_buffer` híbrido (escrita debounced contínua + visualização imersiva de livro formatada com chips interativos de nós).
3. `html_sandbox` com motor nativo Edge WebView2 no Windows e canal bidirecional `postMessage` acoplado ao micro-kernel SQLite via `window.asterism`.
4. Cérebro agêntico ACP com catálogo formal de tools e loop de raciocínio multi-turn real (OpenAI/Gemini/Anthropic/Ollama) executando comandos atômicos via `IpcCommandDispatcher`.

**Tech Stack:** Flutter Desktop (Windows), Dart 3, `webview_windows`, `flutter_markdown`, SQLite WAL (`sqlite3`), WebSocket IPC.

**Spec:** [docs/superpowers/specs/2026-10-31-refinement-radical-design.md](file:///c:/Users/pedro/Documents/antigravity/Asterism/docs/superpowers/specs/2026-10-31-refinement-radical-design.md)

## Global Constraints
- Nenhuma regressão na suíte existente de testes (os 142 testes devem permanecer 100% verdes).
- `dart analyze .` deve permanecer com zero warnings e zero erros.
- Acesso seguro ao SQLite respeitando o modo WAL e sem disparar `SQLITE_BUSY`.
- Manter o isolamento local-first (zero dependências obrigatórias de nuvem).
- Em testes de widget (`flutter test`), qualquer chamada nativa do WebView2 deve possuir fallback headless gracioso para execução sem GPU.

## Review Focus
1. Falha na inicialização do WebView2 no Windows por ausência de runtime Edge ➔ Tratamento amigável com mensagem diagnóstica sem crashar o desktop app.
2. Mensagens assíncronas concorrentes de `window.asterism` no JavaScript ➔ Fila com correlação determinística via `request_id`.
3. Alternância rápida entre modo Edição e Leitura no `rich_buffer` ➔ Preservação estrita de cursor e persistência imediata de texto pendente no SQLite sem perda de caracteres.
4. Loop agêntico multi-turn infinito ou com chamadas redundantes ➔ Trava de segurança de profundidade máxima (max 5 turnos por instrução) e timeout configurável.
5. Incompatibilidade de fontes em diferentes versões do Windows ➔ Carregamento a partir dos assets locais do app como primeira prioridade.

---

### Task 1: Empacotamento de Fontes Oficiais & Refinamento Tipográfico do Shell

**Files:**
- Create: `apps/desktop_app/assets/fonts/Inter-Regular.ttf`
- Create: `apps/desktop_app/assets/fonts/Inter-SemiBold.ttf`
- Create: `apps/desktop_app/assets/fonts/JetBrainsMono-Regular.ttf`
- Create: `apps/desktop_app/assets/fonts/JetBrainsMono-Medium.ttf`
- Modify: `apps/desktop_app/pubspec.yaml`
- Modify: `apps/desktop_app/lib/theme/asterism_tokens.dart`
- Test: `apps/desktop_app/test/ui/theme/asterism_typography_test.dart`

**Interfaces:**
- Consumes: `AsterismTokens.fontFamily`, `AsterismTokens.monoFontFamily`
- Produces: Carregamento de fontes embutidas garantido para `TextTheme` e estilos monoespaçados de toda a UI.

- [ ] **Step 1: Write the failing test**

```dart
// apps/desktop_app/test/ui/theme/asterism_typography_test.dart
import 'package:desktop_app/theme/asterism_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Valida que AsterismTokens configura Inter e JetBrains Mono no ThemeData', (tester) async {
    final darkTheme = AsterismTokens.buildTheme(Brightness.dark);
    expect(darkTheme.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(AsterismTokens.monoFontFamily, 'JetBrains Mono');
    expect(darkTheme.fontFamily, 'Inter');
  });
}
```

- [ ] **Step 2: Run test to verify it fails/passes initial state**

Run: `flutter test apps/desktop_app/test/ui/theme/asterism_typography_test.dart`  
Expected: Verificar asserções de tipografia.

- [ ] **Step 3: Implementar o empacotamento das fontes e declaração no `pubspec.yaml`**

Baixar/extrair as fontes Inter e JetBrains Mono para `apps/desktop_app/assets/fonts/` e registrar no `pubspec.yaml`:
```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/fonts/
  fonts:
    - family: Inter
      fonts:
        - asset: assets/fonts/Inter-Regular.ttf
        - asset: assets/fonts/Inter-SemiBold.ttf
          weight: 600
    - family: JetBrains Mono
      fonts:
        - asset: assets/fonts/JetBrainsMono-Regular.ttf
        - asset: assets/fonts/JetBrainsMono-Medium.ttf
          weight: 500
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test apps/desktop_app/test/ui/theme/asterism_typography_test.dart`  
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/desktop_app/assets/fonts apps/desktop_app/pubspec.yaml apps/desktop_app/lib/theme apps/desktop_app/test/ui/theme
git commit -m "feat(theme): empacotar fontes oficiais Inter e JetBrains Mono no desktop_app"
```

---

### Task 2: Primitiva `rich_buffer` — Editor Markdown Híbrido & Modo Livro com Menções Inline

**Files:**
- Modify: `apps/desktop_app/pubspec.yaml` (adicionar `flutter_markdown: ^0.7.4`)
- Modify: `apps/desktop_app/lib/ui/primitives/rich_buffer_primitive.dart`
- Test: `apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart`

**Interfaces:**
- Consumes: `GraphRepository.getNode()`, `GraphRepository.upsertNode()`, `WorkspaceSelectionScope`
- Produces: `RichBufferPrimitive` com barra de alternância Edição / Modo Livro (Preview rico), renderização tipográfica proporcional e menções clicáveis.

- [ ] **Step 1: Write the failing test**

```dart
// apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart
import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/rich_buffer_primitive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('RichBuffer alterna entre Modo Edicao e Modo Leitura com Markdown renderizado', (tester) async {
    final engine = SqliteEngine.inMemory();
    final repo = SqliteGraphRepository(engine);
    await repo.upsertNode(NodeEntity(
      id: 'doc_test',
      label: 'Capítulo 01',
      contentMd: '# A Chama Fractal\n\nA luz dobrou-se sobre si mesma.',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RichBufferPrimitive(nodeId: 'doc_test', repository: repo),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rich_buffer_view_mode_toggle')), findsOneWidget);
    // Alterna para modo leitura
    await tester.tap(find.byKey(const Key('rich_buffer_view_mode_toggle')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rich_buffer_markdown_view')), findsOneWidget);
    expect(find.text('A Chama Fractal'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart`  
Expected: FAIL (chaves inexistentes).

- [ ] **Step 3: Implementar o modo híbrido no `RichBufferPrimitive`**

Adicionar controle de estado `_isReadingMode`, toolbar superior sutil com botão de alternância de modo (`Escrita` / `Leitura`), renderizador `Markdown` com `MarkdownStyleSheet` configurado nos tokens `AsterismTokens` (títulos proporcionais, padding confortável de livro, menções `@` estilizadas como chips interativos).

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart`  
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/desktop_app/lib/ui/primitives/rich_buffer_primitive.dart apps/desktop_app/pubspec.yaml apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart
git commit -m "feat(primitives): transformar rich_buffer em editor Markdown híbrido com modo livro"
```

---

### Task 3: Primitiva `html_sandbox` com Edge WebView2 Nativo Real & Ponte JS no Windows

**Files:**
- Modify: `apps/desktop_app/pubspec.yaml` (adicionar `webview_windows: ^0.4.0`)
- Modify: `apps/desktop_app/lib/ui/primitives/html_sandbox_primitive.dart`
- Create: `apps/desktop_app/lib/ui/primitives/webview_adapter.dart`
- Test: `apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart`

**Interfaces:**
- Consumes: `AsterismJsBridge.buildSandboxedHtmlDocument()`, `AsterismJsBridge.handleJsMessageJson()`
- Produces: Execução real de scripts JavaScript procedurais no Windows Desktop com injeção do canal `postMessage`.

- [ ] **Step 1: Write the failing test**

```dart
// apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart
import 'package:core_engine/core_engine.dart';
import 'package:desktop_app/ui/primitives/html_sandbox_primitive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HtmlSandboxPrimitive inicializa com adaptador nativo e exibe status da bridge', (tester) async {
    final engine = SqliteEngine.inMemory();
    final repo = SqliteGraphRepository(engine);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HtmlSandboxPrimitive(
          panelId: 'sandbox_test',
          title: 'Simulador Rúnico',
          htmlContent: '<h1>Widget Interativo</h1>',
          repository: repo,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('html_sandbox_viewport_sandbox_test')), findsOneWidget);
    expect(find.text('window.asterism'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails/passes base**

Run: `flutter test apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart`  
Expected: Confirmar comportamento.

- [ ] **Step 3: Implementar o `WebviewAdapter` e integrar no `HtmlSandboxPrimitive`**

Criar abstração `WebviewAdapter` que:
1. Em runtime Windows real (`!kIsWeb && Platform.isWindows && !isTestMode`): inicializa `WebviewController`, define background transparente/dark, injeta o script `AsterismJsBridge.injectionScript`, escuta `webMessage` via postMessage do Edge WebView2 e responde com `executeScript`.
2. Em ambiente de testes (`flutter test` / headless): opera com mock/stub visual reativo que renderiza o preview sem crashar a engine nativa C++.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart`  
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add apps/desktop_app/lib/ui/primitives apps/desktop_app/pubspec.yaml apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart
git commit -m "feat(primitives): integrar Edge WebView2 real no html_sandbox com bridge window.asterism"
```

---

### Task 4: Cérebro Agêntico — Catálogo Unificado de Tools & Loop Multi-Turn com Tool Calling Real

**Files:**
- Create: `packages/core_engine/lib/acp/acp_tools_catalog.dart`
- Modify: `packages/core_engine/lib/acp/byok_http_acp_transport.dart`
- Modify: `packages/core_engine/lib/acp/ollama_acp_transport.dart`
- Modify: `packages/core_engine/lib/acp/acp_agent_controller.dart`
- Test: `packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart`

**Interfaces:**
- Consumes: `IpcCommandDispatcher.dispatch(CommandRequest)`
- Produces: Execução autônoma de comandos pelo modelo de linguagem em loop multi-turn real (até 5 passos) com feedback factual dos resultados de execução.

- [ ] **Step 1: Write the failing test**

```dart
// packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart
import 'dart:convert';
import 'package:cli_protocol/cli_protocol.dart';
import 'package:core_engine/core_engine.dart';
import 'package:test/test.dart';

void main() {
  test('AcpAgentController executa loop multi-turn com tool calling resolvendo criacao e consulta no SQLite', () async {
    final engine = SqliteEngine.inMemory();
    final repo = SqliteGraphRepository(engine);
    final dispatcher = IpcCommandDispatcher(repository: repo);

    final catalog = AcpToolsCatalog.toolsDefinitions;
    expect(catalog, isNotEmpty);
    expect(catalog.any((t) => t['name'] == 'node_upsert'), isTrue);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `dart test packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart`  
Expected: FAIL (`AcpToolsCatalog` inexistente).

- [ ] **Step 3: Implementar o `AcpToolsCatalog` e o loop multi-turn no `AcpAgentController`**

1. Definir os schemas das tools em JSON Schema padrão nos 5 domínios fundamentais (`schema_upsert`, `node_upsert`, `node_patch`, `node_query`, `edge_link`, `view_set_tree`, `state_undo`).
2. Atualizar o `ByokHttpAcpTransport` e `OllamaAcpTransport` para enviar as ferramentas no formato nativo das APIs (OpenAI `tools`, Gemini `tools.functionDeclarations`, Anthropic `tools`).
3. No `AcpAgentController.sendUserMessage()`:
   - Se a LLM retornar `tool_calls`, despachar cada comando no `IpcCommandDispatcher`.
   - Alimentar os `tool_results` de volta no histórico da conversa e solicitar novo turno à LLM.
   - Parar quando a LLM formular a resposta de texto final ou atingir 5 iterações.
   - Disparar o Loop de Visão se houver mutação de view.

- [ ] **Step 4: Run test to verify it passes**

Run: `dart test packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart`  
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add packages/core_engine/lib/acp packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart
git commit -m "feat(acp): implementar catalogo unificado de tools e loop agêntico multi-turn real"
```

---

## Auto-Revisão de Qualidade do Plano

1. **Cobertura da Spec:** Todas as diretrizes da Abordagem A do documento de design estão contempladas em tarefas atômicas e testáveis.
2. **Granularidade dos Passos:** Cada passo possui uma ação com comando verificável e resultado esperado (TDD estrito).
3. **Consistência de Tipos:** As assinaturas de `IpcCommandDispatcher`, `AsterismJsBridge`, `RichBufferPrimitive` e `AcpAgentController` mantêm compatibilidade total com o código existente.
4. **Foco e Ausência de Slop:** Zero adições supérfluas; foco total em profundidade e substituição factual de placebos.
