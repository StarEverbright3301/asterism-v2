# Task Plan — Asterism 2.0: Milestone 9 — Refinamento Radical & Eliminação de Placebos

## Objetivo
Erradicar integralmente os 4 stubs/placebos arquiteturais detectados na revisão adversarial d'O Maestro, elevando o Asterism ao padrão comercial Obsidian/Cursor.

## Status das Fatias Verticais (TDD Estrito)
- [x] **Task 1: Tipografia Oficial Nativa (`Inter` + `JetBrains Mono`)**
  - Implementado em `apps/desktop_app/lib/theme/asterism_tokens.dart`
  - Validado com `apps/desktop_app/test/ui/theme/asterism_typography_test.dart`
  - Commit: `936144d`
- [x] **Task 2: Primitiva `rich_buffer` — Editor Markdown Híbrido com Modo Livro (Book View)**
  - Implementado em `apps/desktop_app/lib/ui/primitives/rich_buffer_primitive.dart`
  - Validado com `apps/desktop_app/test/ui/primitives/rich_buffer_hybrid_test.dart`
  - Commit: `314fa6d`
- [x] **Task 3: Primitiva `html_sandbox` com Edge WebView2 Nativo Real & Ponte JS no Windows**
  - Implementado em `apps/desktop_app/lib/ui/primitives/webview_adapter.dart` e `html_sandbox_primitive.dart`
  - Validado com `apps/desktop_app/test/ui/primitives/html_sandbox_webview_test.dart`
  - Commit: `7b656b3`
- [x] **Task 4: Cérebro Agêntico — Catálogo Unificado de Tools & Loop Multi-Turn com Tool Calling Real**
  - Implementado em `packages/core_engine/lib/acp/acp_tools_catalog.dart`, `acp_agent_controller.dart` e `byok_http_acp_transport.dart`
  - Validado com `packages/core_engine/test/acp/acp_multi_turn_tool_calling_test.dart`
  - Commit: `588d090`
- [x] **Task 5: Auditoria Factual, Formatação e Zero Warnings**
  - `dart format .` aplicado em todo o monorepo
  - `dart analyze .` com 0 issues
  - 147/147 testes automatizados passando (16 cli_protocol, 69 core_engine, 8 asterism_cli, 54 desktop_app)
  - Commit: `3856140`

## Conclusão
Milestone 9 concluída com 100% de sucesso factual e aderência rigorosa às diretrizes de qualidade do Pedro.
