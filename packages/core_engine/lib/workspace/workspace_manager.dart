import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:meta/meta.dart';

import '../acp/acp_cli_config.dart';
import '../database/schema_definition.dart';
import '../database/sqlite_engine.dart';
import '../events/event_sourcing_manager.dart';
import '../ipc/ipc_command_dispatcher.dart';
import '../models/edge_entity.dart';
import '../models/node_entity.dart';
import '../models/view_definition.dart';
import '../repositories/graph_repository.dart';

/// Presets de criação rápida de mundos exibidos no Welcome Hub do Asterism.
enum StarterPresetType {
  fantasyWriter(
    id: 'fantasy_writer',
    title: 'Escritor de Fantasia',
    subtitle: 'Capítulos, personagens e locais com editor imersivo.',
    iconGlyph: '✎',
    defaultWorldName: 'Crônicas de Vhal',
  ),
  rpgMaster(
    id: 'rpg_master',
    title: 'Mestre de RPG',
    subtitle: 'Fichas, facções e linha do tempo de sessões.',
    iconGlyph: '♜',
    defaultWorldName: 'Campanha de Valdoria',
  ),
  loreResearcher(
    id: 'lore_researcher',
    title: 'Pesquisador de Lore',
    subtitle: 'Grafo de referências e fontes cruzadas.',
    iconGlyph: '◎',
    defaultWorldName: 'Arquivo de Kyralin',
  ),
  magicSystem(
    id: 'magic_system',
    title: 'Sistema de Magia',
    subtitle: 'Runas, custos e fórmulas com cálculo automático.',
    iconGlyph: '✶',
    defaultWorldName: 'Sistema de Magia Runa',
  );

  final String id;
  final String title;
  final String subtitle;
  final String iconGlyph;
  final String defaultWorldName;

  const StarterPresetType({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.iconGlyph,
    required this.defaultWorldName,
  });
}

/// Entrada imutável de um mundo recente persistido em `recent_workspaces.json`.
@immutable
class RecentWorkspaceEntry {
  final String name;
  final String dbPath;
  final int nodeCount;
  final int fileSizeBytes;
  final DateTime lastOpenedAt;

  const RecentWorkspaceEntry({
    required this.name,
    required this.dbPath,
    required this.nodeCount,
    required this.fileSizeBytes,
    required this.lastOpenedAt,
  });

