import '../../models/db_types.dart';
import 'db_client.dart';

/// In-memory demo [DbClient] with sample tables for UI/UX preview and testing.
class MockDbClient implements DbClient {
  @override
  final DbConnectionConfig config;

  MockDbClient([DbConnectionConfig? config])
      : config = config ??
            const DbConnectionConfig(
              engine: DbEngine.postgres,
              host: 'demo.local',
              port: 5432,
              database: 'demo_db',
              username: 'demo_user',
            );

  final Map<String, List<ColumnInfo>> _schemas = {
    'public.users': const [
      ColumnInfo(name: 'id', dataType: 'integer', isNullable: false, isPrimaryKey: true),
      ColumnInfo(name: 'name', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'email', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'role', dataType: 'varchar', isNullable: false, isPrimaryKey: false, defaultValue: 'viewer'),
      ColumnInfo(name: 'active', dataType: 'boolean', isNullable: false, isPrimaryKey: false, defaultValue: 'true'),
      ColumnInfo(name: 'notes', dataType: 'text', isNullable: true, isPrimaryKey: false),
    ],
    'public.orders': const [
      ColumnInfo(name: 'order_id', dataType: 'integer', isNullable: false, isPrimaryKey: true),
      ColumnInfo(name: 'customer', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'total_usd', dataType: 'numeric', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'status', dataType: 'varchar', isNullable: false, isPrimaryKey: false, defaultValue: 'pending'),
      ColumnInfo(name: 'created_at', dataType: 'timestamp', isNullable: false, isPrimaryKey: false),
    ],
    'public.products': const [
      ColumnInfo(name: 'sku', dataType: 'varchar', isNullable: false, isPrimaryKey: true),
      ColumnInfo(name: 'title', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'stock', dataType: 'integer', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'price', dataType: 'numeric', isNullable: false, isPrimaryKey: false),
    ],
    'public.audits': const [
      ColumnInfo(name: 'id', dataType: 'uuid', isNullable: false, isPrimaryKey: true),
      ColumnInfo(name: 'action', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'entity', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'entity_id', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'actor', dataType: 'varchar', isNullable: false, isPrimaryKey: false),
      ColumnInfo(name: 'metadata', dataType: 'jsonb', isNullable: true, isPrimaryKey: false),
      ColumnInfo(name: 'created_at', dataType: 'timestamp', isNullable: false, isPrimaryKey: false),
    ],
  };

  final Map<String, List<Map<String, dynamic>>> _data = {
    'public.users': [
      {'id': 1, 'name': 'Ana Gómez', 'email': 'ana@example.com', 'role': 'admin', 'active': true, 'notes': 'Acceso completo'},
      {'id': 2, 'name': 'Carlos Ruiz', 'email': 'carlos@example.com', 'role': 'developer', 'active': true, 'notes': null},
      {'id': 3, 'name': 'María Torres', 'email': 'maria@example.com', 'role': 'analyst', 'active': false, 'notes': 'Cuenta pausada'},
      {'id': 4, 'name': 'Luis Pérez', 'email': 'luis@example.com', 'role': 'developer', 'active': true, 'notes': 'Equipo móvil'},
      {'id': 5, 'name': 'Sofía Díaz', 'email': 'sofia@example.com', 'role': 'viewer', 'active': true, 'notes': null},
    ],
    'public.orders': [
      {'order_id': 1001, 'customer': 'Ana Gómez', 'total_usd': 149.90, 'status': 'paid', 'created_at': '2026-12-28 10:15:00'},
      {'order_id': 1002, 'customer': 'Luis Pérez', 'total_usd': 89.00, 'status': 'pending', 'created_at': '2026-12-28 12:40:00'},
      {'order_id': 1003, 'customer': 'Sofía Díaz', 'total_usd': 320.50, 'status': 'shipped', 'created_at': '2026-12-28 15:05:00'},
    ],
    'public.products': [
      {'sku': 'PRD-001', 'title': 'Router Fibra Wi-Fi 6', 'stock': 24, 'price': 79.99},
      {'sku': 'PRD-002', 'title': 'ONT GPON Dual Band', 'stock': 52, 'price': 45.00},
      {'sku': 'PRD-003', 'title': 'Switch PoE 8 Puertos', 'stock': 9, 'price': 115.50},
    ],
    'public.audits': [
      {
        'id': '9f1c2b8a-4e21-4c9a-9b10-0a84ff110001',
        'action': 'CREATE',
        'entity': 'User',
        'entity_id': 'usr_8412',
        'actor': 'ana.gomez@example.com',
        'metadata': '{"ip":"10.24.8.14","role":"admin","source":"sso"}',
        'created_at': '2026-12-29 14:22:11',
      },
      {
        'id': '7d4e1a03-9b12-4f08-8c22-1c2c2e220002',
        'action': 'UPDATE',
        'entity': 'Office',
        'entity_id': 'off_019',
        'actor': 'carlos.ruiz@example.com',
        'metadata': '{"ip":"10.24.8.32","changed":["timezone","quota"],"prev_quota":50,"new_quota":120}',
        'created_at': '2026-12-29 14:35:40',
      },
      {
        'id': '3b8a9c55-2d40-4a11-b719-ef4444330003',
        'action': 'DELETE',
        'entity': 'Shipment',
        'entity_id': 'shp_5091',
        'actor': 'luis.perez@example.com',
        'metadata': '{"ip":"10.24.9.105","reason":"duplicate_manifest","carrier":"DHL"}',
        'created_at': '2026-12-29 15:01:08',
      },
      {
        'id': '5c2d7e90-6f33-4b88-a104-22c55e440004',
        'action': 'CREATE',
        'entity': 'Shipment',
        'entity_id': 'shp_5092',
        'actor': 'sofia.diaz@example.com',
        'metadata': '{"ip":"10.24.9.88","warehouse":"BOG-01","packages":4}',
        'created_at': '2026-12-29 15:18:52',
      },
      {
        'id': '1a6f8d12-0c77-4e55-9d31-f59e0b550005',
        'action': 'UPDATE',
        'entity': 'User',
        'entity_id': 'usr_8415',
        'actor': 'ana.gomez@example.com',
        'metadata': '{"ip":"10.24.8.14","mfa_enabled":true}',
        'created_at': '2026-12-29 15:44:19',
      },
    ],
  };

