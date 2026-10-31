# Plano de Trabalho — Asterism 2.0 (Milestone 9: Refinamento Radical & Anti-Placebo — Issue #27)

## 🎯 Meta Final (/goal)
Executar o plano mestre de refinamento radical e eliminação de placebos (`docs/superpowers/plans/2026-10-31-refinement-radical-plan.md`), elevando o Asterism ao padrão comercial de excelência:
1. **Task 1:** Empacotar fontes oficiais `Inter` e `JetBrains Mono` nos assets de `apps/desktop_app` e refinar tokens visuais.
2. **Task 2:** Transformar a primitiva `rich_buffer` em um editor Markdown híbrido com tipografia de livro, preview formatado e autocomplete inline de `@node`.
3. **Task 3:** Integrar Edge WebView2 real no Windows para a primitiva `html_sandbox` com ponte `window.asterism` funcional.
4. **Task 4:** Implementar catálogo unificado de tools e loop agêntico multi-turn real com Function Calling para BYOK e Ollama.

---

## 🚦 Fases de Execução (Issue #27)

- [ ] **Task 1 — Empacotamento de Fontes Oficiais & Refinamento Tipográfico do Shell**
  - [ ] Obter/copiar fontes `Inter` e `JetBrains Mono` para `apps/desktop_app/assets/fonts/`.
  - [ ] Declarar fontes no `apps/desktop_app/pubspec.yaml`.
  - [ ] Criar teste de regressão tipográfica e validar `AsterismTokens`.
  - [ ] Commit atômico da Task 1.

- [ ] **Task 2 — Primitiva `rich_buffer`: Editor Markdown Híbrido com Modo Livro**
  - [ ] Adicionar dependência de markdown em `apps/desktop_app/pubspec.yaml`.
  - [ ] Escrever teste falhando em `rich_buffer_hybrid_test.dart`.
  - [ ] Implementar alternância Edição / Leitura (*Book View*) com stylesheet de alta legibilidade e chips de menções.
  - [ ] Validar testes e executar commit atômico da Task 2.

- [ ] **Task 3 — Primitiva `html_sandbox`: Edge WebView2 Nativo Real no Windows**
  - [ ] Adicionar dependência nativa do Windows no `pubspec.yaml`.
  - [ ] Escrever teste de adaptador e bridge em `html_sandbox_webview_test.dart`.
  - [ ] Implementar `WebviewAdapter` com execução Windows real e fallback headless gracioso para testes.
  - [ ] Validar testes e executar commit atômico da Task 3.

- [ ] **Task 4 — Cérebro Agêntico: Catálogo de Tools & Loop Multi-Turn Real**
  - [ ] Criar `packages/core_engine/lib/acp/acp_tools_catalog.dart` com schemas formais nos 5 domínios.
  - [ ] Escrever teste falhando em `acp_multi_turn_tool_calling_test.dart`.
  - [ ] Implementar loop multi-turn no `AcpAgentController` e nos transportes BYOK HTTP e Ollama.
  - [ ] Validar testes e executar commit atômico da Task 4.

- [ ] **Revisão Final, Análise Estática & Fechamento**
  - [ ] Executar suíte completa de testes de todos os pacotes.
  - [ ] Executar `dart analyze .` (zero issues) e `dart format .`.
  - [ ] Atualizar documentação e changelog.
  - [ ] Submeter Pull Request e finalizar `/goal`.
