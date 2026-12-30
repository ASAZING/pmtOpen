import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';
import '../theme/app_tokens.dart';
import '../widgets/saved_connections_sheet.dart';

/// Connection screen supporting Teleport login (password + TOTP) and direct DB connections.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  int _mainTab = 0;

  // Teleport login controllers
  final _proxyCtrl = TextEditingController();
  final _tpUserCtrl = TextEditingController();
  final _tpPassCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  bool _use2fa = true;

  // Teleport tunnel mode selector (0 = DB --tunnel, 1 = SSH -L)
  int _teleportMode = 0;

  // Teleport DB (--tunnel) manual controllers
  final _tpDbServiceCtrl = TextEditingController();
  final _tpDbUserCtrl = TextEditingController();
  final _tpDbNameCtrl = TextEditingController();
  DbEngine _tpDbEngine = DbEngine.postgres;

  // Teleport SSH (-L) tunnel controllers
  final _sshUserCtrl = TextEditingController();
  final _sshNodeCtrl = TextEditingController();
  final _remoteHostCtrl = TextEditingController();
  final _remotePortCtrl = TextEditingController(text: '5432');
  DbEngine _sshDbEngine = DbEngine.postgres;
  final _sshDbNameCtrl = TextEditingController();
  final _sshDbUserCtrl = TextEditingController();
  final _sshDbPassCtrl = TextEditingController();
  bool _sshUseSsl = true;

  // Direct DB controllers
  DbEngine _directEngine = DbEngine.postgres;
  final _hostCtrl = TextEditingController(text: '127.0.0.1');
  final _portCtrl = TextEditingController(text: '5432');
  final _dbCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  DbSslMode _directSslMode = DbSslMode.verifyFull;
  bool _initializedFromPrefs = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromPrefs) {
      final state = context.read<AppState>();
      if (state.lastProxy.isNotEmpty) _proxyCtrl.text = state.lastProxy;
      if (state.lastUsername.isNotEmpty) _tpUserCtrl.text = state.lastUsername;
      if (state.lastSshUser.isNotEmpty) _sshUserCtrl.text = state.lastSshUser;
      if (state.lastSshNode.isNotEmpty) _sshNodeCtrl.text = state.lastSshNode;
      if (state.lastRemoteHost.isNotEmpty) {
        _remoteHostCtrl.text = state.lastRemoteHost;
      }
      _remotePortCtrl.text = state.lastRemotePort.toString();
      if (state.lastSshDbName.isNotEmpty) {
        _sshDbNameCtrl.text = state.lastSshDbName;
      }
      if (state.lastSshDbUser.isNotEmpty) {
        _sshDbUserCtrl.text = state.lastSshDbUser;
      }
      _initializedFromPrefs = true;
    }
  }

  @override
  void dispose() {
    _proxyCtrl.dispose();
    _tpUserCtrl.dispose();
    _tpPassCtrl.dispose();
    _otpCtrl.dispose();
    _tpDbServiceCtrl.dispose();
    _tpDbUserCtrl.dispose();
    _tpDbNameCtrl.dispose();
    _sshUserCtrl.dispose();
    _sshNodeCtrl.dispose();
    _remoteHostCtrl.dispose();
    _remotePortCtrl.dispose();
    _sshDbNameCtrl.dispose();
    _sshDbUserCtrl.dispose();
    _sshDbPassCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _dbCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loginTeleport() async {
    final state = context.read<AppState>();
    try {
      await state.loginTeleport(
        proxy: _proxyCtrl.text,
        username: _tpUserCtrl.text,
        password: _tpPassCtrl.text,
        otpCode: _use2fa ? _otpCtrl.text : '',
      );
      _otpCtrl.clear();
    } catch (e) {
      debugPrint('OpenPSG Teleport login error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _promptAndConnectTeleportDb(TeleportDatabase db) async {
    final dbUserCtrl = TextEditingController(
      text: db.users.isNotEmpty ? db.users.first : '',
    );
    final dbNameCtrl = TextEditingController(
      text: db.names.isNotEmpty ? db.names.first : '',
    );

    final s = context.read<AppState>().strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.connectToDbTitle(db.name)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.engineTunnelSubtitle(db.engine.displayName),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dbUserCtrl,
              decoration: InputDecoration(
                labelText: s.dbUserFlagLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dbNameCtrl,
              decoration: InputDecoration(
                labelText: s.dbNameFlagLabel,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.openTunnelAndConnect),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await context.read<AppState>().connectViaTeleport(
            database: db,
            dbUser: dbUserCtrl.text.trim(),
            dbName: dbNameCtrl.text.trim(),
          );
    } catch (e) {
      debugPrint('OpenPSG Teleport login error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _connectManualTeleportDb() async {
    final db = TeleportDatabase(
      name: _tpDbServiceCtrl.text.trim(),
      protocol: _tpDbEngine.name,
      uri: '',
    );
    try {
      await context.read<AppState>().connectViaTeleport(
            database: db,
            dbUser: _tpDbUserCtrl.text.trim(),
            dbName: _tpDbNameCtrl.text.trim(),
          );
    } catch (e) {
      debugPrint('OpenPSG Teleport DB tunnel error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _connectSshTunnel() async {
    final remotePort =
        int.tryParse(_remotePortCtrl.text.trim()) ?? _sshDbEngine.defaultPort;
    try {
      await context.read<AppState>().connectViaTeleportSsh(
            sshUser: _sshUserCtrl.text,
            sshNode: _sshNodeCtrl.text,
            remoteHost: _remoteHostCtrl.text,
            remotePort: remotePort,
            engine: _sshDbEngine,
            dbName: _sshDbNameCtrl.text,
            dbUser: _sshDbUserCtrl.text,
            dbPassword: _sshDbPassCtrl.text,
            useSsl: _sshUseSsl,
          );
    } catch (e) {
      debugPrint('OpenPSG SSH tunnel error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _connectDirect() async {
    final port = int.tryParse(_portCtrl.text.trim()) ?? _directEngine.defaultPort;
    final config = DbConnectionConfig(
      engine: _directEngine,
      host: _hostCtrl.text.trim(),
      port: port,
      database: _dbCtrl.text.trim(),
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      useSsl: _directSslMode != DbSslMode.disable,
      sslMode: _directSslMode,
    );

    try {
      await context.read<AppState>().connectDirect(config);
    } catch (e) {
      debugPrint('OpenPSG Direct connect error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _promptAndSaveConnection(SavedConnection draft) async {
    final s = context.read<AppState>().strings;
    final nameCtrl = TextEditingController(text: draft.name);
    var savePassword = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(s.saveConnectionTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: s.connectionNameLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (draft.type != SavedConnectionType.teleportDb) ...[
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    s.savePasswordLabel,
                    style: Theme.of(ctx).textTheme.bodyMedium,
                  ),
                  value: savePassword,
                  onChanged: (v) => setDialogState(() => savePassword = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(s.saveConfigBtn),
            ),
          ],
        ),
      ),
    );

    final finalName = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (confirmed != true || finalName.isEmpty || !mounted) return;

    await context.read<AppState>().saveConnection(
          draft.copyWith(
            name: finalName,
            password: savePassword ? draft.password : '',
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.connectionSavedMsg)),
    );
  }

  void _saveDirectDraft() {
    final port = int.tryParse(_portCtrl.text.trim()) ?? _directEngine.defaultPort;
    final host = _hostCtrl.text.trim();
    final db = _dbCtrl.text.trim();
    final defaultName = db.isNotEmpty ? '$db ($host)' : host;
    _promptAndSaveConnection(
      SavedConnection(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: defaultName.isNotEmpty ? defaultName : 'Direct DB',
        type: SavedConnectionType.direct,
        engine: _directEngine,
        host: host,
        port: port,
        database: db,
        username: _userCtrl.text.trim(),
        password: _passCtrl.text,
        useSsl: _directSslMode != DbSslMode.disable,
        sslMode: _directSslMode,
      ),
    );
  }

  void _saveTeleportDbDraft() {
    final service = _tpDbServiceCtrl.text.trim();
    final db = _tpDbNameCtrl.text.trim();
    final defaultName = db.isNotEmpty ? '$service / $db' : service;
    _promptAndSaveConnection(
      SavedConnection(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: defaultName.isNotEmpty ? defaultName : 'Teleport DB',
        type: SavedConnectionType.teleportDb,
        engine: _tpDbEngine,
        host: '127.0.0.1',
        port: _tpDbEngine.defaultPort,
        database: db,
        username: _tpDbUserCtrl.text.trim(),
        teleportDbName: service,
      ),
    );
  }

  void _saveTeleportSshDraft() {
    final remotePort =
        int.tryParse(_remotePortCtrl.text.trim()) ?? _sshDbEngine.defaultPort;
    final db = _sshDbNameCtrl.text.trim();
    final node = _sshNodeCtrl.text.trim();
    final defaultName = db.isNotEmpty ? '$db @ $node' : node;
    _promptAndSaveConnection(
      SavedConnection(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: defaultName.isNotEmpty ? defaultName : 'Teleport SSH',
        type: SavedConnectionType.teleportSsh,
        engine: _sshDbEngine,
        host: _remoteHostCtrl.text.trim(),
        port: remotePort,
        database: db,
        username: _sshDbUserCtrl.text.trim(),
        password: _sshDbPassCtrl.text,
        useSsl: _sshUseSsl,
        sshUser: _sshUserCtrl.text.trim(),
        sshNode: node,
      ),
    );
  }

  void _loadSavedIntoForm(SavedConnection conn) {
    setState(() {
      switch (conn.type) {
        case SavedConnectionType.direct:
          _mainTab = 1;
          _directEngine = conn.engine;
          _hostCtrl.text = conn.host;
          _portCtrl.text = conn.port.toString();
          _dbCtrl.text = conn.database;
          _userCtrl.text = conn.username;
          _passCtrl.text = conn.password;
          _directSslMode = conn.effectiveSslMode;
        case SavedConnectionType.teleportDb:
          _mainTab = 0;
          _teleportMode = 0;
          _tpDbEngine = conn.engine;
          _tpDbServiceCtrl.text = conn.teleportDbName ?? '';
          _tpDbUserCtrl.text = conn.username;
          _tpDbNameCtrl.text = conn.database;
        case SavedConnectionType.teleportSsh:
          _mainTab = 0;
          _teleportMode = 1;
          _sshUserCtrl.text = conn.sshUser ?? '';
          _sshNodeCtrl.text = conn.sshNode ?? '';
          _remoteHostCtrl.text = conn.host;
          _remotePortCtrl.text = conn.port.toString();
          _sshDbEngine = conn.engine;
          _sshDbNameCtrl.text = conn.database;
          _sshDbUserCtrl.text = conn.username;
          _sshDbPassCtrl.text = conn.password;
          _sshUseSsl = conn.useSsl;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTokens.accent(context),
                    const Color(0xFF4338CA),
                  ],
                ),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Center(
                child: PhosphorIcon(
                  PhosphorIconsDuotone.database,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 9),
            const Text('PMTOpen'),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: state.isLoading
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    SavedConnectionsSheet.show(
                      context,
                      onLoadIntoForm: _loadSavedIntoForm,
                    );
                  },
            icon: const Icon(PhosphorIconsRegular.bookmarksSimple, size: 18),
            label: Text(
              state.savedConnections.isEmpty
                  ? s.tabSaved
                  : s.savedConnectionsCount(state.savedConnections.length),
            ),
          ),
          PopupMenuButton<ThemeMode>(
            tooltip: s.themeTooltip,
            icon: Icon(
              switch (state.themeMode) {
                ThemeMode.light => PhosphorIconsRegular.sun,
                ThemeMode.dark => PhosphorIconsRegular.moon,
                ThemeMode.system => PhosphorIconsRegular.circleHalf,
              },
              size: 20,
            ),
            onSelected: (mode) {
              HapticFeedback.selectionClick();
              state.setThemeMode(mode);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: ThemeMode.light,
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.sun,
                      size: 18,
                      color: state.themeMode == ThemeMode.light
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s.themeLightLabel)),
                    if (state.themeMode == ThemeMode.light)
                      Icon(
                        PhosphorIconsRegular.check,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: ThemeMode.dark,
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.moon,
                      size: 18,
                      color: state.themeMode == ThemeMode.dark
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s.themeDarkLabel)),
                    if (state.themeMode == ThemeMode.dark)
                      Icon(
                        PhosphorIconsRegular.check,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: ThemeMode.system,
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.circleHalf,
                      size: 18,
                      color: state.themeMode == ThemeMode.system
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(s.themeSystemLabel)),
                    if (state.themeMode == ThemeMode.system)
                      Icon(
                        PhosphorIconsRegular.check,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ],
          ),
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              state.toggleLocale();
            },
            icon: const Icon(PhosphorIconsRegular.globeSimple, size: 18),
            label: Text(state.locale.shortLabel),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SizedBox(
                  width: double.infinity,
                  child: CupertinoSlidingSegmentedControl<int>(
                    groupValue: _mainTab,
                    children: {
                      0: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          s.tabTeleport,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      1: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          s.tabDirect,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    },
                    onValueChanged: (v) {
                      if (v != null) {
                        HapticFeedback.selectionClick();
                        setState(() => _mainTab = v);
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _mainTab == 0
                ? _buildTeleportTab(state)
                : _buildDirectTab(state),
          ),
        ],
      ),
    );
  }

  Widget _buildTeleportTab(AppState state) {
    final session = state.session;
    final s = state.strings;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
        if (session == null || !session.active) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.teleportLoginTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<bool>(
                      groupValue: _use2fa,
                      children: {
                        true: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.with2faTotp),
                        ),
                        false: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.passwordOnly),
                        ),
                      },
                      onValueChanged: (v) {
                        if (v != null) {
                          HapticFeedback.selectionClick();
                          setState(() => _use2fa = v);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _proxyCtrl,
                    decoration: InputDecoration(
                      labelText: s.proxyLabel,
                      hintText: 'teleport.example.com',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tpUserCtrl,
                    decoration: InputDecoration(
                      labelText: s.teleportUserLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tpPassCtrl,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: s.passwordLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (_use2fa) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: s.otpLabel,
                        border: const OutlineInputBorder(),
                        counterText: '',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: state.isLoading ? null : _loginTeleport,
                    icon: state.isLoading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(PhosphorIconsRegular.signIn),
                    label: Text(s.signInTeleport),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          Card(
            child: ListTile(
              leading: const PhosphorIcon(
                PhosphorIconsDuotone.shieldCheck,
                size: 26,
                color: AppTokens.semanticGreen,
              ),
              title: Text('${session.username} @ ${session.cluster}'),
              subtitle: Text('Proxy: ${session.proxy}'),
              trailing: Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: s.refreshDbsTooltip,
                    icon: const Icon(PhosphorIconsRegular.arrowClockwise),
                    onPressed: state.isLoading
                        ? null
                        : state.refreshTeleportDatabases,
                  ),
                  IconButton(
                    tooltip: s.logoutTeleportTooltip,
                    icon: const Icon(PhosphorIconsRegular.signOut),
                    onPressed: state.isLoading
                        ? null
                        : () async {
                            final ok = await showCupertinoDialog<bool>(
                              context: context,
                              builder: (ctx) => CupertinoAlertDialog(
                                title: Text(s.logoutDialogTitle),
                                content: Text(s.logoutDialogBody),
                                actions: [
                                  CupertinoDialogAction(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: Text(s.cancel),
                                  ),
                                  CupertinoDialogAction(
                                    isDestructiveAction: true,
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: Text(s.signOut),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await state.logoutTeleport();
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: CupertinoSlidingSegmentedControl<int>(
              groupValue: _teleportMode,
              children: {
                0: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(s.modeDbTunnel),
                ),
                1: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(s.modeSshTunnel),
                ),
              },
              onValueChanged: (v) {
                if (v != null) {
                  HapticFeedback.selectionClick();
                  setState(() => _teleportMode = v);
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_teleportMode == 0)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.dbTunnelTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.dbTunnelHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<DbEngine>(
                      segments: const [
                        ButtonSegment(
                          value: DbEngine.postgres,
                          label: Text('PostgreSQL'),
                        ),
                        ButtonSegment(
                          value: DbEngine.mysql,
                          label: Text('MySQL'),
                        ),
                      ],
                      selected: {_tpDbEngine},
                      onSelectionChanged: (sel) {
                        setState(() => _tpDbEngine = sel.first);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tpDbServiceCtrl,
                      decoration: InputDecoration(
                        labelText: s.teleportDbResource,
                        hintText: 'my-postgres-db',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tpDbUserCtrl,
                            decoration: InputDecoration(
                              labelText: s.dbUserFlagLabel,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _tpDbNameCtrl,
                            decoration: InputDecoration(
                              labelText: s.dbNameFlagLabel,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                state.isLoading ? null : _connectManualTeleportDb,
                            icon: state.isLoading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(PhosphorIconsRegular.key),
                            label: Text(s.connectWithTeleport),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed:
                              state.isLoading ? null : _saveTeleportDbDraft,
                          icon: const Icon(PhosphorIconsRegular.bookmarkSimple),
                          label: Text(s.saveConfigBtn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      s.sshTunnelTitle,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.sshTunnelHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _sshUserCtrl,
                            decoration: InputDecoration(
                              labelText: s.sshUserLabel,
                              hintText: 'dev',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _sshNodeCtrl,
                            decoration: InputDecoration(
                              labelText: s.sshNodeLabel,
                              hintText: 'bastion-node',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _remoteHostCtrl,
                            decoration: InputDecoration(
                              labelText: s.remoteDbHostLabel,
                              hintText: 'xxx.rds.amazonaws.com',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _remotePortCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.portLabel,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<DbEngine>(
                      segments: const [
                        ButtonSegment(
                          value: DbEngine.postgres,
                          label: Text('PostgreSQL'),
                        ),
                        ButtonSegment(
                          value: DbEngine.mysql,
                          label: Text('MySQL'),
                        ),
                      ],
                      selected: {_sshDbEngine},
                      onSelectionChanged: (sel) {
                        setState(() {
                          _sshDbEngine = sel.first;
                          _remotePortCtrl.text =
                              _sshDbEngine.defaultPort.toString();
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _sshDbNameCtrl,
                            decoration: InputDecoration(
                              labelText: s.databaseLabel,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _sshDbUserCtrl,
                            decoration: InputDecoration(
                              labelText: s.dbUserLabel,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _sshDbPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: s.dbPasswordLabel,
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: Text(s.useSslToDb),
                      value: _sshUseSsl,
                      onChanged: (v) => setState(() => _sshUseSsl = v),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed:
                                state.isLoading ? null : _connectSshTunnel,
                            icon: state.isLoading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(PhosphorIconsRegular.plugsConnected),
                            label: Text(s.openSshAndConnect),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed:
                              state.isLoading ? null : _saveTeleportSshDraft,
                          icon: const Icon(PhosphorIconsRegular.bookmarkSimple),
                          label: Text(s.saveConfigBtn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            s.teleportDbsCount(state.teleportDatabases.length),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (state.teleportDatabases.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(s.noTeleportDbs),
              ),
            )
          else
            ...state.teleportDatabases.map(
              (db) => Card(
                child: ListTile(
                  leading: PhosphorIcon(
                    db.engine == DbEngine.postgres
                        ? PhosphorIconsDuotone.database
                        : PhosphorIconsDuotone.table,
                    color: AppTokens.accent(context),
                  ),
                  title: Text(db.name),
                  subtitle: Text(
                    '${db.engine.displayName} · ${db.uri}'
                    '${db.description.isNotEmpty ? "\n${db.description}" : ""}',
                  ),
                  trailing: const Icon(PhosphorIconsRegular.caretRight, size: 18),
                  onTap: state.isLoading
                      ? null
                      : () => _promptAndConnectTeleportDb(db),
                ),
              ),
            ),
        ],
        ],
        ),
      ),
    );
  }

  Widget _buildDirectTab(AppState state) {
    final s = state.strings;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<DbEngine>(
                  segments: const [
                    ButtonSegment(
                      value: DbEngine.postgres,
                      label: Text('PostgreSQL'),
                    ),
                    ButtonSegment(
                      value: DbEngine.mysql,
                      label: Text('MySQL'),
                    ),
                  ],
                  selected: {_directEngine},
                  onSelectionChanged: (sel) {
                    setState(() {
                      _directEngine = sel.first;
                      _portCtrl.text = _directEngine.defaultPort.toString();
                    });
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _hostCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Host',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: s.portLabel,
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dbCtrl,
                  decoration: InputDecoration(
                    labelText: s.databaseLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _userCtrl,
                  decoration: InputDecoration(
                    labelText: s.userLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: s.passwordLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                if (_directEngine == DbEngine.postgres) ...[
                  Text(
                    s.sslModeLabel,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<DbSslMode>(
                      groupValue: _directSslMode,
                      children: {
                        DbSslMode.disable: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.sslDisableLabel),
                        ),
                        DbSslMode.require: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.sslRequireLabel),
                        ),
                        DbSslMode.verifyFull: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.sslVerifyFullLabel),
                        ),
                      },
                      onValueChanged: (v) {
                        if (v != null) {
                          HapticFeedback.selectionClick();
                          setState(() => _directSslMode = v);
                        }
                      },
                    ),
                  ),
                  if (_directSslMode != DbSslMode.disable) ...[
                    const SizedBox(height: 6),
                    Text(
                      _directSslMode == DbSslMode.verifyFull
                          ? s.sslVerifyFullHint
                          : s.sslRequireHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ] else ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.useSslLabel),
                    value: _directSslMode != DbSslMode.disable,
                    onChanged: (v) => setState(
                      () => _directSslMode =
                          v ? DbSslMode.require : DbSslMode.disable,
                    ),
                  ),
                  if (_directSslMode != DbSslMode.disable)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        s.mysqlSslNotice,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: state.isLoading ? null : _connectDirect,
                        icon: state.isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(PhosphorIconsRegular.lightning),
                        label: Text(s.connectBtn),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: state.isLoading ? null : _saveDirectDraft,
                      icon: const Icon(PhosphorIconsRegular.bookmarkSimple),
                      label: Text(s.saveConfigBtn),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: state.isLoading
                      ? null
                      : () => context.read<AppState>().connectDemo(),
                  icon: const Icon(PhosphorIconsRegular.flask),
                  label: Text(s.viewMockDemoBtn),
                ),
              ],
            ),
          ),
        ),
      ],
        ),
      ),
    );
  }
}
