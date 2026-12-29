import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';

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
  bool _useSsl = false;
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

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Conectar a ${db.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Motor: ${db.engine.displayName} · Modo --tunnel local',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dbUserCtrl,
              decoration: const InputDecoration(
                labelText: 'Usuario de BD (--db-user)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dbNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nombre de BD (--db-name)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Abrir túnel y conectar'),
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
      useSsl: _useSsl,
    );

    try {
      await context.read<AppState>().connectDirect(config);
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('pmtOpen'),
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
                    children: const {
                      0: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Teleport (--tunnel)',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      1: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'Conexión directa',
                          style: TextStyle(fontWeight: FontWeight.w600),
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
                    'Login de Teleport',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<bool>(
                      groupValue: _use2fa,
                      children: const {
                        true: Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Text('Con 2FA (TOTP)'),
                        ),
                        false: Padding(
                          padding: EdgeInsets.symmetric(vertical: 7),
                          child: Text('Solo contraseña'),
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
                    decoration: const InputDecoration(
                      labelText: 'Proxy (--proxy)',
                      hintText: 'teleport.example.com',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tpUserCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Usuario Teleport (--user)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _tpPassCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (_use2fa) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _otpCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        labelText: 'Código 2FA (Google Authenticator)',
                        border: OutlineInputBorder(),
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
                        : const Icon(Icons.login),
                    label: const Text('Iniciar sesión en Teleport'),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.verified_user, color: Colors.green),
              title: Text('${session.username} @ ${session.cluster}'),
              subtitle: Text('Proxy: ${session.proxy}'),
              trailing: Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: 'Actualizar BDs',
                    icon: const Icon(Icons.refresh),
                    onPressed: state.isLoading
                        ? null
                        : state.refreshTeleportDatabases,
                  ),
                  IconButton(
                    tooltip: 'Cerrar sesión Teleport',
                    icon: const Icon(Icons.logout),
                    onPressed: state.isLoading
                        ? null
                        : () async {
                            final ok = await showCupertinoDialog<bool>(
                              context: context,
                              builder: (ctx) => CupertinoAlertDialog(
                                title: const Text('Cerrar sesión de Teleport'),
                                content: const Text(
                                  'Tendrás que volver a ingresar tu contraseña y código 2FA.',
                                ),
                                actions: [
                                  CupertinoDialogAction(
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(false),
                                    child: const Text('Cancelar'),
                                  ),
                                  CupertinoDialogAction(
                                    isDestructiveAction: true,
                                    onPressed: () =>
                                        Navigator.of(ctx).pop(true),
                                    child: const Text('Cerrar sesión'),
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
              children: const {
                0: Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Text('Túnel DB (--tunnel)'),
                ),
                1: Padding(
                  padding: EdgeInsets.symmetric(vertical: 7),
                  child: Text('Túnel SSH (-L)'),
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
                      'Túnel DB Teleport (--tunnel, sin contraseña)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Equivale a: tsh proxy db --tunnel --db-user=... --db-name=... <db>',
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
                      decoration: const InputDecoration(
                        labelText: 'Recurso DB Teleport',
                        hintText: 'my-postgres-db',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tpDbUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuario BD (--db-user)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _tpDbNameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Base de datos (--db-name)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: state.isLoading ? null : _connectManualTeleportDb,
                      icon: state.isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.vpn_key),
                      label: const Text('Conectar con Teleport (--tunnel)'),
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
                      'Túnel SSH (-L) a RDS / Host remoto',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Equivale a: tsh ssh -N -L <local>:<host>:<puerto> <user>@<nodo>',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _sshUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuario SSH',
                              hintText: 'dev',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _sshNodeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nodo SSH',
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
                            decoration: const InputDecoration(
                              labelText: 'Host remoto BD',
                              hintText: 'xxx.rds.amazonaws.com',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _remotePortCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Puerto',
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
                            decoration: const InputDecoration(
                              labelText: 'Base de datos',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _sshDbUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuario BD',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _sshDbPassCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Contraseña BD',
                      ),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Usar SSL/TLS hacia BD'),
                      value: _sshUseSsl,
                      onChanged: (v) => setState(() => _sshUseSsl = v),
                    ),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: state.isLoading ? null : _connectSshTunnel,
                      icon: state.isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.lan),
                      label: const Text('Abrir túnel SSH y conectar'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Bases de datos Teleport (${state.teleportDatabases.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (state.teleportDatabases.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('No se encontraron bases de datos en este clúster.'),
              ),
            )
          else
            ...state.teleportDatabases.map(
              (db) => Card(
                child: ListTile(
                  leading: Icon(
                    db.engine == DbEngine.postgres
                        ? Icons.dns
                        : Icons.table_chart,
                  ),
                  title: Text(db.name),
                  subtitle: Text(
                    '${db.engine.displayName} · ${db.uri}'
                    '${db.description.isNotEmpty ? "\n${db.description}" : ""}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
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
                        decoration: const InputDecoration(
                          labelText: 'Puerto',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _dbCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Base de datos',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _userCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Usuario',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña',
                    border: OutlineInputBorder(),
                  ),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Usar SSL/TLS'),
                  value: _useSsl,
                  onChanged: (v) => setState(() => _useSsl = v),
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: state.isLoading ? null : _connectDirect,
                  icon: state.isLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.bolt),
                  label: const Text('Conectar'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: state.isLoading
                      ? null
                      : () => context.read<AppState>().connectDemo(),
                  icon: const Icon(Icons.science_outlined),
                  label: const Text('Ver datos Mock (Demo)'),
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
