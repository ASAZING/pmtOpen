import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_strings.dart';
import '../models/db_types.dart';
import '../services/db/db_client.dart';
import '../services/db/mock_db_client.dart';
import '../services/keepalive/tunnel_keepalive.dart';
import '../services/security/secret_store.dart';
import '../services/teleport/teleport_bridge.dart';

/// Central application state for Teleport sessions, tunnels, and active DB explorer.
class AppState extends ChangeNotifier {
  final TeleportBridge teleportBridge;
  final DbClient Function(DbConnectionConfig) dbClientFactory;
  final SecretStore secretStore;

  static const _prefLocaleKey = 'app_locale';
  static const _prefThemeModeKey = 'app_theme_mode';
  static const _prefProxyKey = 'last_teleport_proxy';
  static const _prefUserKey = 'last_teleport_user';
  static const _prefSshUserKey = 'last_ssh_user';
  static const _prefSshNodeKey = 'last_ssh_node';
  static const _prefRemoteHostKey = 'last_remote_host';
  static const _prefRemotePortKey = 'last_remote_port';
  static const _prefSshDbNameKey = 'last_ssh_db_name';
  static const _prefSshDbUserKey = 'last_ssh_db_user';
  static const _prefSavedConnectionsKey = 'saved_connections';
  static const _prefSqlHistoryKey = 'sql_history';

  TeleportSession? session;
  List<TeleportDatabase> teleportDatabases = const [];
  TeleportTunnel? activeTunnel;

  DbClient? _dbClient;
  List<TableInfo> tables = const [];
  TableInfo? selectedTable;
  List<ColumnInfo> selectedColumns = const [];
  final Map<String, List<ColumnInfo>> tableColumnsCache = {};
  QueryResult? tableData;

  List<SavedConnection> savedConnections = const [];
  List<SqlHistoryItem> sqlHistory = const [];
  Future<void> Function()? _lastConnectAction;

  int pageSize = 50;
  int offset = 0;
  String? orderBy;
  bool ascending = true;

