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

/// Connection parameters for a direct or Teleport-tunneled database.
class DbConnectionConfig {
  final DbEngine engine;
  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final bool useSsl;
  final String? teleportDbName;

  const DbConnectionConfig({
    required this.engine,
    required this.host,
    required this.port,
    required this.database,
    required this.username,
    this.password = '',
    this.useSsl = false,
    this.teleportDbName,
  });

  bool get isTeleport => teleportDbName != null;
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
