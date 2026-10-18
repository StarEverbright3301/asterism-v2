# ADR-001: Adoção da Arquitetura de Software Maleável (Malleable Software Engine) e Estado Zero

## Status
Aceito (2026-10-18)

## Contexto
O Asterism 1.0 foi concebido como um aplicativo de escrita e organização tradicional, com telas rígidas especializadas ("Personagens", "Linha do Tempo", "Grids"). Essa abordagem gerou alto acoplamento, síndrome da configuração infinita e incapacidade de atender elementos originais de worldbuilding (como linguagens mágicas, mapas fractais interativos e regras dinâmicas de RPG).

## Decisão
1. **Descontinuação da Versão Legada:** Arquivar o repositório legado como `StarEverbright3301/asterism-legacy` e refundar o projeto a partir do zero no repositório `StarEverbright3301/asterism`.
2. **Estado Zero (*Zero-State Canvas*):** O app inicia sem módulos pré-fabricados. A montagem da tela e a modelagem dos dados são feitas em tempo real por um agente de IA operando via ACP e comandos atômicos da `asterism-cli`.
3. **Persistência Agnóstica (5 Tabelas no SQLite):**
   - `schemas`: Formatos sob demanda criados pelo agente.
   - `nodes`: Entidades cruas com metadados livres (`data_json`) e corpo de escrita (`content_md`).
   - `edges`: Relações, sequências e pinos de mapas espaciais (`x, y, drill_down_node`).
   - `views`: Árvore JSON reativa de layout convertida recursivamente em widgets.
   - `events_log`: Histórico transacional para Undo/Redo atômico e sincronização delta.
4. **As 8 Primitivas Visuais:** `split`, `tabs`, `rich_buffer`, `property_inspector`, `html_sandbox`, `spatial_canvas`, `graph_canvas`, `axis_track`.
5. **Loop de Visão Computacional:** O agente é obrigado a capturar screenshots anotados da tela (`inspect screenshot --annotate`) antes de responder ao usuário, verificando se há quebras ou overflows no layout.
6. **Estratégia Open-Core:** Core aberto (Desktop Windows + CLI + SQLite) e futura versão comercial fechada (Web/Mobile/Sync com Supabase e Gemini na nuvem).

## Consequências
- **Positivas:**
  - Zero código de regras de negócio acoplado ao Flutter.
  - Flexibilidade ilimitada para o usuário sem necessidade de programar novas telas.
  - Testabilidade cirúrgica com cobertura total em banco in-memory.
  - Auto-recuperação de erros estéticos através de visão computacional.
- **Atenção:**
  - Exige IPC local robusto e tolerante a falhas (WebSocket na porta 49152).
  - Exige padronização de `--stdin` na CLI para evitar problemas de escape de caracteres no Windows.
