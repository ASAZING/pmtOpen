import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/db_types.dart';
import '../services/db/db_client.dart';
import '../services/db/mock_db_client.dart';
import '../services/teleport/teleport_bridge.dart';

/// Central application state for Teleport sessions, tunnels, and active DB explorer.
class AppState extends ChangeNotifier {
  final TeleportBridge teleportBridge;
  final DbClient Function(DbConnectionConfig) dbClientFactory;

  static const _prefLocaleKey = 'app_locale';
  static const _prefProxyKey = 'last_teleport_proxy';
  static const _prefUserKey = 'last_teleport_user';
  static const _prefSshUserKey = 'last_ssh_user';
  static const _prefSshNodeKey = 'last_ssh_node';
  static const _prefRemoteHostKey = 'last_remote_host';
  static const _prefRemotePortKey = 'last_remote_port';
  static const _prefSshDbNameKey = 'last_ssh_db_name';
  static const _prefSshDbUserKey = 'last_ssh_db_user';

  TeleportSession? session;
  List<TeleportDatabase> teleportDatabases = const [];
  TeleportTunnel? activeTunnel;

  DbClient? _dbClient;
  List<TableInfo> tables = const [];
  TableInfo? selectedTable;
  List<ColumnInfo> selectedColumns = const [];
  QueryResult? tableData;

  int pageSize = 50;
  int offset = 0;
  String? orderBy;
  bool ascending = true;

  AppLocale locale = AppLocale.fromSystem();
  AppStrings get strings => AppStrings(locale);

  bool isLoading = false;
  String? errorMessage;

  String lastProxy = '';
  String lastUsername = '';
  String lastSshUser = '';
  String lastSshNode = '';
  String lastRemoteHost = '';
  int lastRemotePort = 5432;
  String lastSshDbName = '';
  String lastSshDbUser = '';

  AppState({
    TeleportBridge? teleportBridge,
    DbClient Function(DbConnectionConfig)? dbClientFactory,
  })  : teleportBridge = teleportBridge ?? TeleportBridge.create(),
        dbClientFactory = dbClientFactory ?? DbClient.create;

  bool get isConnectedToDb => _dbClient != null;
  DbConnectionConfig? get activeDbConfig => _dbClient?.config;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLocale = prefs.getString(_prefLocaleKey);
    if (savedLocale != null) {
      locale = AppLocale.fromCode(savedLocale);
    }
    lastProxy = prefs.getString(_prefProxyKey) ?? '';
    lastUsername = prefs.getString(_prefUserKey) ?? '';
    lastSshUser = prefs.getString(_prefSshUserKey) ?? '';
    lastSshNode = prefs.getString(_prefSshNodeKey) ?? '';
    lastRemoteHost = prefs.getString(_prefRemoteHostKey) ?? '';
    lastRemotePort = prefs.getInt(_prefRemotePortKey) ?? 5432;
    lastSshDbName = prefs.getString(_prefSshDbNameKey) ?? '';
    lastSshDbUser = prefs.getString(_prefSshDbUserKey) ?? '';

