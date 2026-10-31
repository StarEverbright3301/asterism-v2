---
name: asterism-design-template
description: Usa o molde de design do Asterism ("Asterism Core — Workspace Shell") como referência visual ao criar ou refatorar UI do desktop_app (shell, Agent Console/ChatDrawer, painéis, diálogos). Use sempre que mexer em layout, cores, tipografia ou espaçamento do app.
---

# Molde de Design — Asterism Core / Workspace Shell

## Arquivos do molde
- [`docs/design/asterism-design-template.html`](../../../docs/design/asterism-design-template.html) — protótipo interativo (título: *Asterism Core — Workspace Shell*). Arquivo único "bundled": CSS, JS e fontes (Inter) estão embutidos. **Abra no navegador** para ver; não tente ler como texto.
- [`docs/design/asterism-design-template.pdf`](../../../docs/design/asterism-design-template.pdf) — versão estática para consulta rápida.

## Como usar
1. **Abra o HTML no navegador** (ou o PDF) antes de qualquer mudança de UI. Use o DevTools (Inspect) para extrair valores reais: cores, tamanhos de fonte, espaçamentos, raios e sombras. Não invente valores de memória.
2. **Siga majoritariamente, não à risca**: o molde define estrutura, hierarquia visual, densidade e estilo. Desvios são aceitáveis quando a limitação do Flutter ou a usabilidade exigir — registre o desvio no PR.
3. **Traduza para tokens Flutter**: centralize cores, espaçamentos, raios e tipografia extraídos do molde em um único tema/arquivo de tokens (ex.: `apps/desktop_app/lib/theme/`), em vez de valores soltos nos widgets. Respeite a grade de 8pt (skill `ui-ux-design`).
4. **Tipografia**: o molde usa a fonte **Inter**. Adicione-a como asset do app ao implementar o tema.
5. **Mapeie regiões do molde para widgets existentes**: shell/layout → `ShellScaffold`; painel lateral do agente → `ChatDrawer`; configurações → `AcpSettingsDialog`; canvas/painéis → primitivas em `core_engine`/`desktop_app`.
6. **Estados obrigatórios** (skill `frontend-ui-engineering`): loading, vazio, erro e conteúdo; mais acessibilidade (foco, contraste, alvos de toque).

## Regras
- Alterar UI já implementada exige **confirmação do usuário** antes (regra `confirm-modifications`). Apresente o que mudará, comparando com o molde.
- Preserve as `Key(...)` existentes dos widgets (os testes dependem delas).
- Se o molde e a spec ([`docs/specs/asterism_2_architecture_spec.md`](../../../docs/specs/asterism_2_architecture_spec.md)) divergirem em comportamento, a spec vence; o molde vence em aparência.
- Rode `dart format`, `dart analyze` e `flutter test` após mudanças de UI.
