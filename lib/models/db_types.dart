/// Supported database engines in OpenPSG.
enum DbEngine {
  postgres,
  mysql;

  String get displayName => switch (this) {
        DbEngine.postgres => 'PostgreSQL',
        DbEngine.mysql => 'MySQL',
      };

  int get defaultPort => switch (this) {
        DbEngine.postgres => 5432,
        DbEngine.mysql => 3306,
      };

  static DbEngine fromProtocol(String protocol) {
    final normalized = protocol.toLowerCase().trim();
    if (normalized.contains('mysql')) return DbEngine.mysql;
    return DbEngine.postgres;
  }
}

/// TLS/SSL verification mode for database connections.
enum DbSslMode {
  disable,
  require,
  verifyFull;

  static DbSslMode fromName(String? raw, {bool fallbackUseSsl = false}) {
    if (raw != null) {
      for (final mode in DbSslMode.values) {
        if (mode.name == raw) return mode;
      }
    }
    return fallbackUseSsl ? DbSslMode.require : DbSslMode.disable;
  }
}

/// Connection parameters for a direct or Teleport-tunneled database.
class DbConnectionConfig {
  final DbEngine engine;
  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final bool useSsl;
  final DbSslMode? sslMode;
  final String? teleportDbName;

  const DbConnectionConfig({
    required this.engine,
    required this.host,
    required this.port,
    required this.database,
    required this.username,
    this.password = '',
    this.useSsl = false,
    this.sslMode,
    this.teleportDbName,
  });

  DbSslMode get effectiveSslMode =>
      sslMode ?? (useSsl ? DbSslMode.require : DbSslMode.disable);

  bool get isSslEnabled => effectiveSslMode != DbSslMode.disable;

  bool get isTeleport => teleportDbName != null;
}

/// Type of saved database connection profile.
enum SavedConnectionType {
  direct,
  teleportDb,
  teleportSsh;

  static SavedConnectionType fromName(String? raw) {
    return SavedConnectionType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => SavedConnectionType.direct,
    );
  }
}

/// A persisted database connection profile for quick selection and reconnect.
class SavedConnection {
  final String id;
  final String name;
  final SavedConnectionType type;
  final DbEngine engine;
  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final bool useSsl;
  final DbSslMode? sslMode;
  final String? teleportDbName;
  final String? sshUser;
  final String? sshNode;
  final DateTime? lastUsedAt;

  const SavedConnection({
    required this.id,
    required this.name,
    required this.type,
    required this.engine,
    required this.host,
    required this.port,
    required this.database,
    required this.username,
    this.password = '',
    this.useSsl = false,
    this.sslMode,
    this.teleportDbName,
    this.sshUser,
    this.sshNode,
    this.lastUsedAt,
  });

  DbSslMode get effectiveSslMode =>
      sslMode ?? (useSsl ? DbSslMode.require : DbSslMode.disable);

  bool get isSslEnabled => effectiveSslMode != DbSslMode.disable;

  SavedConnection copyWith({
    String? id,
    String? name,
    SavedConnectionType? type,
    DbEngine? engine,
    String? host,
    int? port,
    String? database,
    String? username,
    String? password,
    bool? useSsl,
    DbSslMode? sslMode,
    String? teleportDbName,
    String? sshUser,
    String? sshNode,
    DateTime? lastUsedAt,
  }) {
    final nextSslMode = sslMode ?? this.sslMode;
    final nextUseSsl = useSsl ??
        (sslMode != null ? sslMode != DbSslMode.disable : this.useSsl);
    return SavedConnection(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      engine: engine ?? this.engine,
      host: host ?? this.host,
      port: port ?? this.port,
      database: database ?? this.database,
      username: username ?? this.username,
      password: password ?? this.password,
      useSsl: nextUseSsl,
      sslMode: nextSslMode,
      teleportDbName: teleportDbName ?? this.teleportDbName,
      sshUser: sshUser ?? this.sshUser,
      sshNode: sshNode ?? this.sshNode,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  /// Serializes connection metadata without plaintext passwords.
  /// Passwords are stored separately via [SecretStore] (Android Keystore).
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'engine': engine.name,
        'host': host,
        'port': port,
        'database': database,
        'username': username,
        'useSsl': isSslEnabled,
        'sslMode': effectiveSslMode.name,
        if (teleportDbName != null) 'teleportDbName': teleportDbName,
        if (sshUser != null) 'sshUser': sshUser,
        if (sshNode != null) 'sshNode': sshNode,
        if (lastUsedAt != null) 'lastUsedAt': lastUsedAt!.toIso8601String(),
      };

  factory SavedConnection.fromJson(Map<String, dynamic> json) {
    final engineName = json['engine']?.toString() ?? 'postgres';
    final engine = engineName == 'mysql' ? DbEngine.mysql : DbEngine.postgres;
    final legacyUseSsl = json['useSsl'] == true;
    final parsedSslMode = DbSslMode.fromName(
      json['sslMode']?.toString(),
      fallbackUseSsl: legacyUseSsl,
    );
    return SavedConnection(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      type: SavedConnectionType.fromName(json['type']?.toString()),
      engine: engine,
      host: json['host']?.toString() ?? '',
      port: (json['port'] as num?)?.toInt() ?? engine.defaultPort,
      database: json['database']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      password: json['password']?.toString() ?? '',
      useSsl: parsedSslMode != DbSslMode.disable,
      sslMode: parsedSslMode,
      teleportDbName: json['teleportDbName']?.toString(),
      sshUser: json['sshUser']?.toString(),
      sshNode: json['sshNode']?.toString(),
      lastUsedAt: json['lastUsedAt'] != null
          ? DateTime.tryParse(json['lastUsedAt'].toString())
          : null,
    );
  }

  String get subtitle {
    switch (type) {
      case SavedConnectionType.direct:
        return '${engine.displayName} · $host:$port/$database';
      case SavedConnectionType.teleportDb:
        return 'Teleport DB · ${teleportDbName ?? ''} ($database)';
      case SavedConnectionType.teleportSsh:
        return 'Teleport SSH · ${sshUser ?? ''}@${sshNode ?? ''} → $host:$port/$database';
    }
  }
}

/// Active Teleport authentication session.
class TeleportSession {
  final String proxy;
  final String username;
  final String cluster;
  final DateTime? validUntil;
  final bool active;

