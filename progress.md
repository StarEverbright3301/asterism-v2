# Diário de Bordo & Progresso (progress.md)

## Sessão: Asterism 2.0 — Milestone 3 (`M3: Motor de Layout & html_sandbox v0.3`)
- **Data/Hora:** 2026-10-18T20:13:00-03:00
- **Branch Ativa:** `feat/milestone-3-layout-engine-and-sandbox`
- **Regente Supremo:** O Maestro (`the-maestro`)
- **Guardião:** O Arquivista (`the-archivist`)

---

## Log de Ações Realizadas
1. **[03:44 - 10:39] Milestone 1 (`v0.1.0+1`) — Concluída:**
   - Monorepo, Shell Zero-State, SQLite com 5 tabelas e Event Sourcing consolidados no PR #13 e mergeados na `main` (`efd5c19`).
2. **[18:10 - 18:55] Milestone 2 (`v0.2.0+2`) — Concluída:**
   - Servidor IPC WebSocket, descoberta via `runtime.json`, despachante central e ferramenta executável `asterism-cli` consolidados no PR #14 e mergeados na `main` (`3e36c75`).
3. **[19:00 - 19:15] Ato I & Gate Humano 1 da Milestone 3:**
   - O Reitor (`the-rector`) elaborou o Parecer Arquitetural e a decomposição em 3 fatias atômicas para as Issues #6, #7 e #8.
   - Pedro concedeu o "OK" explícito no Gate Humano 1.
4. **[19:16 - 19:40] Conclusão da Fatia 3.1 (#6):**
   - Implementado motor JSON-to-Widget recursivo com `LayoutNode` (`cli_protocol`), `LayoutNodeRenderer`, `SplitPrimitive` (com divisor arrastável, persistência de `ratio` no SQLite e conversão responsiva em abas quando `< 768px`) e `TabsPrimitive` (com abas dinâmicas e preservação de foco/estado via `IndexedStack` e `KeyedSubtree`).
   - Auditada e aprovada pel'O Auditor com 69/69 testes verdes e commit `506d1dd`.
5. **[19:41 - 20:00] Conclusão da Fatia 3.2 (#7):**
   - Implementadas primitivas base `RichBufferPrimitive` (editor Markdown com debounce assíncrono, blindagem de cursor de digitação e autocomplete de menções `@`) e `PropertyInspectorPrimitive` (fichas dinâmicas tipadas + parser e renderizador vetorial `SvgPathPreview` via `CustomPainter`).
   - Auditada e aprovada pel'O Auditor com 73/73 testes verdes e commit `4fe2ae5`.
6. **[20:01 - 20:10] Conclusão da Fatia 3.3 (#8):**
   - Implementada primitiva `HtmlSandboxPrimitive` para isolamento de scripts web, ponte bidirecional JS `AsterismJsBridge` (`window.asterism` conectado ao `IpcCommandDispatcher`), banner de diagnóstico contra exceções JS desacoplado da UI e comando CLI `asterism-cli view mount-html` (`--panel`, `--title`, `--html`, `--file`, `--stdin`).
   - Auditada e aprovada pel'O Auditor com 79/79 testes verdes e commit `650db69`.
7. **[20:11 - 20:14] Consolidação da Milestone 3 (O Arquivista):**
   - Bump de versão em todo o monorepo (`apps/desktop_app`, `packages/core_engine`, `packages/cli_protocol`, `tools/asterism_cli`) para `0.3.0+3` com `tester_version: 1`.
   - Atualização completa de `CHANGELOG.md` e `README.md` documentando o motor de layout recursivo, as 3 primitivas, a ponte JS e o comando CLI `view mount-html`.
   - Sincronização e preparação do Pull Request rico da Milestone 3 vinculando as Issues #6, #7 e #8.
