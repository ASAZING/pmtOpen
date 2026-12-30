import 'package:mysql_client/mysql_client.dart' as my;

import '../../models/db_types.dart';
import 'db_client.dart';

/// MySQL implementation of [DbClient] using the pure-Dart `mysql_client` driver.
class MysqlDbClient implements DbClient {
  @override
  final DbConnectionConfig config;
  my.MySQLConnection? _conn;

  MysqlDbClient(this.config);

  my.MySQLConnection get _activeConn {
    final c = _conn;
    if (c == null || !c.connected) {
      throw StateError('MySQL connection is not open');
    }
    return c;
  }

  String _quoteIdent(String ident) => '`${ident.replaceAll('`', '``')}`';

  String _qualifiedTable(TableInfo table) => table.schema.isEmpty
      ? _quoteIdent(table.name)
      : '${_quoteIdent(table.schema)}.${_quoteIdent(table.name)}';

  @override
  Future<void> connect() async {
    final conn = await my.MySQLConnection.createConnection(
      host: config.host,
      port: config.port,
      userName: config.username,
      password: config.password,
      databaseName: config.database,
      secure: config.isSslEnabled,
    );
    await conn.connect(timeoutMs: 15000);
    _conn = conn;
  }

  @override
  Future<void> close() async {
    await _conn?.close();
    _conn = null;
  }

  @override
  Future<List<TableInfo>> listTables() async {
    final res = await _activeConn.execute(
      '''
      SELECT table_schema, table_name
      FROM information_schema.tables
      WHERE table_type = 'BASE TABLE'
        AND table_schema = DATABASE()
      ORDER BY table_name
      ''',
    );
    return res.rows.map((row) {
      final map = row.assoc();
      return TableInfo(
        schema: map['table_schema'] ?? map['TABLE_SCHEMA'] ?? config.database,
        name: map['table_name'] ?? map['TABLE_NAME'] ?? '',
      );
    }).toList();
  }

  @override
  Future<List<ColumnInfo>> describeTable(TableInfo table) async {
    final schema = table.schema.isEmpty ? config.database : table.schema;
    final res = await _activeConn.execute(
      '''
      SELECT
        COLUMN_NAME,
        COLUMN_TYPE,
        IS_NULLABLE,
        COLUMN_DEFAULT,
        COLUMN_KEY
      FROM information_schema.columns
      WHERE table_schema = :schema
        AND table_name = :table
      ORDER BY ORDINAL_POSITION
      ''',
      {'schema': schema, 'table': table.name},
    );

    return res.rows.map((row) {
      final map = row.assoc();
      final colName = map['COLUMN_NAME'] ?? map['column_name'] ?? '';
      final dataType = map['COLUMN_TYPE'] ?? map['column_type'] ?? '';
      final nullable = (map['IS_NULLABLE'] ?? map['is_nullable'] ?? '') == 'YES';
      final defVal = map['COLUMN_DEFAULT'] ?? map['column_default'];
      final colKey = map['COLUMN_KEY'] ?? map['column_key'] ?? '';

      return ColumnInfo(
        name: colName,
        dataType: dataType,
        isNullable: nullable,
        isPrimaryKey: colKey == 'PRI',
        defaultValue: defVal,
      );
    }).toList();
  }

  @override
  Future<List<ForeignKeyInfo>> listForeignKeys() async {
    final res = await _activeConn.execute('''
      SELECT
        CONSTRAINT_NAME,
        TABLE_SCHEMA,
        TABLE_NAME,
        COLUMN_NAME,
        REFERENCED_TABLE_SCHEMA,
        REFERENCED_TABLE_NAME,
        REFERENCED_COLUMN_NAME
      FROM information_schema.KEY_COLUMN_USAGE
      WHERE TABLE_SCHEMA = DATABASE()
        AND REFERENCED_TABLE_NAME IS NOT NULL
      ORDER BY TABLE_NAME, COLUMN_NAME
    ''');

    return res.rows.map((row) {
      final assoc = row.assoc();
      return ForeignKeyInfo(
        constraintName: assoc['CONSTRAINT_NAME'] ?? '',
        fromSchema: assoc['TABLE_SCHEMA'] ?? '',
        fromTable: assoc['TABLE_NAME'] ?? '',
        fromColumn: assoc['COLUMN_NAME'] ?? '',
        toSchema: assoc['REFERENCED_TABLE_SCHEMA'] ?? '',
        toTable: assoc['REFERENCED_TABLE_NAME'] ?? '',
        toColumn: assoc['REFERENCED_COLUMN_NAME'] ?? '',
      );
    }).toList();
  }

