import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openpsg/l10n/app_strings.dart';
import 'package:openpsg/main.dart';
import 'package:openpsg/models/db_types.dart';
import 'package:openpsg/services/db/db_client.dart';
import 'package:openpsg/services/security/secret_store.dart';
import 'package:openpsg/services/sql/query_result_exporter.dart';
import 'package:openpsg/services/sql/sql_autocomplete.dart';
import 'package:openpsg/services/sql/sql_formatter.dart';
import 'package:openpsg/services/teleport/teleport_bridge.dart';
import 'package:openpsg/state/app_state.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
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
  Future<List<ForeignKeyInfo>> listForeignKeys() async => const [];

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
  Future<int> deleteRow(
    TableInfo table,
    Map<String, dynamic> primaryKeys,
  ) async {
    final before = rows.length;
    rows.removeWhere((r) => r['id'] == primaryKeys['id']);
    return before - rows.length;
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

    expect(find.text('PMTOpen'), findsOneWidget);
    expect(find.text('Teleport (--tunnel)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Proxy (--proxy)'), findsOneWidget);
    expect(find.text('Iniciar sesión en Teleport'), findsOneWidget);
  });

  test('AppState connectDemo loads mock tables and supports insert/update',
      () async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.connectDemo();
    expect(state.isConnectedToDb, isTrue);
    expect(state.tables.length, 4);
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

  test('AppState saves, persists, connects, and deletes SavedConnection',
      () async {
    final bridge = _FakeTeleportBridge();
    final state = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) => _FakeDbClient(cfg),
    );

    const conn = SavedConnection(
      id: 'conn-1',
      name: 'Local Test DB',
      type: SavedConnectionType.direct,
      engine: DbEngine.postgres,
      host: '127.0.0.1',
      port: 5432,
      database: 'app_db',
      username: 'tester',
    );

    await state.saveConnection(conn);
    expect(state.savedConnections.length, 1);

    // Reload into a fresh AppState to verify SharedPreferences persistence.
    final reloaded = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) => _FakeDbClient(cfg),
    );
    await reloaded.init();
    expect(reloaded.savedConnections.length, 1);
    expect(reloaded.savedConnections.first.name, 'Local Test DB');

    await reloaded.connectSaved(reloaded.savedConnections.first);
    expect(reloaded.isConnectedToDb, isTrue);
    expect(reloaded.activeDbConfig?.database, 'app_db');

    await reloaded.deleteSavedConnection('conn-1');
    expect(reloaded.savedConnections, isEmpty);
  });

  test('AppState reconnect re-establishes connection and preserves table',
      () async {
    final bridge = _FakeTeleportBridge();
    var connectCount = 0;

    final state = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) {
        connectCount++;
        return _FakeDbClient(cfg);
      },
    );

    await state.connectDirect(
      const DbConnectionConfig(
        engine: DbEngine.postgres,
        host: '127.0.0.1',
        port: 5432,
        database: 'app_db',
        username: 'tester',
      ),
    );
    expect(connectCount, 1);
    expect(state.canReconnect, isTrue);
    expect(state.selectedTable?.name, 'users');

    await state.reconnect();
    expect(connectCount, 2);
    expect(state.isConnectedToDb, isTrue);
    expect(state.selectedTable?.name, 'users');
  });

  test('SqlAutocomplete suggests tables, columns, functions, and aliases', () {
    const tables = [
      TableInfo(schema: 'public', name: 'users'),
      TableInfo(schema: 'public', name: 'orders'),
    ];
    const columnsByTable = {
      'public.users': [
        ColumnInfo(
          name: 'id',
          dataType: 'integer',
          isNullable: false,
          isPrimaryKey: true,
        ),
        ColumnInfo(
          name: 'email',
          dataType: 'text',
          isNullable: false,
          isPrimaryKey: false,
        ),
      ],
    };

    // After FROM, tables should be suggested first.
    final fromSuggestions = SqlAutocomplete.suggest(
      sql: 'SELECT * FROM ',
      cursorOffset: 14,
      tables: tables,
      columnsByTable: columnsByTable,
    );
    expect(
      fromSuggestions.any(
        (s) => s.kind == SqlSuggestionKind.table && s.label == 'public.users',
      ),
      isTrue,
    );

    // Alias dot completion: `u.em` -> `u.email`.
    final dotSql = 'SELECT u.em FROM public.users u';
    final dotSuggestions = SqlAutocomplete.suggest(
      sql: dotSql,
      cursorOffset: 11,
      tables: tables,
      columnsByTable: columnsByTable,
    );
    expect(dotSuggestions.length, 1);
    expect(dotSuggestions.first.label, 'email');

    final applied = SqlAutocomplete.applySuggestion(
      dotSql,
      11,
      dotSuggestions.first,
    );
    expect(applied.text, 'SELECT u.email FROM public.users u');

    // Function completion: `cou` -> `COUNT(*)`, `COUNT()`.
    final fnSuggestions = SqlAutocomplete.suggest(
      sql: 'SELECT cou',
      cursorOffset: 10,
      tables: tables,
      columnsByTable: columnsByTable,
    );
    expect(
      fnSuggestions.any(
        (s) => s.kind == SqlSuggestionKind.function && s.label == 'COUNT(*)',
      ),
      isTrue,
    );
  });

  testWidgets('ExplorerScreen shows Reconnect button and SQL suggestions',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await state.connectDemo();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Reconnect button is present in ExplorerScreen AppBar.
    expect(find.byIcon(PhosphorIconsRegular.arrowsClockwise), findsOneWidget);

    // Switch to SQL tab and verify multiline editor and embedded IDE popup.
    await tester.tap(find.text('SQL'));
    await tester.pumpAndSettle();

    expect(find.text('Editor SQL'), findsOneWidget);

    // Focus the SQL editor and type a prefix to trigger the embedded popup.
    final sqlField = find.byType(TextField);
    await tester.tap(sqlField);
    await tester.enterText(sqlField, 'SELECT * FROM ');
    await tester.pumpAndSettle();

    // Embedded IDE popup shows table suggestions inside the editor.
    expect(find.text('public.users'), findsOneWidget);

    // Clicking a suggestion applies it into the SQL editor.
    await tester.tap(find.text('public.users'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(sqlField).controller?.text,
      'SELECT * FROM public.users ',
    );

    // Typing another prefix and pressing Enter accepts the highlighted suggestion.
    await tester.enterText(sqlField, 'SELECT * FROM ord');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(sqlField).controller?.text,
      'SELECT * FROM public.orders ',
    );
  });

  testWidgets('ConnectScreen opens SavedConnectionsSheet from AppBar button',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await state.saveConnection(
      const SavedConnection(
        id: 'c1',
        name: 'Mi Postgres',
        type: SavedConnectionType.direct,
        engine: DbEngine.postgres,
        host: '127.0.0.1',
        port: 5432,
        database: 'mydb',
        username: 'user',
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Guardadas (1)'), findsOneWidget);
    await tester.tap(find.text('Guardadas (1)'));
    await tester.pumpAndSettle();

    expect(find.text('Mi Postgres'), findsOneWidget);
  });

  test('AppState deleteRow and SQL history/favorites persistence work',
      () async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.connectDemo();
    expect(state.tableData?.rows.length, 5);

    final affected = await state.deleteRow({'id': 1});
    expect(affected, 1);
    expect(state.tableData?.rows.length, 4);

    await state.executeSql('SELECT * FROM users LIMIT 10;');
    await state.toggleSqlFavorite('SELECT * FROM users LIMIT 10;');
    expect(state.sqlHistory.length, 1);
    expect(state.sqlHistory.first.isFavorite, isTrue);

    final reloaded = AppState(teleportBridge: _FakeTeleportBridge());
    await reloaded.init();
    expect(reloaded.sqlHistory.length, 1);
    expect(reloaded.sqlHistory.first.isFavorite, isTrue);
  });

  test('SqlFormatter, SqlSafetyChecker, and QueryResultExporter work', () {
    final formatted = SqlFormatter.format(
      "select id, name from users where name = 'Alice' and active = true order by id limit 10;",
    );
    expect(formatted, contains('SELECT'));
    expect(formatted, contains('\nFROM users'));
    expect(formatted, contains('\nWHERE name = \'Alice\''));
    expect(formatted, contains('\n  AND active = true'));

    expect(SqlSafetyChecker.requiresConfirmation('SELECT * FROM users;'), isFalse);
    expect(SqlSafetyChecker.requiresConfirmation('UPDATE users SET a = 1 WHERE id = 2;'), isFalse);
    expect(SqlSafetyChecker.requiresConfirmation('UPDATE users SET a = 1;'), isTrue);
    expect(
      SqlSafetyChecker.requiresConfirmation(
        'UPDATE users SET a = 1; SELECT 1 WHERE 1 = 1;',
      ),
      isTrue,
    );
    expect(
      SqlSafetyChecker.requiresConfirmation(
        'WITH x AS (SELECT 1 WHERE false) UPDATE users SET admin = true;',
      ),
      isTrue,
    );
    expect(
      SqlSafetyChecker.requiresConfirmation(
        'UPDATE users SET name = (SELECT x FROM t WHERE id = 1);',
      ),
      isTrue,
    );
    expect(
      SqlSafetyChecker.requiresConfirmation(
        'WITH x AS (SELECT id FROM t WHERE active) UPDATE users SET a = 1 WHERE id IN (SELECT id FROM x);',
      ),
      isFalse,
    );
    expect(SqlSafetyChecker.requiresConfirmation('DELETE FROM users WHERE id = 2;'), isTrue);
    expect(SqlSafetyChecker.requiresConfirmation('DROP TABLE users;'), isTrue);

    expect(
      QueryResultExporter.sanitizeFileName('../../etc/passwd.csv'),
      'passwd.csv',
    );
    expect(
      QueryResultExporter.sanitizeFileName('..\\..\\secret.json'),
      'secret.json',
    );
    expect(
      QueryResultExporter.sanitizeFileName('...hidden'),
      'hidden',
    );
    expect(
      QueryResultExporter.sanitizeFileName(''),
      'export.txt',
    );

    const res = QueryResult(
      columns: ['id', 'note'],
      rows: [
        {'id': 1, 'note': 'hello, "world"'},
      ],
    );
    final csv = QueryResultExporter.toCsv(res);
    expect(csv, contains('id,note'));
    expect(csv, contains('1,"hello, ""world"""'));

    final json = QueryResultExporter.toJson(res);
    expect(json, contains('"note": "hello, \\"world\\""'));
  });

  testWidgets('FullSchemaSheet renders tables, relations, and diagram tabs',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await state.connectDemo();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(PhosphorIconsRegular.treeStructure));
    await tester.pumpAndSettle();

    expect(find.text('Esquema y Relaciones'), findsOneWidget);
    expect(find.text('4 tablas · 1 relaciones'), findsOneWidget);

    await tester.tap(find.text('Relaciones'));
    await tester.pumpAndSettle();
    expect(find.text('orders.user_id  →  users.id'), findsOneWidget);

    await tester.tap(find.text('Diagrama'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets(
      'ExplorerScreen renders audits without overflow at 360x800, 844x390, and 1280x800',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await state.connectDemo();
    await state.selectTable(const TableInfo(schema: 'public', name: 'audits'));

    for (final size in const [
      Size(360, 800),
      Size(844, 390),
      Size(1280, 800),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: state,
          child: const PmtOpenApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Conectado'), findsOneWidget);
      expect(find.text('CREATE'), findsWidgets);
      expect(find.text('User'), findsWidgets);

      // Tap a row to open RecordInspectorPanel (bottom sheet on 360x800,
      // side panel on 844x390 and 1280x800).
      await tester.tap(find.text('CREATE').first);
      await tester.pumpAndSettle();

      expect(find.text('Detalles del Registro'), findsOneWidget);
      expect(find.text('Copiar JSON'), findsOneWidget);

      // Close the inspector cleanly.
      await tester.tap(find.byIcon(PhosphorIconsRegular.x).first);
      await tester.pumpAndSettle();
    }

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  test('SavedConnection keeps passwords out of SharedPreferences and migrates legacy entries',
      () async {
    final secrets = InMemorySecretStore();
    final bridge = _FakeTeleportBridge();
    late _FakeDbClient fakeDb;

    // Seed a legacy saved_connections entry containing a plaintext password.
    SharedPreferences.setMockInitialValues({
      'saved_connections': jsonEncode([
        {
          'id': 'legacy-1',
          'name': 'Legacy Prod',
          'type': 'direct',
          'engine': 'postgres',
          'host': 'db.example.com',
          'port': 5432,
          'database': 'prod',
          'username': 'admin',
          'password': 'legacy-secret-value',
          'useSsl': true,
        },
      ]),
    });

    final state = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) {
        fakeDb = _FakeDbClient(cfg);
        return fakeDb;
      },
      secretStore: secrets,
    );
    await state.init();

    // Password is available in memory and migrated to SecretStore.
    expect(state.savedConnections.length, 1);
    expect(state.savedConnections.first.password, 'legacy-secret-value');
    expect(state.savedConnections.first.effectiveSslMode, DbSslMode.require);
    expect(await secrets.read('conn_pwd_legacy-1'), 'legacy-secret-value');

    // SharedPreferences JSON no longer contains plaintext password.
    final prefs = await SharedPreferences.getInstance();
    final rawAfterMigration = prefs.getString('saved_connections') ?? '';
    expect(rawAfterMigration, isNot(contains('legacy-secret-value')));
    expect(rawAfterMigration, isNot(contains('"password"')));

    // Saving a new connection with verifyFull SSL mode stores password only in SecretStore.
    await state.saveConnection(
      const SavedConnection(
        id: 'new-1',
        name: 'Verified PG',
        type: SavedConnectionType.direct,
        engine: DbEngine.postgres,
        host: 'secure.example.com',
        port: 5432,
        database: 'app',
        username: 'dev',
        password: 'super-secret-password',
        useSsl: true,
        sslMode: DbSslMode.verifyFull,
      ),
    );
    expect(await secrets.read('conn_pwd_new-1'), 'super-secret-password');
    final rawAfterSave = prefs.getString('saved_connections') ?? '';
    expect(rawAfterSave, isNot(contains('super-secret-password')));

    // Reloading in a new AppState restores password and verifyFull SSL mode.
    final reloaded = AppState(
      teleportBridge: bridge,
      dbClientFactory: (cfg) {
        fakeDb = _FakeDbClient(cfg);
        return fakeDb;
      },
      secretStore: secrets,
    );
    await reloaded.init();
    final verified = reloaded.savedConnections.firstWhere((c) => c.id == 'new-1');
    expect(verified.password, 'super-secret-password');
    expect(verified.effectiveSslMode, DbSslMode.verifyFull);

    await reloaded.connectSaved(verified);
    expect(fakeDb.config.effectiveSslMode, DbSslMode.verifyFull);
    expect(fakeDb.config.password, 'super-secret-password');

    // Deleting removes password from SecretStore as well.
    await reloaded.deleteSavedConnection('new-1');
    expect(await secrets.read('conn_pwd_new-1'), isNull);
  });

  testWidgets('Direct tab shows PostgreSQL SSL modes and MySQL SSL notice',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Conexión directa'));
    await tester.pumpAndSettle();

    // PostgreSQL shows 3-way SSL selector defaulting to Verify CA.
    expect(find.text('Sin SSL'), findsOneWidget);
    expect(find.text('SSL'), findsOneWidget);
    expect(find.text('Verificar CA'), findsOneWidget);

    // Switch to MySQL and verify SSL notice appears.
    await tester.tap(find.text('MySQL'));
    await tester.pumpAndSettle();
    expect(find.text('Usar SSL/TLS'), findsOneWidget);
    expect(
      find.textContaining('no verifica la CA del servidor'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Compact mobile layout groups header and table actions into options sheets',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    await state.connectDemo();

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Header uses a single options button instead of 4 cramped icons.
    expect(find.byIcon(PhosphorIconsRegular.dotsThree), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.power), findsNothing);

    await tester.tap(find.byIcon(PhosphorIconsRegular.dotsThree));
    await tester.pumpAndSettle();
    expect(find.text('Reconectar sesión'), findsOneWidget);
    expect(find.text('Esquema completo de BD'), findsOneWidget);
    expect(find.text('Cambiar idioma (EN)'), findsOneWidget);
    expect(find.text('Desconectar'), findsOneWidget);

    // Dismiss session sheet.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Table toolbar groups secondary actions into its options sheet.
    expect(find.byIcon(PhosphorIconsRegular.dotsThreeVertical), findsOneWidget);
    await tester.tap(find.byIcon(PhosphorIconsRegular.dotsThreeVertical));
    await tester.pumpAndSettle();
    expect(find.text('Recargar tabla'), findsOneWidget);
    expect(find.text('Estructura de tabla'), findsOneWidget);
    expect(find.text('Exportar CSV'), findsOneWidget);
    expect(find.text('Exportar JSON'), findsOneWidget);
  });

  testWidgets('Theme switcher selects Light mode and persists in SharedPreferences',
      (tester) async {
    final state = AppState(teleportBridge: _FakeTeleportBridge());
    await state.setLocale(AppLocale.es);
    expect(state.themeMode, ThemeMode.system);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: const PmtOpenApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Open theme menu in ConnectScreen AppBar and select Light.
    await tester.tap(find.byIcon(PhosphorIconsRegular.circleHalf));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Claro'));
    await tester.pumpAndSettle();

    expect(state.themeMode, ThemeMode.light);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.light);
    expect(find.byIcon(PhosphorIconsRegular.sun), findsOneWidget);

    // Reload AppState to verify persistence.
    final reloaded = AppState(teleportBridge: _FakeTeleportBridge());
    await reloaded.init();
    expect(reloaded.themeMode, ThemeMode.light);

    // Also verify landscape ExplorerScreen theme PopupMenu opens with full items.
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await state.connectDemo();
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(PhosphorIconsRegular.sun));
    await tester.pumpAndSettle();
    expect(find.text('Claro'), findsOneWidget);
    expect(find.text('Oscuro'), findsOneWidget);
    expect(find.text('Sistema'), findsOneWidget);

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(state.themeMode, ThemeMode.dark);
  });
}
