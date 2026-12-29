import '../../models/db_types.dart';
import 'mysql_db_client.dart';
import 'postgres_db_client.dart';

/// Unified database client abstraction for PostgreSQL and MySQL.
abstract class DbClient {
  DbConnectionConfig get config;

  Future<void> connect();
  Future<void> close();

  Future<List<TableInfo>> listTables();
  Future<List<ColumnInfo>> describeTable(TableInfo table);
  Future<List<ForeignKeyInfo>> listForeignKeys();

  Future<QueryResult> readTable(
    TableInfo table, {
    int limit = 100,
    int offset = 0,
    String? orderBy,
    bool ascending = true,
  });

  Future<int> insertRow(TableInfo table, Map<String, dynamic> values);

  Future<int> updateRow(
    TableInfo table,
    Map<String, dynamic> values,
    Map<String, dynamic> primaryKeys,
  );

  Future<int> deleteRow(
    TableInfo table,
    Map<String, dynamic> primaryKeys,
  );

  Future<QueryResult> executeQuery(String sql);

  static DbClient create(DbConnectionConfig config) {
    return switch (config.engine) {
      DbEngine.postgres => PostgresDbClient(config),
      DbEngine.mysql => MysqlDbClient(config),
    };
  }
}