  @override
  Future<QueryResult> readTable(
    TableInfo table, {
    int limit = 100,
    int offset = 0,
    String? orderBy,
    bool ascending = true,
  }) async {
    final orderClause = (orderBy != null && orderBy.isNotEmpty)
        ? ' ORDER BY ${_quoteIdent(orderBy)} ${ascending ? 'ASC' : 'DESC'}'
        : '';
    final sql =
        'SELECT * FROM ${_qualifiedTable(table)}$orderClause LIMIT $limit OFFSET $offset';
    return executeQuery(sql);
  }

  @override
  Future<int> insertRow(TableInfo table, Map<String, dynamic> values) async {
    if (values.isEmpty) {
      final res = await _activeConn.execute(
        'INSERT INTO ${_qualifiedTable(table)} () VALUES ()',
      );
      return res.affectedRows.toInt();
    }

    final cols = values.keys.toList();
    final quotedCols = cols.map(_quoteIdent).join(', ');
    final placeholders = List.generate(cols.length, (i) => ':p$i').join(', ');
    final params = <String, dynamic>{
      for (var i = 0; i < cols.length; i++) 'p$i': values[cols[i]],
    };

    final res = await _activeConn.execute(
      'INSERT INTO ${_qualifiedTable(table)} ($quotedCols) VALUES ($placeholders)',
      params,
    );
    return res.affectedRows.toInt();
  }

  @override
  Future<int> updateRow(
    TableInfo table,
    Map<String, dynamic> values,
    Map<String, dynamic> primaryKeys,
  ) async {
    if (values.isEmpty || primaryKeys.isEmpty) {
      throw ArgumentError('Values and primary keys must not be empty');
    }

    final params = <String, dynamic>{};
    var idx = 0;

    final setClauses = <String>[];
    for (final entry in values.entries) {
      final key = 'p$idx';
      idx++;
      params[key] = entry.value;
      setClauses.add('${_quoteIdent(entry.key)} = :$key');
    }

    final whereClauses = <String>[];
    for (final entry in primaryKeys.entries) {
      if (entry.value == null) {
        whereClauses.add('${_quoteIdent(entry.key)} IS NULL');
      } else {
        final key = 'p$idx';
        idx++;
        params[key] = entry.value;
        whereClauses.add('${_quoteIdent(entry.key)} = :$key');
      }
    }

    final sql =
        'UPDATE ${_qualifiedTable(table)} SET ${setClauses.join(', ')} WHERE ${whereClauses.join(' AND ')}';
    final res = await _activeConn.execute(sql, params);
    return res.affectedRows.toInt();
  }

  @override
  Future<int> deleteRow(
    TableInfo table,
    Map<String, dynamic> primaryKeys,
  ) async {
    if (primaryKeys.isEmpty) {
      throw ArgumentError('Primary keys must not be empty');
    }

    final params = <String, dynamic>{};
    var idx = 0;
    final whereClauses = <String>[];
    for (final entry in primaryKeys.entries) {
      if (entry.value == null) {
        whereClauses.add('${_quoteIdent(entry.key)} IS NULL');
      } else {
        final key = 'p$idx';
        idx++;
        params[key] = entry.value;
        whereClauses.add('${_quoteIdent(entry.key)} = :$key');
      }
    }

    final sql =
        'DELETE FROM ${_qualifiedTable(table)} WHERE ${whereClauses.join(' AND ')}';
    final res = await _activeConn.execute(sql, params);
    return res.affectedRows.toInt();
  }

  @override
  Future<QueryResult> executeQuery(String sql) async {
    final sw = Stopwatch()..start();
    final res = await _activeConn.execute(sql);
    sw.stop();

    final columns = res.cols.map((c) => c.name).toList();
    final rows = res.rows.map((row) {
      final map = <String, dynamic>{};
      final assoc = row.typedAssoc();
      for (final col in columns) {
        map[col] = assoc[col];
      }
      return map;
    }).toList();

    return QueryResult(
      columns: columns,
      rows: rows,
      affectedRows: res.affectedRows.toInt(),
      executionMs: sw.elapsedMilliseconds,
    );
  }
}