  const TeleportSession({
    required this.proxy,
    required this.username,
    required this.cluster,
    this.validUntil,
    required this.active,
  });

  factory TeleportSession.fromJson(Map<String, dynamic> json) {
    return TeleportSession(
      proxy: json['proxy']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      cluster: json['cluster']?.toString() ?? '',
      validUntil: json['validUntil'] != null
          ? DateTime.tryParse(json['validUntil'].toString())
          : null,
      active: json['active'] == true,
    );
  }
}

/// A database resource discovered from Teleport (`tsh db ls`).
class TeleportDatabase {
  final String name;
  final String protocol;
  final String uri;
  final String description;
  final List<String> users;
  final List<String> names;
  final Map<String, String> labels;

  const TeleportDatabase({
    required this.name,
    required this.protocol,
    required this.uri,
    this.description = '',
    this.users = const [],
    this.names = const [],
    this.labels = const {},
  });

  DbEngine get engine => DbEngine.fromProtocol(protocol);

  factory TeleportDatabase.fromJson(Map<String, dynamic> json) {
    final spec = json['spec'] as Map<String, dynamic>? ?? json;
    final meta = json['metadata'] as Map<String, dynamic>? ?? json;
    final rawUsers = json['users'] ?? spec['users'] ?? const [];
    final rawNames = json['names'] ?? spec['names'] ?? const [];
    final rawLabels = meta['labels'] ?? json['labels'] ?? const {};

    return TeleportDatabase(
      name: (meta['name'] ?? json['name'] ?? '').toString(),
      protocol: (spec['protocol'] ?? json['protocol'] ?? 'postgres').toString(),
      uri: (spec['uri'] ?? json['uri'] ?? '').toString(),
      description: (meta['description'] ?? json['description'] ?? '').toString(),
      users: (rawUsers as List).map((e) => e.toString()).toList(),
      names: (rawNames as List).map((e) => e.toString()).toList(),
      labels: Map<String, String>.from(
        (rawLabels as Map).map((k, v) => MapEntry(k.toString(), v.toString())),
      ),
    );
  }
}

/// An active local TCP tunnel created by Teleport (`--tunnel`).
class TeleportTunnel {
  final String dbName;
  final String dbUser;
  final String database;
  final int localPort;
  final String protocol;

  const TeleportTunnel({
    required this.dbName,
    required this.dbUser,
    required this.database,
    required this.localPort,
    required this.protocol,
  });
}

/// Metadata for a database table.
class TableInfo {
  final String schema;
  final String name;

  const TableInfo({required this.schema, required this.name});

  String get qualifiedName => schema.isEmpty ? name : '$schema.$name';
}

/// Metadata for a table column.
class ColumnInfo {
  final String name;
  final String dataType;
  final bool isNullable;
  final bool isPrimaryKey;
  final String? defaultValue;

  const ColumnInfo({
    required this.name,
    required this.dataType,
    required this.isNullable,
    required this.isPrimaryKey,
    this.defaultValue,
  });
}

/// Result of a SQL query or table read.
class QueryResult {
  final List<String> columns;
  final List<Map<String, dynamic>> rows;
  final int? affectedRows;
  final int executionMs;

  const QueryResult({
    required this.columns,
    required this.rows,
    this.affectedRows,
    this.executionMs = 0,
  });
}

/// An executed SQL query stored in local history or marked as favorite.
class SqlHistoryItem {
  final String sql;
  final DateTime executedAt;
  final bool isFavorite;

  const SqlHistoryItem({
    required this.sql,
    required this.executedAt,
    this.isFavorite = false,
  });

  SqlHistoryItem copyWith({
    String? sql,
    DateTime? executedAt,
    bool? isFavorite,
  }) {
    return SqlHistoryItem(
      sql: sql ?? this.sql,
      executedAt: executedAt ?? this.executedAt,
      isFavorite: isFavorite ?? this.isFavorite,
    );
  }

  Map<String, dynamic> toJson() => {
        'sql': sql,
        'executedAt': executedAt.toIso8601String(),
        'isFavorite': isFavorite,
      };

  factory SqlHistoryItem.fromJson(Map<String, dynamic> json) {
    return SqlHistoryItem(
      sql: json['sql']?.toString() ?? '',
      executedAt: json['executedAt'] != null
          ? (DateTime.tryParse(json['executedAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      isFavorite: json['isFavorite'] == true,
    );
  }
}

/// Foreign key relationship between two database tables/columns.
class ForeignKeyInfo {
  final String constraintName;
  final String fromSchema;
  final String fromTable;
  final String fromColumn;
  final String toSchema;
  final String toTable;
  final String toColumn;

  const ForeignKeyInfo({
    required this.constraintName,
    required this.fromSchema,
    required this.fromTable,
    required this.fromColumn,
    required this.toSchema,
    required this.toTable,
    required this.toColumn,
  });

  String get qualifiedFromTable =>
      fromSchema.isEmpty ? fromTable : '$fromSchema.$fromTable';

  String get qualifiedToTable =>
      toSchema.isEmpty ? toTable : '$toSchema.$toTable';
}