    try {
      session = await teleportBridge.getStatus();
      if (session != null && session!.active) {
        teleportDatabases = await teleportBridge.listDatabases();
      }
    } catch (_) {
      // Ignore initial status errors (e.g., no active session yet).
    }
    notifyListeners();
  }

  Future<void> loginTeleport({
    required String proxy,
    required String username,
    required String password,
    required String otpCode,
  }) async {
    await _runBusy(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefProxyKey, proxy.trim());
      await prefs.setString(_prefUserKey, username.trim());
      lastProxy = proxy.trim();
      lastUsername = username.trim();

      session = await teleportBridge.login(
        proxy: proxy,
        username: username,
        password: password,
        otpCode: otpCode,
      );
      try {
        teleportDatabases = await teleportBridge.listDatabases();
      } catch (e) {
        debugPrint('OpenPSG listDatabases warning: $e');
        teleportDatabases = const [];
      }
    });
  }

  Future<void> refreshTeleportDatabases() async {
    await _runBusy(() async {
      teleportDatabases = await teleportBridge.listDatabases();
    });
  }

  Future<void> connectViaTeleport({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  }) async {
    await _runBusy(() async {
      await _closeDbAndTunnel();

      final tunnel = await teleportBridge.startTunnel(
        database: database,
        dbUser: dbUser,
        dbName: dbName,
      );
      activeTunnel = tunnel;

      final config = DbConnectionConfig(
        engine: database.engine,
        host: '127.0.0.1',
        port: tunnel.localPort,
        database: dbName,
        username: dbUser,
        password: '',
        useSsl: false,
        teleportDbName: database.name,
      );

      final client = dbClientFactory(config);
      await client.connect();
      _dbClient = client;
      await _loadInitialTables();
    });
  }

  Future<void> connectViaTeleportSsh({
    required String sshUser,
    required String sshNode,
    required String remoteHost,
    required int remotePort,
    required DbEngine engine,
    required String dbName,
    required String dbUser,
    required String dbPassword,
    bool useSsl = false,
  }) async {
    await _runBusy(() async {
      await _closeDbAndTunnel();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefSshUserKey, sshUser.trim());
      await prefs.setString(_prefSshNodeKey, sshNode.trim());
      await prefs.setString(_prefRemoteHostKey, remoteHost.trim());
      await prefs.setInt(_prefRemotePortKey, remotePort);
      await prefs.setString(_prefSshDbNameKey, dbName.trim());
      await prefs.setString(_prefSshDbUserKey, dbUser.trim());
      lastSshUser = sshUser.trim();
      lastSshNode = sshNode.trim();
      lastRemoteHost = remoteHost.trim();
      lastRemotePort = remotePort;
      lastSshDbName = dbName.trim();
      lastSshDbUser = dbUser.trim();

      final tunnel = await teleportBridge.startSshTunnel(
        sshUser: sshUser,
        sshNode: sshNode,
        remoteHost: remoteHost,
        remotePort: remotePort,
        engine: engine,
        dbUser: dbUser,
        dbName: dbName,
      );
      activeTunnel = tunnel;

      final config = DbConnectionConfig(
        engine: engine,
        host: '127.0.0.1',
        port: tunnel.localPort,
        database: dbName.trim(),
        username: dbUser.trim(),
        password: dbPassword,
        useSsl: useSsl,
        teleportDbName: '$sshUser@$sshNode',
      );

      final client = dbClientFactory(config);
      await client.connect();
      _dbClient = client;
      await _loadInitialTables();
    });
  }

  Future<void> connectDirect(DbConnectionConfig config) async {
    await _runBusy(() async {
      await _closeDbAndTunnel();
      final client = dbClientFactory(config);
      await client.connect();
      _dbClient = client;
      await _loadInitialTables();
    });
  }

  Future<void> connectDemo() async {
    await _runBusy(() async {
      await _closeDbAndTunnel();
      final client = MockDbClient();
      await client.connect();
      _dbClient = client;
      await _loadInitialTables();
    });
  }

  Future<void> _loadInitialTables() async {
    tables = await _dbClient!.listTables();
    selectedTable = null;
    selectedColumns = const [];
    tableData = null;
    offset = 0;
    orderBy = null;
    if (tables.isNotEmpty) {
      await _loadTable(tables.first);
    }
  }

  Future<void> selectTable(TableInfo table) async {
    await _runBusy(() async {
      offset = 0;
      orderBy = null;
      ascending = true;
      await _loadTable(table);
    });
  }

  Future<void> _loadTable(TableInfo table) async {
    final client = _dbClient;
    if (client == null) return;
    selectedTable = table;
    selectedColumns = await client.describeTable(table);
    tableData = await client.readTable(
      table,
      limit: pageSize,
      offset: offset,
      orderBy: orderBy,
      ascending: ascending,
    );
  }

  Future<void> changePage(int newOffset) async {
    final table = selectedTable;
    if (table == null || newOffset < 0) return;
    await _runBusy(() async {
      offset = newOffset;
      tableData = await _dbClient!.readTable(
        table,
        limit: pageSize,
        offset: offset,
        orderBy: orderBy,
        ascending: ascending,
      );
    });
  }

  Future<void> sortBy(String column) async {
    final table = selectedTable;
    if (table == null) return;
    final nextAsc = orderBy == column ? !ascending : true;
    await setSort(column, nextAsc);
  }

  Future<void> setSort(String? column, bool isAscending) async {
    final table = selectedTable;
    if (table == null) return;
    await _runBusy(() async {
      orderBy = column;
      ascending = isAscending;
      offset = 0;
      tableData = await _dbClient!.readTable(
        table,
        limit: pageSize,
        offset: offset,
        orderBy: orderBy,
        ascending: ascending,
      );
    });
  }

  Future<int> insertRow(Map<String, dynamic> values) async {
    final table = selectedTable;
    final client = _dbClient;
    if (table == null || client == null) return 0;

    var affected = 0;
    await _runBusy(() async {
      affected = await client.insertRow(table, values);
      tableData = await client.readTable(
        table,
        limit: pageSize,
        offset: offset,
        orderBy: orderBy,
        ascending: ascending,
      );
    });
    return affected;
  }

  Future<int> updateRow(
    Map<String, dynamic> values,
    Map<String, dynamic> primaryKeys,
  ) async {
    final table = selectedTable;
    final client = _dbClient;
    if (table == null || client == null) return 0;

    var affected = 0;
    await _runBusy(() async {
      affected = await client.updateRow(table, values, primaryKeys);
      tableData = await client.readTable(
        table,
        limit: pageSize,
        offset: offset,
        orderBy: orderBy,
        ascending: ascending,
      );
    });
    return affected;
  }

  Future<QueryResult> executeSql(String sql) async {
    final client = _dbClient;
    if (client == null) {
      throw StateError('No hay conexión activa a la base de datos');
    }
    return client.executeQuery(sql);
  }

  Future<void> disconnectDb() async {
    await _runBusy(() async {
      await _closeDbAndTunnel();
    });
  }

  Future<void> logoutTeleport() async {
    await _runBusy(() async {
      await _closeDbAndTunnel();
      await teleportBridge.logout();
      session = null;
      teleportDatabases = const [];
    });
  }

  Future<void> _closeDbAndTunnel() async {
    await _dbClient?.close();
    _dbClient = null;
    tables = const [];
    selectedTable = null;
    selectedColumns = const [];
    tableData = null;

    final tunnel = activeTunnel;
    if (tunnel != null) {
      await teleportBridge.stopTunnel(tunnel.localPort);
      activeTunnel = null;
    }
  }

  Future<void> setLocale(AppLocale next) async {
    if (locale == next) return;
    locale = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLocaleKey, next.code);
  }

  Future<void> toggleLocale() =>
      setLocale(locale == AppLocale.es ? AppLocale.en : AppLocale.es);

  Future<void> _runBusy(Future<void> Function() action) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
