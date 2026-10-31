import 'package:sqlite3/sqlite3.dart';

/// Gerenciador de conexão SQLite de baixo nível para o Asterism Core Engine.
///
/// Responsável por abrir conexões (em arquivo ou em memória), garantir
/// a ativação de chaves estrangeiras (`PRAGMA foreign_keys = ON;`) e
/// aplicar o DDL das 5 tabelas fundamentais da arquitetura.
class SqliteEngine {
  final Database _db;

  SqliteEngine(this._db) {
    _initPragmasAndSchema();
  }

  /// Inicializa uma instância em memória (ideal para testes e ambientes voláteis).
  factory SqliteEngine.inMemory() {
    final db = sqlite3.openInMemory();
    return SqliteEngine(db);
  }

  /// Inicializa uma instância persistente apontando para o arquivo no sistema operacional.
  factory SqliteEngine.openFile(String path) {
    final db = sqlite3.open(path);
    final engine = SqliteEngine(db);
    engine.db.execute('PRAGMA journal_mode = WAL;');
    engine.db.execute('PRAGMA synchronous = NORMAL;');
    return engine;
  }

  /// Retorna a instância ativa do banco de dados SQLite.
  Database get db => _db;

  void _initPragmasAndSchema() {
    // Garante aplicação estrita de integridade referencial (ON DELETE CASCADE / SET NULL)
    _db.execute('PRAGMA foreign_keys = ON;');

    // DDL das 5 tabelas da arquitetura Malleable Engine
    _db.execute('''
CREATE TABLE IF NOT EXISTS schemas (
  id TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  fields_json TEXT NOT NULL DEFAULT '{}',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS nodes (
  id TEXT PRIMARY KEY,
  schema_id TEXT REFERENCES schemas(id) ON DELETE SET NULL,
  label TEXT NOT NULL,
  tags_json TEXT NOT NULL DEFAULT '[]',
  data_json TEXT NOT NULL DEFAULT '{}',
  content_md TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS edges (
  id TEXT PRIMARY KEY,
  source_id TEXT NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
  target_id TEXT NOT NULL REFERENCES nodes(id) ON DELETE CASCADE,
  relation TEXT NOT NULL,
  meta_json TEXT NOT NULL DEFAULT '{}',
  created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_edges_source ON edges(source_id);
CREATE INDEX IF NOT EXISTS idx_edges_target ON edges(target_id);
CREATE INDEX IF NOT EXISTS idx_edges_relation ON edges(relation);

CREATE TABLE IF NOT EXISTS views (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  layout_tree_json TEXT NOT NULL,
  is_active INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS events_log (
  event_id TEXT PRIMARY KEY,
  command TEXT NOT NULL,
  affected_ids_json TEXT NOT NULL DEFAULT '[]',
  before_state_json TEXT,
  after_state_json TEXT,
  timestamp INTEGER NOT NULL
);
''');
  }

  /// Executa uma transação atômica síncrona.
  T transaction<T>(T Function() action) {
    _db.execute('BEGIN TRANSACTION;');
    try {
      final result = action();
      _db.execute('COMMIT;');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  /// Executa checkpoint TRUNCATE do WAL e descompacta páginas livres via VACUUM.
  void compactDatabase() {
    try {
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
    _db.execute('VACUUM;');
  }

  /// Drena e trunca os arquivos WAL/SHM antes de fechar a conexão SQLite.
  void checkpointAndClose() {
    try {
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
    close();
  }

  /// Libera e fecha a conexão com o banco SQLite.
  void close() {
    _db.dispose();
  }
}
