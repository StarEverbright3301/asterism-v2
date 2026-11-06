import 'package:cli_protocol/cli_protocol.dart';

/// Catálogo formal de ferramentas ontológicas do Asterism 2.0 nos 5 domínios fundamentais:
/// `schema`, `node`, `edge`, `view` e `state` + `inspect`.
///
/// Fornece schemas JSON Schema padronizados, conversão para os formatos nativos
/// de provedores (OpenAI, Google Gemini, Anthropic) e mapeamento direto para [CommandRequest].
class AcpToolsCatalog {
  const AcpToolsCatalog._();

  /// Definições canônicas de ferramentas do Asterism Core Engine.
  static const List<Map<String, dynamic>> toolsDefinitions = [
    {
      'name': 'schema_upsert',
      'description':
          'Cria ou atualiza uma definição de Schema ontológico no grafo.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description':
                'Identificador único do Schema (ex.: character_schema, place_schema).',
          },
          'label': {
            'type': 'string',
            'description': 'Nome legível do Schema.',
          },
          'fields': {
            'type': 'object',
            'description': 'Mapeamento de campos tipados do Schema.',
          },
        },
        'required': ['id', 'label'],
      },
    },
    {
      'name': 'node_upsert',
      'description':
          'Cria ou substitui uma entidade/nó no banco de dados SQLite.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': 'ID único do nó (ex.: doc_01, char_arthur).',
          },
          'schema_id': {
            'type': 'string',
            'description': 'ID do Schema associado.',
          },
          'label': {
            'type': 'string',
            'description': 'Título ou rótulo principal do nó.',
          },
          'content_md': {
            'type': 'string',
            'description': 'Conteúdo textual em Markdown.',
          },
          'data': {
            'type': 'object',
            'description': 'Campos estruturados de dados do nó.',
          },
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
            'description': 'Lista de tags ontológicas.',
          },
        },
        'required': ['id'],
      },
    },
    {
      'name': 'node_patch',
      'description':
          'Atualiza parcialmente campos de dados de um nó existente.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': 'ID do nó a ser modificado.',
          },
          'data': {
            'type': 'object',
            'description': 'Campos a serem mesclados no nó.',
          },
        },
        'required': ['id', 'data'],
      },
    },
    {
      'name': 'node_query',
      'description':
          'Consulta nós cadastrados por schema, tag ou termo textual.',
      'parameters': {
        'type': 'object',
        'properties': {
          'schema_id': {
            'type': 'string',
            'description': 'Filtrar por ID do Schema.',
          },
          'tag': {
            'type': 'string',
            'description': 'Filtrar por tag específica.',
          },
          'search': {
            'type': 'string',
            'description': 'Termo de busca textual em label ou Markdown.',
          },
        },
      },
    },
    {
      'name': 'node_get',
      'description': 'Recupera os detalhes completos de um nó pelo seu ID.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': 'ID único do nó desejado.',
          },
        },
        'required': ['id'],
      },
    },
    {
      'name': 'edge_link',
      'description':
          'Cria uma aresta direcionada conectando dois nós (relacionamento semântico).',
      'parameters': {
        'type': 'object',
        'properties': {
          'from': {
            'type': 'string',
            'description': 'ID do nó de origem.',
          },
          'to': {
            'type': 'string',
            'description': 'ID do nó de destino.',
          },
          'rel': {
            'type': 'string',
            'description':
                'Tipo da relação (ex.: references, contains, map_pin).',
          },
          'meta': {
            'type': 'object',
            'description':
                'Metadados adicionais da aresta (ex.: coordenadas x, y).',
          },
        },
        'required': ['from', 'to', 'rel'],
      },
    },
    {
      'name': 'edge_unlink',
      'description': 'Remove uma aresta direcionada entre dois nós.',
      'parameters': {
        'type': 'object',
        'properties': {
          'from': {
            'type': 'string',
            'description': 'ID do nó de origem.',
          },
          'to': {
            'type': 'string',
            'description': 'ID do nó de destino.',
          },
          'rel': {
            'type': 'string',
            'description': 'Tipo da relação.',
          },
        },
        'required': ['from', 'to', 'rel'],
      },
    },
    {
      'name': 'view_set_tree',
      'description':
          'Configura a árvore de layout visual e projeta os painéis na tela.',
      'parameters': {
        'type': 'object',
        'properties': {
          'id': {
            'type': 'string',
            'description': 'ID da View (ex.: root, view_writing).',
          },
          'name': {
            'type': 'string',
            'description': 'Nome descritivo da View.',
          },
          'layout_tree': {
            'description': 'Árvore de layout em árvore JSON estruturada.',
          },
          'activate': {
            'type': 'boolean',
            'description':
                'Se verdadeiro, torna esta vista imediatamente ativa.',
          },
        },
        'required': ['layout_tree'],
      },
    },
    {
      'name': 'view_mount_html',
      'description':
          'Monta um painel HTML interativo sandboxed com Edge WebView2.',
      'parameters': {
        'type': 'object',
        'properties': {
          'panel': {
            'type': 'string',
            'description': 'ID do painel na árvore de layout.',
          },
          'title': {
            'type': 'string',
            'description': 'Título da janela do widget.',
          },
          'html': {
            'type': 'string',
            'description': 'Código HTML/JS procedural do widget.',
          },
          'file': {
            'type': 'string',
            'description': 'Caminho de arquivo HTML local alternativo.',
          },
        },
        'required': ['panel'],
      },
    },
    {
      'name': 'state_undo',
      'description':
          'Reverte uma ou mais mutações ontológicas via Time Machine.',
      'parameters': {
        'type': 'object',
        'properties': {
          'steps': {
            'type': 'integer',
            'description': 'Quantidade de mutações a reverter.',
          },
        },
      },
    },
    {
      'name': 'inspect_screenshot',
      'description':
          'Captura a tela atual com marcações semânticas para o Loop de Visão.',
      'parameters': {
        'type': 'object',
        'properties': {
          'annotate': {
            'type': 'boolean',
            'description': 'Incluir anotações visuais de bounding boxes.',
          },
        },
      },
    },
  ];

  /// Converte o catálogo para o formato padrão de Tools da OpenAI API.
  static List<Map<String, dynamic>> toOpenAiTools() {
    return toolsDefinitions.map((tool) {
      return {
        'type': 'function',
        'function': {
          'name': tool['name'],
          'description': tool['description'],
          'parameters': tool['parameters'],
        },
      };
    }).toList();
  }

  /// Converte o catálogo para o formato Gemini Tool Function Declarations.
  static Map<String, dynamic> toGeminiTools() {
    return {
      'functionDeclarations': toolsDefinitions.map((tool) {
        return {
          'name': tool['name'],
          'description': tool['description'],
          'parameters': tool['parameters'],
        };
      }).toList(),
    };
  }

  /// Converte o catálogo para o formato de Tools da Anthropic API.
  static List<Map<String, dynamic>> toAnthropicTools() {
    return toolsDefinitions.map((tool) {
      return {
        'name': tool['name'],
        'description': tool['description'],
        'input_schema': tool['parameters'],
      };
    }).toList();
  }

  /// Mapeia o nome da ferramenta e seus argumentos diretamente para um [CommandRequest] canônico.
  static CommandRequest mapToolCallToCommand(
    String toolName,
    Map<String, dynamic> arguments, {
    String? requestId,
  }) {
    final effectiveId =
        requestId ?? 'cmd_tool_${DateTime.now().microsecondsSinceEpoch}';

    switch (toolName) {
      case 'schema_upsert':
        return CommandRequest(
          id: effectiveId,
          domain: 'schema',
          action: 'upsert',
          payload: arguments,
        );
      case 'node_upsert':
        return CommandRequest(
          id: effectiveId,
          domain: 'node',
          action: 'upsert',
          payload: arguments,
        );
      case 'node_patch':
        return CommandRequest(
          id: effectiveId,
          domain: 'node',
          action: 'patch',
          payload: arguments,
        );
      case 'node_query':
        return CommandRequest(
          id: effectiveId,
          domain: 'node',
          action: 'query',
          payload: arguments,
        );
      case 'node_get':
        return CommandRequest(
          id: effectiveId,
          domain: 'node',
          action: 'get',
          payload: arguments,
        );
      case 'edge_link':
        return CommandRequest(
          id: effectiveId,
          domain: 'edge',
          action: 'link',
          payload: arguments,
        );
      case 'edge_unlink':
        return CommandRequest(
          id: effectiveId,
          domain: 'edge',
          action: 'unlink',
          payload: arguments,
        );
      case 'view_set_tree':
        return CommandRequest(
          id: effectiveId,
          domain: 'view',
          action: 'set-tree',
          payload: arguments,
        );
      case 'view_mount_html':
        return CommandRequest(
          id: effectiveId,
          domain: 'view',
          action: 'mount-html',
          payload: arguments,
        );
      case 'state_undo':
        return CommandRequest(
          id: effectiveId,
          domain: 'state',
          action: 'undo',
          payload: arguments,
        );
      case 'inspect_screenshot':
        return CommandRequest(
          id: effectiveId,
          domain: 'inspect',
          action: 'screenshot',
          payload: arguments,
        );
      default:
        // Divisão automática tipo 'domain_action'
        final parts = toolName.split('_');
        if (parts.length >= 2) {
          final domain = parts.first;
          final action = parts.sublist(1).join('-');
          return CommandRequest(
            id: effectiveId,
            domain: domain,
            action: action,
            payload: arguments,
          );
        }
        return CommandRequest(
          id: effectiveId,
          domain: 'node',
          action: 'unknown',
          payload: arguments,
        );
    }
  }
}
