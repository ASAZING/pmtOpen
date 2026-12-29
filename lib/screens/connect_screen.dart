import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';

/// Connection screen supporting Teleport login (password + TOTP) and direct DB connections.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Teleport login controllers
  final _proxyCtrl = TextEditingController(text: 'ssh.asazing.com');
  final _tpUserCtrl = TextEditingController();
  final _tpPassCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  // Teleport SSH (-L) tunnel controllers
  final _sshUserCtrl = TextEditingController();
  final _sshNodeCtrl = TextEditingController();
  final _remoteHostCtrl = TextEditingController();
  final _remotePortCtrl = TextEditingController(text: '5432');
  DbEngine _sshDbEngine = DbEngine.postgres;
  final _sshDbNameCtrl = TextEditingController();
  final _sshDbUserCtrl = TextEditingController();
  final _sshDbPassCtrl = TextEditingController();
  bool _sshUseSsl = false;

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
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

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
    _tabController.dispose();
    _proxyCtrl.dispose();
    _tpUserCtrl.dispose();
    _tpPassCtrl.dispose();
    _otpCtrl.dispose();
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
        otpCode: _otpCtrl.text,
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
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.vpn_lock), text: 'Teleport (--tunnel)'),
            Tab(icon: Icon(Icons.storage), text: 'Conexión directa'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTeleportTab(state),
          _buildDirectTab(state),
        ],
      ),
    );
  }

  Widget _buildTeleportTab(AppState state) {
    final session = state.session;
    return ListView(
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
                    'Login de Teleport (2FA Google Authenticator)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _proxyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Proxy (--proxy)',
                      hintText: 'ssh.asazing.com',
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
                    onPressed: state.isLoading ? null : state.logoutTeleport,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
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
                            border: OutlineInputBorder(),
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
                            hintText: 'dev-sima-api01-sysbrazo',
                            border: OutlineInputBorder(),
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
                            border: OutlineInputBorder(),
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
                            border: OutlineInputBorder(),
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
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _sshDbUserCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Usuario BD',
                            border: OutlineInputBorder(),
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
                      border: OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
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
    );
  }

  Widget _buildDirectTab(AppState state) {
    return ListView(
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
                SwitchListTile(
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
              ],
            ),
          ),
        ),
      ],
    );
  }
}