  /// Formata o tamanho em bytes para exibição humana (`B`, `KB`, `MB`).
  String get formattedSize {
    if (fileSizeBytes < 1024) {
      return '$fileSizeBytes B';
    }
    final kb = fileSizeBytes / 1024.0;
    if (kb < 1024.0) {
      return '${kb.toStringAsFixed(1)} KB';
    }
    final mb = kb / 1024.0;
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Formata o tempo decorrido desde [lastOpenedAt] em português compacto.
  String get relativeTimeLabel {
    final diff = DateTime.now().difference(lastOpenedAt);
    if (diff.inSeconds < 60) {
      return 'agora';
    }
    if (diff.inMinutes < 60) {
      return 'há ${diff.inMinutes} min';
    }
    if (diff.inHours < 24) {
      return 'há ${diff.inHours} h';
    }
    if (diff.inDays == 1) {
      return 'ontem';
    }
    return '${diff.inDays} dias';
  }

  RecentWorkspaceEntry copyWith({
    String? name,
    String? dbPath,
    int? nodeCount,
    int? fileSizeBytes,
    DateTime? lastOpenedAt,
  }) {
    return RecentWorkspaceEntry(
      name: name ?? this.name,
      dbPath: dbPath ?? this.dbPath,
      nodeCount: nodeCount ?? this.nodeCount,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'db_path': dbPath,
        'node_count': nodeCount,
        'file_size_bytes': fileSizeBytes,
        'last_opened_at': lastOpenedAt.millisecondsSinceEpoch,
      };

  factory RecentWorkspaceEntry.fromJson(Map<String, dynamic> json) {
    final rawTime = json['last_opened_at'];
    final lastOpened = rawTime is int
        ? DateTime.fromMillisecondsSinceEpoch(rawTime)
        : DateTime.now();
    return RecentWorkspaceEntry(
      name: (json['name'] as String?) ?? 'Mundo sem título',
      dbPath: (json['db_path'] as String?) ?? '',
      nodeCount: (json['node_count'] as num?)?.toInt() ?? 0,
      fileSizeBytes: (json['file_size_bytes'] as num?)?.toInt() ?? 0,
      lastOpenedAt: lastOpened,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecentWorkspaceEntry &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          dbPath == other.dbPath &&
          nodeCount == other.nodeCount &&
          fileSizeBytes == other.fileSizeBytes &&
          lastOpenedAt == other.lastOpenedAt;

  @override
  int get hashCode =>
      Object.hash(name, dbPath, nodeCount, fileSizeBytes, lastOpenedAt);
}

/// Sessão ativa de um mundo SQLite carregado no Asterism.
class ActiveWorkspaceSession {
  final String name;
  final String dbPath;
  final SqliteEngine engine;
  final SqliteGraphRepository repository;
  final EventSourcingManager eventSourcing;
  final IpcCommandDispatcher dispatcher;

  const ActiveWorkspaceSession({
    required this.name,
    required this.dbPath,
    required this.engine,
    required this.repository,
    required this.eventSourcing,
    required this.dispatcher,
  });
}

/// Gerenciador de ciclo de vida de mundos (`.asterism.db`), presets ontológicos,
/// lista de recentes e hot-swap seguro com liberação de locks SQLite WAL no Windows.
class WorkspaceManager {
  final String baseConfigDir;
  ActiveWorkspaceSession? _currentSession;

  final StreamController<ActiveWorkspaceSession?> _sessionController =
      StreamController<ActiveWorkspaceSession?>.broadcast();

  WorkspaceManager({
    String? baseConfigDir,
    Map<String, String>? environment,
  }) : baseConfigDir = baseConfigDir ??
            AsterismPaths.resolveConfigDir(environment: environment);

  /// Sessão de mundo atualmente aberta, ou `null` quando nenhuma estiver ativa.
  ActiveWorkspaceSession? get currentSession => _currentSession;

  /// Stream reativa emitida sempre que a sessão ativa é trocada ou fechada.
  Stream<ActiveWorkspaceSession?> get onSessionChanged =>
      _sessionController.stream;

  /// Caminho do arquivo `recent_workspaces.json`.
  String get recentWorkspacesFilePath =>
      '$baseConfigDir${Platform.pathSeparator}recent_workspaces.json';

  /// Diretório padrão onde novos mundos `.asterism.db` são criados.
  String get worldsRootDir => '$baseConfigDir${Platform.pathSeparator}worlds';

  /// Fecha de forma limpa a sessão atual, drenando streams e truncando o WAL/SHM.
  Future<void> closeCurrentSession() async {
    final active = _currentSession;
    if (active == null) return;

    _currentSession = null;
    if (!_sessionController.isClosed) {
      _sessionController.add(null);
    }

    try {
      active.repository.close();
    } catch (_) {}

    try {
      active.engine.checkpointAndClose();
    } catch (_) {}
  }

  /// Cria um novo mundo em branco com um nó inicial e view de escrita ativa.
  Future<ActiveWorkspaceSession> createBlankWorld(
    String name, {
    String? customDbPath,
  }) async {
    final trimmedName =
        name.trim().isEmpty ? 'Novo Mundo Asterism' : name.trim();
    await closeCurrentSession();

    final dbPath = customDbPath ?? _allocateDefaultDbPath(trimmedName);
    _ensureParentDir(dbPath);

    final session = _openSessionInternal(dbPath, trimmedName);
    final now = DateTime.now();

    final docSchema = SchemaDefinition(
      id: 'document_schema',
      label: 'Documento',
      fields: const {
        'status': FieldDefinition(name: 'status', type: FieldType.string),
      },
      createdAt: now,
      updatedAt: now,
    );
    await session.repository.upsertSchema(docSchema);

    final welcomeNode = NodeEntity(
      id: 'node_welcome_notes',
      schemaId: 'document_schema',
      label: 'Boas-vindas — $trimmedName',
      tags: const ['folder:Capítulos'],
      data: const {'status': 'Rascunho'},
      contentMd:
          '# $trimmedName\n\nComece a estruturar seus capítulos, personagens, locais e sistemas aqui ou peça ao Agente no painel lateral.',
      createdAt: now,
      updatedAt: now,
    );
    await session.repository.upsertNode(welcomeNode);

    final layoutTree = {
      'id': 'view_blank_root',
      'type': 'rich_buffer',
      'title': welcomeNode.label,
      'props': {'node_id': welcomeNode.id},
    };
    await session.repository.upsertView(
      ViewDefinition(
        id: 'view_blank_world',
        name: 'Escrita',
        layoutTreeJson: jsonEncode(layoutTree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );

    _passiveCheckpoint(session.engine);
    await _activateAndRecordSession(session);
    return session;
  }

  /// Cria um mundo pré-populado com os 4 átomos reais de acordo com [preset].
  Future<ActiveWorkspaceSession> createFromPreset(
    StarterPresetType preset, {
    String? customName,
    String? customDbPath,
  }) async {
    final worldName = (customName != null && customName.trim().isNotEmpty)
        ? customName.trim()
        : preset.defaultWorldName;

    await closeCurrentSession();

    final dbPath = customDbPath ?? _allocateDefaultDbPath(worldName);
    _ensureParentDir(dbPath);

    final session = _openSessionInternal(dbPath, worldName);
    await _populatePreset(session.repository, preset);

    _passiveCheckpoint(session.engine);
    await _activateAndRecordSession(session);
    return session;
  }

  /// Abre um arquivo `.asterism.db` existente realizando hot-swap seguro da sessão anterior.
  Future<ActiveWorkspaceSession> openWorkspace(
    String dbPath, {
    String? name,
  }) async {
    await closeCurrentSession();
    _ensureParentDir(dbPath);

    final resolvedName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : _inferWorldName(dbPath);
    final session = _openSessionInternal(dbPath, resolvedName);

    _passiveCheckpoint(session.engine);
    await _activateAndRecordSession(session);
    return session;
  }

  /// Exporta os 4 átomos (`schemas`, `nodes`, `edges`, `views`) da sessão atual para um arquivo JSON.
  Future<void> exportCurrentToJsonFile(String outputPath) async {
    final active = _currentSession;
    if (active == null) {
      throw StateError('Nenhuma sessão de workspace ativa para exportar.');
    }

    final schemas = await active.repository.listSchemas();
    final nodes = await active.repository.queryNodes();
    final edges = await active.repository.queryEdges();
    final views = await active.repository.listViews();

    final payload = {
      'version': '2.0',
      'name': active.name,
      'exported_at': DateTime.now().millisecondsSinceEpoch,
      'schemas': schemas.map((s) => s.toJson()).toList(),
      'nodes': nodes.map((n) => n.toJson()).toList(),
      'edges': edges.map((e) => e.toJson()).toList(),
      'views': views.map((v) => v.toJson()).toList(),
    };

    final outFile = File(outputPath);
    if (!outFile.parent.existsSync()) {
      outFile.parent.createSync(recursive: true);
    }
    await outFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
    );
  }

  /// Importa ou clona um arquivo `.json` (ou `.asterism.db`) para um novo `.asterism.db` e abre a sessão.
  Future<ActiveWorkspaceSession> importFromJsonFile(
    String jsonFilePath, {
    String? targetDbPath,
  }) async {
    final sourceFile = File(jsonFilePath);
    if (!sourceFile.existsSync()) {
      throw ArgumentError('Arquivo de origem não encontrado: $jsonFilePath');
    }

    // Se o usuário selecionou diretamente um arquivo .db / .asterism.db binário, copia ou abre.
    final lowerPath = jsonFilePath.toLowerCase();
    if (lowerPath.endsWith('.db') || lowerPath.endsWith('.sqlite')) {
      if (targetDbPath != null && targetDbPath != jsonFilePath) {
        _ensureParentDir(targetDbPath);
        sourceFile.copySync(targetDbPath);
        return openWorkspace(targetDbPath);
      }
      return openWorkspace(jsonFilePath);
    }

    final rawContent = await sourceFile.readAsString();
    final decoded = jsonDecode(rawContent) as Map<String, dynamic>;
    final worldName = (decoded['name'] as String?)?.trim().isNotEmpty == true
        ? (decoded['name'] as String).trim()
        : _inferWorldName(jsonFilePath);

    await closeCurrentSession();

    final dbPath = targetDbPath ?? _allocateDefaultDbPath(worldName);
    _ensureParentDir(dbPath);
    if (File(dbPath).existsSync()) {
      File(dbPath).deleteSync();
    }

    final session = _openSessionInternal(dbPath, worldName);

    final schemasRaw = (decoded['schemas'] as List<dynamic>?) ?? const [];
    final nodesRaw = (decoded['nodes'] as List<dynamic>?) ?? const [];
    final edgesRaw = (decoded['edges'] as List<dynamic>?) ?? const [];
    final viewsRaw = (decoded['views'] as List<dynamic>?) ?? const [];

    for (final s in schemasRaw) {
      if (s is Map<String, dynamic>) {
        await session.repository.upsertSchema(SchemaDefinition.fromJson(s));
      }
    }
    for (final n in nodesRaw) {
      if (n is Map<String, dynamic>) {
        await session.repository.upsertNode(NodeEntity.fromJson(n));
      }
    }
    for (final e in edgesRaw) {
      if (e is Map<String, dynamic>) {
        await session.repository.linkEdge(EdgeEntity.fromJson(e));
      }
    }
    for (final v in viewsRaw) {
      if (v is Map<String, dynamic>) {
        await session.repository.upsertView(ViewDefinition.fromJson(v));
      }
    }

    _passiveCheckpoint(session.engine);
    await _activateAndRecordSession(session);
    return session;
  }

  /// Lista os mundos recentes ordenados por `lastOpenedAt` decrescente, atualizando o tamanho em disco.
  List<RecentWorkspaceEntry> listRecentWorkspaces() {
    final file = File(recentWorkspacesFilePath);
    if (!file.existsSync()) return const [];

    try {
      final raw = file.readAsStringSync();
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final entries = <RecentWorkspaceEntry>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          var entry = RecentWorkspaceEntry.fromJson(item);
          final dbFile = File(entry.dbPath);
          if (dbFile.existsSync()) {
            entry = entry.copyWith(fileSizeBytes: dbFile.lengthSync());
          }
          entries.add(entry);
        }
      }

      entries.sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
      return List.unmodifiable(entries);
    } catch (_) {
      return const [];
    }
  }

  /// Encerra a sessão ativa e fecha o stream controller do gerenciador.
  Future<void> dispose() async {
    await closeCurrentSession();
    await _sessionController.close();
  }

  // ==========================================
  // MÉTODOS PRIVADOS & POPULAÇÃO DE PRESETS
  // ==========================================

  ActiveWorkspaceSession _openSessionInternal(String dbPath, String name) {
    final engine = SqliteEngine.openFile(dbPath);
    final repository = SqliteGraphRepository(engine);
    final eventSourcing = EventSourcingManager(
      engine: engine,
      repository: repository,
    );
    final dispatcher = IpcCommandDispatcher(
      repository: repository,
      eventSourcing: eventSourcing,
    );

    return ActiveWorkspaceSession(
      name: name,
      dbPath: dbPath,
      engine: engine,
      repository: repository,
      eventSourcing: eventSourcing,
      dispatcher: dispatcher,
    );
  }

  Future<void> _activateAndRecordSession(ActiveWorkspaceSession session) async {
    _currentSession = session;
    final nodeCount = await session.repository.countNodes();
    final dbFile = File(session.dbPath);
    final sizeBytes = dbFile.existsSync() ? dbFile.lengthSync() : 0;

    _upsertRecentEntry(
      RecentWorkspaceEntry(
        name: session.name,
        dbPath: session.dbPath,
        nodeCount: nodeCount,
        fileSizeBytes: sizeBytes,
        lastOpenedAt: DateTime.now(),
      ),
    );

    if (!_sessionController.isClosed) {
      _sessionController.add(session);
    }
  }

  void _upsertRecentEntry(RecentWorkspaceEntry entry) {
    final current = listRecentWorkspaces().toList();
    current.removeWhere(
      (e) => e.dbPath.toLowerCase() == entry.dbPath.toLowerCase(),
    );
    current.insert(0, entry);

    final file = File(recentWorkspacesFilePath);
    if (!file.parent.existsSync()) {
      file.parent.createSync(recursive: true);
    }
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(
        current.map((e) => e.toJson()).toList(),
      ),
    );
  }

  void _passiveCheckpoint(SqliteEngine engine) {
    try {
      engine.db.execute('PRAGMA wal_checkpoint(PASSIVE);');
    } catch (_) {}
  }

  String _allocateDefaultDbPath(String worldName) {
    final slug = _slugify(worldName);
    final baseDir = '$worldsRootDir${Platform.pathSeparator}$slug';
    final candidate = '$baseDir${Platform.pathSeparator}.asterism.db';
    if (!File(candidate).existsSync()) {
      return candidate;
    }
    final uniqueDir = '${baseDir}_${DateTime.now().millisecondsSinceEpoch}';
    return '$uniqueDir${Platform.pathSeparator}.asterism.db';
  }

  void _ensureParentDir(String filePath) {
    final parent = File(filePath).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
  }

  String _inferWorldName(String pathStr) {
    final existing = listRecentWorkspaces();
    for (final entry in existing) {
      if (entry.dbPath.toLowerCase() == pathStr.toLowerCase()) {
        return entry.name;
      }
    }
    final normalized = pathStr.replaceAll('\\', '/');
    final parts = normalized.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'Mundo Asterism';
    final fileName = parts.last;
    if (fileName == '.asterism.db' && parts.length >= 2) {
      return parts[parts.length - 2].replaceAll('-', ' ').replaceAll('_', ' ');
    }
    return fileName
        .replaceAll('.asterism.db', '')
        .replaceAll('.db', '')
        .replaceAll('.json', '');
  }

  String _slugify(String input) {
    const accents = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
    const without = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
    var out = input.trim();
    for (int i = 0; i < accents.length; i++) {
      out = out.replaceAll(accents[i], without[i]);
    }
    out = out
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return out.isEmpty ? 'mundo-asterism' : out;
  }

  Future<void> _populatePreset(
    SqliteGraphRepository repo,
    StarterPresetType preset,
  ) async {
    switch (preset) {
      case StarterPresetType.fantasyWriter:
        await _populateFantasyWriter(repo);
        break;
      case StarterPresetType.rpgMaster:
        await _populateRpgMaster(repo);
        break;
      case StarterPresetType.loreResearcher:
        await _populateLoreResearcher(repo);
        break;
      case StarterPresetType.magicSystem:
        await _populateMagicSystem(repo);
        break;
    }
  }

  /// Preset 1: Crônicas de Vhal (idêntico à Página 1 do Molde).
  Future<void> _populateFantasyWriter(SqliteGraphRepository repo) async {
    final now = DateTime.now();

    // 1. Schemas
    await repo.upsertSchema(
      SchemaDefinition(
        id: 'character_schema',
        label: 'Personagem',
        fields: const {
          'role': FieldDefinition(name: 'role', type: FieldType.string),
          'origin': FieldDefinition(name: 'origin', type: FieldType.string),
          'affinity': FieldDefinition(name: 'affinity', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertSchema(
      SchemaDefinition(
        id: 'location_schema',
        label: 'Local',
        fields: const {
          'region': FieldDefinition(name: 'region', type: FieldType.string),
          'altitude': FieldDefinition(name: 'altitude', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertSchema(
      SchemaDefinition(
        id: 'chapter_schema',
        label: 'Capítulo',
        fields: const {
          'number': FieldDefinition(name: 'number', type: FieldType.number),
          'pov': FieldDefinition(name: 'pov', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertSchema(
      SchemaDefinition(
        id: 'rune_schema',
        label: 'Runa',
        fields: const {
          'tier': FieldDefinition(name: 'tier', type: FieldType.string),
          'cost': FieldDefinition(name: 'cost', type: FieldType.string),
          'glyph_svg':
              FieldDefinition(name: 'glyph_svg', type: FieldType.svgPath),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 2. Nodes (com tags de pasta do molde: Personagens, Locais, Capítulos, Runas)
    await repo.upsertNode(
      NodeEntity(
        id: 'char_lyra_vhal',
        schemaId: 'character_schema',
        label: 'Lyra Vhal',
        tags: const ['folder:Personagens', 'protagonista'],
        data: const {
          'role': 'Cartógrafa de Runas',
          'origin': 'Ilha Serrana',
          'affinity': 'Chama Fractal',
        },
        contentMd:
            '# Lyra Vhal\n\nCartógrafa e herdeira das antigas matrizes de fogo da Ilha Serrana.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'char_mestre_oren',
        schemaId: 'character_schema',
        label: 'Mestre Oren',
        tags: const ['folder:Personagens', 'mentor'],
        data: const {
          'role': 'Arquivista do Observatório',
          'origin': 'Cidadela de Cinza',
          'affinity': 'Selo Basal',
        },
        contentMd:
            '# Mestre Oren\n\nPreceptor de Lyra no Observatório da Ilha Serrana.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'loc_ilha_serrana',
        schemaId: 'location_schema',
        label: 'Ilha Serrana',
        tags: const ['folder:Locais', 'santuário'],
        data: const {
          'region': 'Arquipélago de Vhal',
          'altitude': '2.400m acima do Mar de Bruma',
        },
        contentMd:
            '# Ilha Serrana\n\nPico basáltico cercado por correntes térmicas onde repousa a forja primordial.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'chap_01_chama_fractal',
        schemaId: 'chapter_schema',
        label: 'Capítulo 01 — A Chama Fractal',
        tags: const ['folder:Capítulos', 'ato-1'],
        data: const {
          'number': 1,
          'pov': 'Lyra Vhal',
        },
        contentMd:
            '# Capítulo 01 — A Chama Fractal\n\nO vento cortava as escarpas da **Ilha Serrana** quando **Lyra Vhal** abriu o astrolábio de bronze.\n\nNo centro da câmara, a **Chama Fractal** pulsava em três frequências simultâneas, conforme **Mestre Oren** havia alertado nos pergaminhos.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'chap_02_observatorio',
        schemaId: 'chapter_schema',
        label: 'Capítulo 02',
        tags: const ['folder:Capítulos', 'ato-1'],
        data: const {
          'number': 2,
          'pov': 'Mestre Oren',
        },
        contentMd:
            '# Capítulo 02 — O Selo de Basalto\n\nAs notas de Mestre Oren revelam a fissura sob a Ilha Serrana.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'rune_chama_fractal',
        schemaId: 'rune_schema',
        label: 'Chama Fractal',
        tags: const ['folder:Runas', 'primordial'],
        data: const {
          'tier': 'Matriz de 3ª Ordem',
          'cost': '12 Éter / Pulso',
          'glyph_svg': 'M 50 10 L 90 85 L 10 85 Z',
        },
        contentMd:
            '# Chama Fractal\n\nRuna viva capaz de desdobrar calor em geometrias autossimilares.',
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 3. Edges (conectando os nós da constelação do molde)
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_lyra_ilha',
        sourceId: 'char_lyra_vhal',
        targetId: 'loc_ilha_serrana',
        relation: 'habita',
        meta: const {'x': 0.35, 'y': 0.42},
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_chap1_chama',
        sourceId: 'chap_01_chama_fractal',
        targetId: 'rune_chama_fractal',
        relation: 'revela',
        meta: const {'x': 0.62, 'y': 0.28},
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_chama_ilha',
        sourceId: 'rune_chama_fractal',
        targetId: 'loc_ilha_serrana',
        relation: 'ancorada_em',
        meta: const {'x': 0.50, 'y': 0.55},
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_lyra_oren',
        sourceId: 'char_lyra_vhal',
        targetId: 'char_mestre_oren',
        relation: 'discípula_de',
        meta: const {'x': 0.25, 'y': 0.65},
        createdAt: now,
      ),
    );

    // 4. Views (Visão de Mundo ativa: split vertical com graph_canvas em cima + rich_buffer embaixo)
    final worldViewTree = {
      'id': 'split_vhal_root',
      'type': 'split',
      'direction': 'vertical',
      'ratio': 0.48,
      'children': [
        {
          'id': 'panel_vhal_graph',
          'type': 'graph_canvas',
          'title': 'Grafo · Crônicas de Vhal',
          'props': {
            'root_node_id': 'char_lyra_vhal',
          },
        },
        {
          'id': 'panel_vhal_editor',
          'type': 'rich_buffer',
          'title': 'Capítulo 01 — A Chama Fractal',
          'props': {
            'node_id': 'chap_01_chama_fractal',
          },
        },
      ],
    };

    await repo.upsertView(
      ViewDefinition(
        id: 'view_visao_de_mundo',
        name: 'Visão de Mundo',
        layoutTreeJson: jsonEncode(worldViewTree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  /// Preset 2: Campanha de Valdoria (Mestre de RPG).
  Future<void> _populateRpgMaster(SqliteGraphRepository repo) async {
    final now = DateTime.now();

    await repo.upsertSchema(
      SchemaDefinition(
        id: 'npc_schema',
        label: 'Ficha de NPC',
        fields: const {
          'faction': FieldDefinition(name: 'faction', type: FieldType.string),
          'level': FieldDefinition(name: 'level', type: FieldType.number),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertSchema(
      SchemaDefinition(
        id: 'session_schema',
        label: 'Sessão de Campanha',
        fields: const {
          'time_point':
              FieldDefinition(name: 'time_point', type: FieldType.number),
          'lane': FieldDefinition(name: 'lane', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.upsertNode(
      NodeEntity(
        id: 'npc_comandante_vael',
        schemaId: 'npc_schema',
        label: 'Comandante Vael',
        tags: const ['folder:Personagens', 'facção:Guarda Solar'],
        data: const {'faction': 'Guarda Solar', 'level': 9},
        contentMd:
            '# Comandante Vael\n\nLíder da guarnição da Fronteira Norte.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'npc_sylas_corvo',
        schemaId: 'npc_schema',
        label: 'Sylas do Corvo',
        tags: const ['folder:Personagens', 'facção:Véu Noturno'],
        data: const {'faction': 'Véu Noturno', 'level': 8},
        contentMd: '# Sylas do Corvo\n\nInformante nas docas de Valdoria.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'loc_forte_valdoria',
        label: 'Forte de Valdoria',
        tags: const ['folder:Locais'],
        data: const {'region': 'Vale Real'},
        contentMd: '# Forte de Valdoria\n\nBastião central da campanha.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'sess_01_emboscada',
        schemaId: 'session_schema',
        label: 'Sessão 01 — Emboscada no Passo',
        tags: const ['folder:Capítulos'],
        data: const {'time_point': 1, 'lane': 'Ato I'},
        contentMd:
            '# Sessão 01 — Emboscada no Passo\n\nOs aventureiros interceptam a caravana.',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_vael_forte',
        sourceId: 'npc_comandante_vael',
        targetId: 'loc_forte_valdoria',
        relation: 'comanda',
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_sess1_vael',
        sourceId: 'sess_01_emboscada',
        targetId: 'npc_comandante_vael',
        relation: 'envolve',
        createdAt: now,
      ),
    );

    final tree = {
      'id': 'split_rpg_root',
      'type': 'split',
      'direction': 'vertical',
      'ratio': 0.5,
      'children': [
        {
          'id': 'panel_rpg_graph',
          'type': 'graph_canvas',
          'title': 'Grafo · Campanha de Valdoria',
          'props': {'root_node_id': 'npc_comandante_vael'},
        },
        {
          'id': 'panel_rpg_notes',
          'type': 'rich_buffer',
          'title': 'Sessão 01 — Emboscada no Passo',
          'props': {'node_id': 'sess_01_emboscada'},
        },
      ],
    };

    await repo.upsertView(
      ViewDefinition(
        id: 'view_rpg_world',
        name: 'Visão de Mundo',
        layoutTreeJson: jsonEncode(tree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  /// Preset 3: Arquivo de Kyralin (Pesquisador de Lore).
  Future<void> _populateLoreResearcher(SqliteGraphRepository repo) async {
    final now = DateTime.now();

    await repo.upsertSchema(
      SchemaDefinition(
        id: 'codex_entry_schema',
        label: 'Entrada de Códice',
        fields: const {
          'era': FieldDefinition(name: 'era', type: FieldType.string),
          'source': FieldDefinition(name: 'source', type: FieldType.string),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.upsertNode(
      NodeEntity(
        id: 'lore_tratado_cinza',
        schemaId: 'codex_entry_schema',
        label: 'Tratado da Cinza Primordial',
        tags: const ['folder:Capítulos', 'fonte-primária'],
        data: const {'era': 'Primeira Era', 'source': 'Tomo III de Kyralin'},
        contentMd:
            '# Tratado da Cinza Primordial\n\nTranscrição comentada dos fragmentos encontrados no Santuário.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'lore_santuario_kyralin',
        schemaId: 'codex_entry_schema',
        label: 'Santuário Submerso de Kyralin',
        tags: const ['folder:Locais'],
        data: const {'era': 'Primeira Era', 'source': 'Mapa Náutico IV'},
        contentMd: '# Santuário Submerso de Kyralin\n\nRuínas sob a caldeira.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'lore_cronista_thal',
        schemaId: 'codex_entry_schema',
        label: 'Cronista Thal',
        tags: const ['folder:Personagens'],
        data: const {'era': 'Segunda Era', 'source': 'Epístolas'},
        contentMd: '# Cronista Thal\n\nAutor das traduções de Kyralin.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'lore_runa_ignis',
        schemaId: 'codex_entry_schema',
        label: 'Runa Mãe: Ignis',
        tags: const ['folder:Runas'],
        data: const {'era': 'Era Mítica', 'source': 'Estela Basal'},
        contentMd: '# Runa Mãe: Ignis\n\nInscrição matriz do arquivo.',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_tratado_santuario',
        sourceId: 'lore_tratado_cinza',
        targetId: 'lore_santuario_kyralin',
        relation: 'cita',
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_thal_tratado',
        sourceId: 'lore_cronista_thal',
        targetId: 'lore_tratado_cinza',
        relation: 'traduziu',
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_tratado_ignis',
        sourceId: 'lore_tratado_cinza',
        targetId: 'lore_runa_ignis',
        relation: 'decifra',
        createdAt: now,
      ),
    );

    final tree = {
      'id': 'split_lore_root',
      'type': 'split',
      'direction': 'vertical',
      'ratio': 0.5,
      'children': [
        {
          'id': 'panel_lore_graph',
          'type': 'graph_canvas',
          'title': 'Grafo · Arquivo de Kyralin',
          'props': {'root_node_id': 'lore_tratado_cinza'},
        },
        {
          'id': 'panel_lore_editor',
          'type': 'rich_buffer',
          'title': 'Tratado da Cinza Primordial',
          'props': {'node_id': 'lore_tratado_cinza'},
        },
      ],
    };

    await repo.upsertView(
      ViewDefinition(
        id: 'view_lore_world',
        name: 'Visão de Mundo',
        layoutTreeJson: jsonEncode(tree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  /// Preset 4: Sistema de Magia Runa.
  Future<void> _populateMagicSystem(SqliteGraphRepository repo) async {
    final now = DateTime.now();

    await repo.upsertSchema(
      SchemaDefinition(
        id: 'magic_rune_schema',
        label: 'Fórmula Rúnica',
        fields: const {
          'mana_cost':
              FieldDefinition(name: 'mana_cost', type: FieldType.number),
          'element': FieldDefinition(name: 'element', type: FieldType.string),
          'glyph_svg':
              FieldDefinition(name: 'glyph_svg', type: FieldType.svgPath),
        },
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.upsertNode(
      NodeEntity(
        id: 'magic_runa_ignis',
        schemaId: 'magic_rune_schema',
        label: 'Matriz Ignis Prime',
        tags: const ['folder:Runas'],
        data: const {
          'mana_cost': 15,
          'element': 'Fogo',
          'glyph_svg': 'M 50 10 L 90 90 L 10 90 Z',
        },
        contentMd:
            '# Matriz Ignis Prime\n\nEquação de canalização térmica: `E = (mana * 1.8) / distância`.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'magic_runa_aether',
        schemaId: 'magic_rune_schema',
        label: 'Vórtice de Éter',
        tags: const ['folder:Runas'],
        data: const {
          'mana_cost': 25,
          'element': 'Éter',
          'glyph_svg': 'M 20 20 H 80 V 80 H 20 Z',
        },
        contentMd:
            '# Vórtice de Éter\n\nAmplificador harmônico de segunda ordem.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'magic_lei_conservacao',
        label: 'Primeira Lei da Ressonância',
        tags: const ['folder:Capítulos'],
        data: const {' postulate': 'Conservação de Fluxo'},
        contentMd:
            '# Primeira Lei da Ressonância\n\nNenhuma runa derivada pode exceder a capacidade térmica do seu glifo raiz.',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.upsertNode(
      NodeEntity(
        id: 'magic_forja_astral',
        label: 'Câmara de Ressonância',
        tags: const ['folder:Locais'],
        data: const {'capacity': 500},
        contentMd: '# Câmara de Ressonância\n\nLaboratório de testes rúnicos.',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_ignis_aether',
        sourceId: 'magic_runa_ignis',
        targetId: 'magic_runa_aether',
        relation: 'amplifica',
        createdAt: now,
      ),
    );
    await repo.linkEdge(
      EdgeEntity(
        id: 'edge_lei_ignis',
        sourceId: 'magic_lei_conservacao',
        targetId: 'magic_runa_ignis',
        relation: 'rege',
        createdAt: now,
      ),
    );

    final tree = {
      'id': 'split_magic_root',
      'type': 'split',
      'direction': 'vertical',
      'ratio': 0.5,
      'children': [
        {
          'id': 'panel_magic_graph',
          'type': 'graph_canvas',
          'title': 'Grafo · Sistema de Magia Runa',
          'props': {'root_node_id': 'magic_runa_ignis'},
        },
        {
          'id': 'panel_magic_editor',
          'type': 'rich_buffer',
          'title': 'Primeira Lei da Ressonância',
          'props': {'node_id': 'magic_lei_conservacao'},
        },
      ],
    };

    await repo.upsertView(
      ViewDefinition(
        id: 'view_magic_world',
        name: 'Visão de Mundo',
        layoutTreeJson: jsonEncode(tree),
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
}
