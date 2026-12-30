import 'package:postgres/postgres.dart' as pg;

import '../../models/db_types.dart';
import 'db_client.dart';

/// PostgreSQL implementation of [DbClient] using the pure-Dart `postgres` driver.
class PostgresDbClient implements DbClient {
  @override
  final DbConnectionConfig config;
  pg.Connection? _conn;

  PostgresDbClient(this.config);

  pg.Connection get _activeConn {
    final c = _conn;
    if (c == null || !c.isOpen) {
      throw StateError('PostgreSQL connection is not open');
    }
    return c;
  }

  String _quoteIdent(String ident) => '"${ident.replaceAll('"', '""')}"';

  String _qualifiedTable(TableInfo table) => table.schema.isEmpty
      ? _quoteIdent(table.name)
      : '${_quoteIdent(table.schema)}.${_quoteIdent(table.name)}';

  @override
  Future<void> connect() async {
    _conn = await pg.Connection.open(
      pg.Endpoint(
        host: config.host,
        port: config.port,
        database: config.database,
        username: config.username,
        password: config.password.isEmpty ? null : config.password,
      ),
      settings: pg.ConnectionSettings(
        sslMode: switch (config.effectiveSslMode) {
          DbSslMode.disable => pg.SslMode.disable,
          DbSslMode.require => pg.SslMode.require,
          DbSslMode.verifyFull => pg.SslMode.verifyFull,
        },
        connectTimeout: const Duration(seconds: 15),
        queryTimeout: const Duration(seconds: 30),
      ),
    );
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
        AND table_schema NOT IN ('pg_catalog', 'information_schema')
      ORDER BY table_schema, table_name
      ''',
    );
    return res
        .map(
          (row) => TableInfo(
            schema: row[0]?.toString() ?? 'public',
            name: row[1]?.toString() ?? '',
          ),
        )
        .toList();
  }

  @override
  Future<List<ColumnInfo>> describeTable(TableInfo table) async {
    final schema = table.schema.isEmpty ? 'public' : table.schema;
    final res = await _activeConn.execute(
      pg.Sql.named('''
        SELECT
          c.column_name,
          c.data_type,
          c.is_nullable = 'YES' AS is_nullable,
          c.column_default,
          EXISTS (
            SELECT 1
            FROM information_schema.table_constraints tc
            JOIN information_schema.key_column_usage kcu
              ON tc.constraint_name = kcu.constraint_name
             AND tc.table_schema = kcu.table_schema
            WHERE tc.constraint_type = 'PRIMARY KEY'
              AND tc.table_schema = c.table_schema
              AND tc.table_name = c.table_name
              AND kcu.column_name = c.column_name
          ) AS is_primary_key
        FROM information_schema.columns c
        WHERE c.table_schema = @schema
          AND c.table_name = @table
        ORDER BY c.ordinal_position
      '''),
      parameters: {'schema': schema, 'table': table.name},
    );

    return res
        .map(
          (row) => ColumnInfo(
            name: row[0].toString(),
            dataType: row[1].toString(),
            isNullable: row[2] == true,
            defaultValue: row[3]?.toString(),
            isPrimaryKey: row[4] == true,
          ),
        )
        .toList();
  }

  @override
  Future<List<ForeignKeyInfo>> listForeignKeys() async {
    final res = await _activeConn.execute('''
      SELECT
        tc.constraint_name,
        tc.table_schema AS from_schema,
        tc.table_name AS from_table,
        kcu.column_name AS from_column,
        ccu.table_schema AS to_schema,
        ccu.table_name AS to_table,
        ccu.column_name AS to_column
      FROM information_schema.table_constraints AS tc
      JOIN information_schema.key_column_usage AS kcu
        ON tc.constraint_name = kcu.constraint_name
        AND tc.table_schema = kcu.table_schema
      JOIN information_schema.constraint_column_usage AS ccu
        ON ccu.constraint_name = tc.constraint_name
        AND ccu.table_schema = tc.table_schema
      WHERE tc.constraint_type = 'FOREIGN KEY'
        AND tc.table_schema NOT IN ('pg_catalog', 'information_schema')
      ORDER BY tc.table_schema, tc.table_name, kcu.column_name
    ''');

    return res
        .map(
          (row) => ForeignKeyInfo(
            constraintName: row[0]?.toString() ?? '',
            fromSchema: row[1]?.toString() ?? '',
            fromTable: row[2]?.toString() ?? '',
            fromColumn: row[3]?.toString() ?? '',
            toSchema: row[4]?.toString() ?? '',
            toTable: row[5]?.toString() ?? '',
            toColumn: row[6]?.toString() ?? '',
          ),
        )
        .toList();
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
        'INSERT INTO ${_qualifiedTable(table)} DEFAULT VALUES',
      );
      return res.affectedRows;
    }

    final cols = values.keys.toList();
    final quotedCols = cols.map(_quoteIdent).join(', ');
    final placeholders =
        List.generate(cols.length, (i) => '@p$i').join(', ');
    final params = <String, dynamic>{
      for (var i = 0; i < cols.length; i++) 'p$i': values[cols[i]],
    };

    final res = await _activeConn.execute(
      pg.Sql.named(
        'INSERT INTO ${_qualifiedTable(table)} ($quotedCols) VALUES ($placeholders)',
      ),
      parameters: params,
    );
    return res.affectedRows;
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
      setClauses.add('${_quoteIdent(entry.key)} = @$key');
    }

    final whereClauses = <String>[];
    for (final entry in primaryKeys.entries) {
      if (entry.value == null) {
        whereClauses.add('${_quoteIdent(entry.key)} IS NULL');
      } else {
        final key = 'p$idx';
        idx++;
        params[key] = entry.value;
        whereClauses.add('${_quoteIdent(entry.key)} = @$key');
      }
    }

    final sql =
        'UPDATE ${_qualifiedTable(table)} SET ${setClauses.join(', ')} WHERE ${whereClauses.join(' AND ')}';
    final res = await _activeConn.execute(pg.Sql.named(sql), parameters: params);
    return res.affectedRows;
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
        whereClauses.add('${_quoteIdent(entry.key)} = @$key');
      }
    }

    final sql =
        'DELETE FROM ${_qualifiedTable(table)} WHERE ${whereClauses.join(' AND ')}';
    final res = await _activeConn.execute(pg.Sql.named(sql), parameters: params);
    return res.affectedRows;
  }

  @override
  Future<QueryResult> executeQuery(String sql) async {
    final sw = Stopwatch()..start();
    final res = await _activeConn.execute(sql);
    sw.stop();

    final columns = res.schema.columns
        .asMap()
        .entries
        .map((e) => e.value.columnName ?? 'col_${e.key}')
        .toList();

    final rows = res.map((row) {
      final map = <String, dynamic>{};
      for (var i = 0; i < columns.length; i++) {
        map[columns[i]] = row[i];
      }
      return map;
    }).toList();

    return QueryResult(
      columns: columns,
      rows: rows,
      affectedRows: res.affectedRows,
      executionMs: sw.elapsedMilliseconds,
    );
  }
}