  AppLocale locale = AppLocale.fromSystem();
  AppStrings get strings => AppStrings(locale);
  ThemeMode themeMode = ThemeMode.system;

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
    SecretStore? secretStore,
  })  : teleportBridge = teleportBridge ?? TeleportBridge.create(),
        dbClientFactory = dbClientFactory ?? DbClient.create,
        secretStore = secretStore ?? SecretStore.create();

  String _passwordSecretKey(String connectionId) => 'conn_pwd_$connectionId';

  bool get isConnectedToDb => _dbClient != null;
  bool get canReconnect => _lastConnectAction != null;
  DbConnectionConfig? get activeDbConfig => _dbClient?.config;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedLocale = prefs.getString(_prefLocaleKey);
    if (savedLocale != null) {
      locale = AppLocale.fromCode(savedLocale);
    }
    final savedTheme = prefs.getString(_prefThemeModeKey);
    if (savedTheme != null) {
      themeMode = _parseThemeMode(savedTheme);
    }
    lastProxy = prefs.getString(_prefProxyKey) ?? '';
    lastUsername = prefs.getString(_prefUserKey) ?? '';
    lastSshUser = prefs.getString(_prefSshUserKey) ?? '';
    lastSshNode = prefs.getString(_prefSshNodeKey) ?? '';
    lastRemoteHost = prefs.getString(_prefRemoteHostKey) ?? '';
    lastRemotePort = prefs.getInt(_prefRemotePortKey) ?? 5432;
    lastSshDbName = prefs.getString(_prefSshDbNameKey) ?? '';
    lastSshDbUser = prefs.getString(_prefSshDbUserKey) ?? '';

    final rawSaved = prefs.getString(_prefSavedConnectionsKey);
    if (rawSaved != null && rawSaved.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSaved) as List<dynamic>;
        final parsed = decoded
            .whereType<Map<String, dynamic>>()
            .map(SavedConnection.fromJson)
            .toList();

        var migratedLegacyPasswords = false;
        final hydrated = <SavedConnection>[];
        for (final conn in parsed) {
          if (conn.password.isNotEmpty) {
            // Migrate legacy plaintext password from SharedPreferences into
            // encrypted SecretStore and strip it on re-persistence.
            try {
              await secretStore.write(
                _passwordSecretKey(conn.id),
                conn.password,
              );
              migratedLegacyPasswords = true;
            } catch (e) {
              debugPrint('OpenPSG secret migration warning: $e');
            }
            hydrated.add(conn);
          } else {
            String? storedPassword;
            try {
              storedPassword = await secretStore.read(
                _passwordSecretKey(conn.id),
              );
            } catch (e) {
              debugPrint('OpenPSG secret read warning: $e');
            }
            hydrated.add(conn.copyWith(password: storedPassword ?? ''));
          }
        }

        savedConnections = hydrated;
        if (migratedLegacyPasswords) {
          await _persistSavedConnections();
        }
      } catch (e) {
        debugPrint('OpenPSG savedConnections parse error: $e');
      }
    }

    final rawHistory = prefs.getString(_prefSqlHistoryKey);
    if (rawHistory != null && rawHistory.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHistory) as List<dynamic>;
        sqlHistory = decoded
            .whereType<Map<String, dynamic>>()
            .map(SqlHistoryItem.fromJson)
            .where((item) => item.sql.trim().isNotEmpty)
            .toList();
      } catch (e) {
        debugPrint('OpenPSG sqlHistory parse error: $e');
      }
    }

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
    _lastConnectAction = () => _connectViaTeleportInternal(
          database: database,
          dbUser: dbUser,
          dbName: dbName,
        );
    await _runBusy(() => _lastConnectAction!());
  }

  Future<void> _connectViaTeleportInternal({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  }) async {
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
    _lastConnectAction = () => _connectViaTeleportSshInternal(
          sshUser: sshUser,
          sshNode: sshNode,
          remoteHost: remoteHost,
          remotePort: remotePort,
          engine: engine,
          dbName: dbName,
          dbUser: dbUser,
          dbPassword: dbPassword,
          useSsl: useSsl,
        );
    await _runBusy(() => _lastConnectAction!());
  }

  Future<void> _connectViaTeleportSshInternal({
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
  }

  Future<void> connectDirect(DbConnectionConfig config) async {
    _lastConnectAction = () => _connectDirectInternal(config);
    await _runBusy(() => _lastConnectAction!());
  }

  Future<void> _connectDirectInternal(DbConnectionConfig config) async {
    await _closeDbAndTunnel();
    final client = dbClientFactory(config);
    await client.connect();
    _dbClient = client;
    await _loadInitialTables();
  }

  Future<void> connectDemo() async {
    _lastConnectAction = _connectDemoInternal;
    await _runBusy(() => _lastConnectAction!());
  }

  Future<void> _connectDemoInternal() async {
    await _closeDbAndTunnel();
    final client = MockDbClient();
    await client.connect();
    _dbClient = client;
    await _loadInitialTables();
  }

  /// Re-establishes the most recent database connection (and tunnel if any),
  /// preserving the previously selected table and pagination/sort when possible.
  Future<void> reconnect() async {
    final action = _lastConnectAction;
    if (action == null) {
      throw StateError(strings.noConnectionToReconnect);
    }

    final prevTable = selectedTable;
    final prevOffset = offset;
    final prevOrderBy = orderBy;
    final prevAscending = ascending;

    await _runBusy(() async {
      await action();
      if (prevTable != null) {
        final match = tables.where(
          (t) => t.qualifiedName == prevTable.qualifiedName,
        );
        if (match.isNotEmpty) {
          offset = prevOffset;
          orderBy = prevOrderBy;
          ascending = prevAscending;
          await _loadTable(match.first);
        }
      }
    });
  }

  Future<void> saveConnection(SavedConnection conn) async {
    final updated = List<SavedConnection>.from(savedConnections);
    final idx = updated.indexWhere((c) => c.id == conn.id);
    if (idx >= 0) {
      updated[idx] = conn;
    } else {
      updated.insert(0, conn);
    }
    savedConnections = updated;
    notifyListeners();
    try {
      if (conn.password.isNotEmpty) {
        await secretStore.write(_passwordSecretKey(conn.id), conn.password);
      } else {
        await secretStore.delete(_passwordSecretKey(conn.id));
      }
    } catch (e) {
      debugPrint('OpenPSG secret write warning: $e');
    }
    await _persistSavedConnections();
  }

  Future<void> deleteSavedConnection(String id) async {
    savedConnections = savedConnections.where((c) => c.id != id).toList();
    notifyListeners();
    try {
      await secretStore.delete(_passwordSecretKey(id));
    } catch (e) {
      debugPrint('OpenPSG secret delete warning: $e');
    }
    await _persistSavedConnections();
  }

  Future<void> connectSaved(
    SavedConnection conn, {
    String? passwordOverride,
  }) async {
    final effectivePassword = passwordOverride ?? conn.password;
    switch (conn.type) {
      case SavedConnectionType.direct:
        await connectDirect(
          DbConnectionConfig(
            engine: conn.engine,
            host: conn.host,
            port: conn.port,
            database: conn.database,
            username: conn.username,
            password: effectivePassword,
            useSsl: conn.isSslEnabled,
            sslMode: conn.effectiveSslMode,
          ),
        );
      case SavedConnectionType.teleportDb:
        if (session == null || !session!.active) {
          throw StateError(strings.teleportSessionRequiredError);
        }
        await connectViaTeleport(
          database: TeleportDatabase(
            name: conn.teleportDbName ?? conn.name,
            protocol: conn.engine.name,
            uri: '',
          ),
          dbUser: conn.username,
          dbName: conn.database,
        );
      case SavedConnectionType.teleportSsh:
        if (session == null || !session!.active) {
          throw StateError(strings.teleportSessionRequiredError);
        }
        await connectViaTeleportSsh(
          sshUser: conn.sshUser ?? '',
          sshNode: conn.sshNode ?? '',
          remoteHost: conn.host,
          remotePort: conn.port,
          engine: conn.engine,
          dbName: conn.database,
          dbUser: conn.username,
          dbPassword: effectivePassword,
          useSsl: conn.isSslEnabled,
        );
    }

    await saveConnection(conn.copyWith(lastUsedAt: DateTime.now()));
  }

  Future<void> _persistSavedConnections() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      savedConnections.map((c) => c.toJson()).toList(),
    );
    await prefs.setString(_prefSavedConnectionsKey, encoded);
  }

  Future<void> _loadInitialTables() async {
    final cfg = _dbClient?.config;
    if (cfg != null) {
      final subtitle = activeTunnel != null
          ? 'Teleport · ${cfg.database}'
          : '${cfg.engine.displayName} · ${cfg.host}:${cfg.port}';
      await TunnelKeepAlive.start(
        title: 'PMTOpen · ${cfg.database}',
        subtitle: subtitle,
      );
    }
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
    tableColumnsCache[table.qualifiedName] = selectedColumns;
    tableData = await client.readTable(
      table,
      limit: pageSize,
      offset: offset,
      orderBy: orderBy,
      ascending: ascending,
    );
  }

  /// Ensures column metadata for [table] is cached for SQL autocomplete.
  Future<void> ensureTableColumnsLoaded(TableInfo table) async {
    final client = _dbClient;
    if (client == null) return;
    if (tableColumnsCache.containsKey(table.qualifiedName)) return;
    try {
      final cols = await client.describeTable(table);
      tableColumnsCache[table.qualifiedName] = cols;
      notifyListeners();
    } catch (_) {
      // Ignore schema prefetch errors during typing.
    }
  }

  /// Loads column metadata for all tables and foreign-key relationships.
  Future<({Map<String, List<ColumnInfo>> columns, List<ForeignKeyInfo> foreignKeys})>
      loadFullDatabaseSchema() async {
    final client = _dbClient;
    if (client == null) {
      throw StateError('No hay conexión activa a la base de datos');
    }

    for (final t in tables) {
      if (!tableColumnsCache.containsKey(t.qualifiedName)) {
        try {
          tableColumnsCache[t.qualifiedName] = await client.describeTable(t);
        } catch (_) {
          tableColumnsCache[t.qualifiedName] = const [];
        }
      }
    }

    var foreignKeys = const <ForeignKeyInfo>[];
    try {
      foreignKeys = await client.listForeignKeys();
    } catch (e) {
      debugPrint('OpenPSG listForeignKeys warning: $e');
    }

    notifyListeners();
    return (
      columns: Map<String, List<ColumnInfo>>.from(tableColumnsCache),
      foreignKeys: foreignKeys,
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

  Future<int> deleteRow(Map<String, dynamic> primaryKeys) async {
    final table = selectedTable;
    final client = _dbClient;
    if (table == null || client == null) return 0;

    var affected = 0;
    await _runBusy(() async {
      affected = await client.deleteRow(table, primaryKeys);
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
    final res = await client.executeQuery(sql);
    await recordSqlHistory(sql);
    return res;
  }

  Future<void> recordSqlHistory(String sql) async {
    final normalized = sql.trim();
    if (normalized.isEmpty) return;
    final existingIdx = sqlHistory.indexWhere((h) => h.sql == normalized);
    final wasFav = existingIdx >= 0 ? sqlHistory[existingIdx].isFavorite : false;
    final updated = List<SqlHistoryItem>.from(sqlHistory)
      ..removeWhere((h) => h.sql == normalized)
      ..insert(
        0,
        SqlHistoryItem(
          sql: normalized,
          executedAt: DateTime.now(),
          isFavorite: wasFav,
        ),
      );
    if (updated.length > 50) {
      // Keep favorites first if trimming old history.
      final favs = updated.where((h) => h.isFavorite).toList();
      final nonFavs = updated.where((h) => !h.isFavorite).take(50 - favs.length);
      sqlHistory = [...favs, ...nonFavs];
    } else {
      sqlHistory = updated;
    }
    notifyListeners();
    await _persistSqlHistory();
  }

  Future<void> toggleSqlFavorite(String sql) async {
    final normalized = sql.trim();
    final idx = sqlHistory.indexWhere((h) => h.sql == normalized);
    final updated = List<SqlHistoryItem>.from(sqlHistory);
    if (idx >= 0) {
      updated[idx] = updated[idx].copyWith(isFavorite: !updated[idx].isFavorite);
    } else {
      updated.insert(
        0,
        SqlHistoryItem(
          sql: normalized,
          executedAt: DateTime.now(),
          isFavorite: true,
        ),
      );
    }
    sqlHistory = updated;
    notifyListeners();
    await _persistSqlHistory();
  }

  Future<void> deleteSqlHistoryItem(String sql) async {
    sqlHistory = sqlHistory.where((h) => h.sql != sql).toList();
    notifyListeners();
    await _persistSqlHistory();
  }

  Future<void> clearSqlHistory({bool keepFavorites = true}) async {
    sqlHistory = keepFavorites
        ? sqlHistory.where((h) => h.isFavorite).toList()
        : const [];
    notifyListeners();
    await _persistSqlHistory();
  }

  Future<void> _persistSqlHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(sqlHistory.map((h) => h.toJson()).toList());
    await prefs.setString(_prefSqlHistoryKey, encoded);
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
    await TunnelKeepAlive.stop();
    await _dbClient?.close();
    _dbClient = null;
    tables = const [];
    selectedTable = null;
    selectedColumns = const [];
    tableColumnsCache.clear();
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

  Future<void> setThemeMode(ThemeMode next) async {
    if (themeMode == next) return;
    themeMode = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefThemeModeKey, next.name);
  }

  static ThemeMode _parseThemeMode(String raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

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
