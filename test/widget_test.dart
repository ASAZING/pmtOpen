import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpsg/l10n/app_strings.dart';
import 'package:openpsg/main.dart';
import 'package:openpsg/models/db_types.dart';
import 'package:openpsg/services/db/db_client.dart';
import 'package:openpsg/services/teleport/teleport_bridge.dart';
import 'package:openpsg/state/app_state.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTeleportBridge implements TeleportBridge {
  TeleportSession? _session;
  bool tunnelStopped = false;

  @override
  Future<TeleportSession?> getStatus() async => _session;

  @override
  Future<TeleportSession> login({
    required String proxy,
    required String username,
    required String password,
    required String otpCode,
  }) async {
    _session = TeleportSession(
      proxy: proxy,
      username: username,
      cluster: proxy,
      active: true,
    );
    return _session!;
  }

  @override
  Future<List<TeleportDatabase>> listDatabases() async => const [
        TeleportDatabase(
          name: 'prod-pg',
          protocol: 'postgres',
          uri: 'postgres.internal:5432',
          users: ['app_user'],
          names: ['app_db'],
        ),
      ];

  @override
  Future<TeleportTunnel> startTunnel({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  }) async {
    return TeleportTunnel(
      dbName: database.name,
      dbUser: dbUser,
      database: dbName,
      localPort: 54321,
      protocol: database.protocol,
    );
  }

  @override
  Future<TeleportTunnel> startSshTunnel({
    required String sshUser,
    required String sshNode,
    required String remoteHost,
    required int remotePort,
    required DbEngine engine,
    required String dbUser,
    required String dbName,
  }) async {
    return TeleportTunnel(
      dbName: '$sshUser@$sshNode',
      dbUser: dbUser,
      database: dbName,
      localPort: 54322,
      protocol: engine.name,
    );
  }

  @override
  Future<void> stopTunnel(int localPort) async {
    tunnelStopped = true;
  }

  @override
  Future<void> stopAllTunnels() async {
    tunnelStopped = true;
  }

  @override
  Future<void> logout() async {
    _session = null;
  }
}

class _FakeDbClient implements DbClient {
  @override
  final DbConnectionConfig config;
  final List<Map<String, dynamic>> rows = [
    {'id': 1, 'name': 'Alice'},
  ];

  _FakeDbClient(this.config);

  @override
  Future<void> connect() async {}

  @override
  Future<void> close() async {}

  @override
  Future<List<TableInfo>> listTables() async =>
      const [TableInfo(schema: 'public', name: 'users')];

  @override
  Future<List<ColumnInfo>> describeTable(TableInfo table) async => const [
        ColumnInfo(
          name: 'id',
          dataType: 'integer',
          isNullable: false,
          isPrimaryKey: true,
        ),
        ColumnInfo(
          name: 'name',
          dataType: 'text',
          isNullable: false,
          isPrimaryKey: false,
        ),
      ];

  @override
  Future<QueryResult> readTable(
    TableInfo table, {
    int limit = 100,
    int offset = 0,
    String? orderBy,
    bool ascending = true,
  }) async {
    return QueryResult(columns: const ['id', 'name'], rows: List.from(rows));
  }

  @override
  Future<int> insertRow(TableInfo table, Map<String, dynamic> values) async {
    rows.add(values);
    return 1;
  }

  @override
  Future<int> updateRow(
    TableInfo table,
    Map<String, dynamic> values,
    Map<String, dynamic> primaryKeys,
  ) async {
    final idx = rows.indexWhere((r) => r['id'] == primaryKeys['id']);
    if (idx != -1) {
      rows[idx] = {...rows[idx], ...values};
      return 1;
    }
    return 0;
  }

  @override
  Future<QueryResult> executeQuery(String sql) async =>
      QueryResult(columns: const ['id', 'name'], rows: List.from(rows));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('TeleportDatabase parses postgres and mysql protocols', () {
    final pg = TeleportDatabase.fromJson({
      'metadata': {'name': 'pg-main'},
      'spec': {'protocol': 'postgres', 'uri': 'pg:5432'},
    });
    final my = TeleportDatabase.fromJson({
      'metadata': {'name': 'my-main'},
      'spec': {'protocol': 'mysql', 'uri': 'my:3306'},
    });

    expect(pg.engine, DbEngine.postgres);
    expect(my.engine, DbEngine.mysql);
  });

  test('AppState connects via Teleport tunnel and performs read/insert/update',
      () async {
    final bridge = _FakeTeleportBridge();
    late _FakeDbClient fakeDb;

    final state = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) {
        fakeDb = _FakeDbClient(cfg);
        return fakeDb;
      },
    );

    await state.loginTeleport(
      proxy: 'ssh.asazing.com',
      username: 'tester',
      password: 'secret',
      otpCode: '123456',
    );
    expect(state.session?.active, isTrue);
    expect(state.teleportDatabases.length, 1);

    await state.connectViaTeleport(
      database: state.teleportDatabases.first,
      dbUser: 'app_user',
      dbName: 'app_db',
    );
    expect(state.isConnectedToDb, isTrue);
    expect(state.activeTunnel?.localPort, 54321);
    expect(fakeDb.config.host, '127.0.0.1');
    expect(fakeDb.config.port, 54321);
    expect(state.tableData?.rows.length, 1);

    await state.insertRow({'id': 2, 'name': 'Bob'});
    expect(state.tableData?.rows.length, 2);

    await state.updateRow({'name': 'Bobby'}, {'id': 2});
    expect(state.tableData?.rows.last['name'], 'Bobby');

    await state.disconnectDb();
    expect(state.isConnectedToDb, isFalse);
    expect(bridge.tunnelStopped, isTrue);
  });

  testWidgets('PmtOpenApp renders Teleport login screen', (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );

    expect(find.text('pmtOpen'), findsOneWidget);
    expect(find.text('Teleport (--tunnel)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Proxy (--proxy)'), findsOneWidget);
    expect(find.text('Iniciar sesión en Teleport'), findsOneWidget);
  });

  test('AppState connectDemo loads mock tables and supports insert/update',
      () async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.connectDemo();
    expect(state.isConnectedToDb, isTrue);
    expect(state.tables.length, 3);
    expect(state.tableData?.rows.length, 5);

    await state.insertRow({
      'id': 99,
      'name': 'Test User',
      'email': 'test@example.com',
      'role': 'viewer',
      'active': true,
    });
    expect(state.tableData?.rows.length, 6);

    await state.updateRow({'name': 'Updated User'}, {'id': 99});
    expect(state.tableData?.rows.last['name'], 'Updated User');
  });

  testWidgets('Language toggle switches UI between Spanish and English',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );

    expect(find.text('Iniciar sesión en Teleport'), findsOneWidget);
    await tester.tap(find.text('ES'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Teleport'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);
  });
}