  @override
  Future<void> connect() async {}

  @override
  Future<void> close() async {}

  @override
  Future<List<TableInfo>> listTables() async => const [
        TableInfo(schema: 'public', name: 'users'),
        TableInfo(schema: 'public', name: 'orders'),
        TableInfo(schema: 'public', name: 'products'),
        TableInfo(schema: 'public', name: 'audits'),
      ];

  @override
  Future<List<ColumnInfo>> describeTable(TableInfo table) async =>
      _schemas[table.qualifiedName] ?? const [];

  @override
  Future<List<ForeignKeyInfo>> listForeignKeys() async {
    return const [
      ForeignKeyInfo(
        constraintName: 'fk_orders_user_id',
        fromSchema: 'public',
        fromTable: 'orders',
        fromColumn: 'user_id',
        toSchema: 'public',
        toTable: 'users',
        toColumn: 'id',
      ),
    ];
  }

  @override
  Future<QueryResult> readTable(
    TableInfo table, {
    int limit = 100,
    int offset = 0,
    String? orderBy,
    bool ascending = true,
  }) async {
    final cols = (_schemas[table.qualifiedName] ?? const []).map((c) => c.name).toList();
    final rows = List<Map<String, dynamic>>.from(
      (_data[table.qualifiedName] ?? const []).map((r) => Map<String, dynamic>.from(r)),
    );

    if (orderBy != null && orderBy.isNotEmpty) {
      rows.sort((a, b) {
        final va = a[orderBy];
        final vb = b[orderBy];
        if (va == null && vb == null) return 0;
        if (va == null) return ascending ? -1 : 1;
        if (vb == null) return ascending ? 1 : -1;
        final cmp = va.toString().compareTo(vb.toString());
        return ascending ? cmp : -cmp;
      });
    }

    final paged = rows.skip(offset).take(limit).toList();
    return QueryResult(columns: cols, rows: paged, executionMs: 4);
  }

  @override
  Future<int> insertRow(TableInfo table, Map<String, dynamic> values) async {
    final list = _data.putIfAbsent(table.qualifiedName, () => []);
    final row = Map<String, dynamic>.from(values);
    final cols = _schemas[table.qualifiedName] ?? const [];
    for (final col in cols) {
      if (!row.containsKey(col.name)) {
        if (col.isPrimaryKey && col.dataType.contains('int')) {
          final maxId = list.fold<int>(
            0,
            (prev, r) => (r[col.name] is int && (r[col.name] as int) > prev)
                ? r[col.name] as int
                : prev,
          );
          row[col.name] = maxId + 1;
        } else {
          row[col.name] = col.defaultValue;
        }
      }
    }
    list.add(row);
    return 1;
  }

  @override
  Future<int> updateRow(
    TableInfo table,
    Map<String, dynamic> values,
    Map<String, dynamic> primaryKeys,
  ) async {
    final list = _data[table.qualifiedName] ?? [];
    for (var i = 0; i < list.length; i++) {
      final matches = primaryKeys.entries.every((pk) => list[i][pk.key] == pk.value);
      if (matches) {
        list[i] = {...list[i], ...values};
        return 1;
      }
    }
    return 0;
  }

  @override
  Future<int> deleteRow(
    TableInfo table,
    Map<String, dynamic> primaryKeys,
  ) async {
    final list = _data[table.qualifiedName] ?? [];
    final before = list.length;
    list.removeWhere(
      (row) => primaryKeys.entries.every((pk) => row[pk.key] == pk.value),
    );
    return before - list.length;
  }

  @override
  Future<QueryResult> executeQuery(String sql) async {
    final lower = sql.toLowerCase();
    for (final key in _data.keys) {
      final tableName = key.split('.').last;
      if (lower.contains(tableName)) {
        final cols = (_schemas[key] ?? const []).map((c) => c.name).toList();
        return QueryResult(
          columns: cols,
          rows: List<Map<String, dynamic>>.from(_data[key] ?? const []),
          executionMs: 6,
        );
      }
    }
    return const QueryResult(
      columns: ['info'],
      rows: [
        {'info': 'Modo Demo: usa SELECT sobre users, orders o products.'},
      ],
      executionMs: 2,
    );
  }
}
