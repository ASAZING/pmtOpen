import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../models/db_types.dart';

/// Exception thrown by Teleport login, discovery, or tunnel operations.
class TeleportException implements Exception {
  final String message;
  const TeleportException(this.message);

  @override
  String toString() => message;
}

/// Abstraction over Teleport authentication and local DB `--tunnel` management.
///
/// On Android, delegates to the native Go `teleport_bridge.aar` via
/// [MethodChannel]. On desktop (Linux/macOS/Windows), uses the local `tsh` CLI.
abstract class TeleportBridge {
  Future<TeleportSession?> getStatus();

  Future<TeleportSession> login({
    required String proxy,
    required String username,
    required String password,
    required String otpCode,
  });

  Future<List<TeleportDatabase>> listDatabases();

  Future<TeleportTunnel> startTunnel({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  });

  Future<TeleportTunnel> startSshTunnel({
    required String sshUser,
    required String sshNode,
    required String remoteHost,
    required int remotePort,
    required DbEngine engine,
    required String dbUser,
    required String dbName,
  });

  Future<void> stopTunnel(int localPort);
  Future<void> stopAllTunnels();
  Future<void> logout();

  static TeleportBridge create() {
    if (Platform.isAndroid) {
      return MethodChannelTeleportBridge();
    }
    return CliTeleportBridge();
  }
}

/// Android implementation calling Kotlin -> Go (`gomobile` AAR) over MethodChannel.
class MethodChannelTeleportBridge implements TeleportBridge {
  static const MethodChannel _channel = MethodChannel('com.openpsg/teleport');

  @override
  Future<TeleportSession?> getStatus() async {
    try {
      final raw = await _channel.invokeMethod<String>('status');
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final session = TeleportSession.fromJson(json);
      return session.active ? session : null;
    } on PlatformException catch (e) {
      throw TeleportException(e.message ?? 'Error al consultar estado de Teleport');
    }
  }

  @override
  Future<TeleportSession> login({
    required String proxy,
    required String username,
    required String password,
    required String otpCode,
  }) async {
    try {
      final raw = await _channel.invokeMethod<String>('login', {
        'proxy': proxy.trim(),
        'username': username.trim(),
        'password': password,
        'otpCode': otpCode.trim(),
      });
      if (raw == null || raw.isEmpty) {
        throw const TeleportException('Respuesta vacía al autenticar con Teleport');
      }
      return TeleportSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on PlatformException catch (e) {
      throw TeleportException(e.message ?? 'Error de autenticación en Teleport');
    }
  }

  @override
  Future<List<TeleportDatabase>> listDatabases() async {
    try {
      final raw = await _channel.invokeMethod<String>('listDatabases');
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => TeleportDatabase.fromJson(e as Map<String, dynamic>))
          .toList();
    } on PlatformException catch (e) {
      throw TeleportException(e.message ?? 'Error al listar bases de datos');
    }
  }

  @override
  Future<TeleportTunnel> startTunnel({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  }) async {
    try {
      final port = await _channel.invokeMethod<int>('startTunnel', {
        'dbName': database.name,
        'dbUser': dbUser,
        'dbSchemaName': dbName,
        'protocol': database.protocol,
      });
      if (port == null || port <= 0) {
        throw const TeleportException('No se pudo abrir el puerto local del túnel');
      }
      return TeleportTunnel(
        dbName: database.name,
        dbUser: dbUser,
        database: dbName,
        localPort: port,
        protocol: database.protocol,
      );
    } on PlatformException catch (e) {
      throw TeleportException(e.message ?? 'Error al iniciar túnel Teleport');
    }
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
    try {
      final port = await _channel.invokeMethod<int>('startSshTunnel', {
        'sshUser': sshUser.trim(),
        'sshNode': sshNode.trim(),
        'remoteHost': remoteHost.trim(),
        'remotePort': remotePort,
      });
      if (port == null || port <= 0) {
        throw const TeleportException('No se pudo abrir el puerto local del túnel SSH');
      }
      return TeleportTunnel(
        dbName: '$sshUser@$sshNode',
        dbUser: dbUser,
        database: dbName,
        localPort: port,
        protocol: engine.name,
      );
    } on PlatformException catch (e) {
      throw TeleportException(e.message ?? 'Error al iniciar túnel SSH Teleport');
    }
  }

  @override
  Future<void> stopTunnel(int localPort) async {
    await _channel.invokeMethod<void>('stopTunnel', {'localPort': localPort});
  }

  @override
  Future<void> stopAllTunnels() async {
    await _channel.invokeMethod<void>('stopAllTunnels');
  }

  @override
  Future<void> logout() async {
    await _channel.invokeMethod<void>('logout');
  }
}

/// Desktop fallback implementation using the `tsh` CLI (`tsh proxy db --tunnel`).
class CliTeleportBridge implements TeleportBridge {
  final Map<int, Process> _tunnels = {};

  @override
  Future<TeleportSession?> getStatus() async {
    final res = await Process.run('tsh', ['status', '--format=json']);
    if (res.exitCode != 0) return null;
    final out = res.stdout.toString().trim();
    if (out.isEmpty) return null;

    final json = jsonDecode(out) as Map<String, dynamic>;
    final active = json['active'] as Map<String, dynamic>?;
    if (active == null) return null;

    return TeleportSession(
      proxy: (active['cluster'] ?? '').toString(),
      username: (active['username'] ?? '').toString(),
      cluster: (active['cluster'] ?? '').toString(),
      validUntil: active['valid_until'] != null
          ? DateTime.tryParse(active['valid_until'].toString())
          : null,
      active: true,
    );
  }

  @override
  Future<TeleportSession> login({
    required String proxy,
    required String username,
    required String password,
    required String otpCode,
  }) async {
    final existing = await getStatus();
    if (existing != null && existing.active) {
      return existing;
    }
    throw const TeleportException(
      'En escritorio ejecuta `tsh login --proxy=<proxy> --user=<user>` en la terminal '
      'o usa Android con el puente Go compilado.',
    );
  }

  @override
  Future<List<TeleportDatabase>> listDatabases() async {
    final res = await Process.run('tsh', ['db', 'ls', '--format=json']);
    if (res.exitCode != 0) {
      throw TeleportException(res.stderr.toString().trim());
    }
    final out = res.stdout.toString().trim();
    if (out.isEmpty) return const [];
    final decoded = jsonDecode(out) as List<dynamic>;
    return decoded
        .map((e) => TeleportDatabase.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<int> _findFreePort() async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close();
    return port;
  }

  @override
  Future<TeleportTunnel> startTunnel({
    required TeleportDatabase database,
    required String dbUser,
    required String dbName,
  }) async {
    final port = await _findFreePort();
    final args = [
      'proxy',
      'db',
      '--tunnel',
      '--port=$port',
      '--db-user=$dbUser',
      if (dbName.isNotEmpty) '--db-name=$dbName',
      database.name,
    ];

    final proc = await Process.start('tsh', args);
    _tunnels[port] = proc;

    // Wait briefly for the local port to start listening.
    final deadline = DateTime.now().add(const Duration(seconds: 12));
    while (DateTime.now().isBefore(deadline)) {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 300),
        );
        socket.destroy();
        return TeleportTunnel(
          dbName: database.name,
          dbUser: dbUser,
          database: dbName,
          localPort: port,
          protocol: database.protocol,
        );
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }

    proc.kill();
    _tunnels.remove(port);
    throw const TeleportException('Tiempo de espera agotado abriendo túnel tsh');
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
    final port = await _findFreePort();
    final proc = await Process.start('tsh', [
      'ssh',
      '-N',
      '-L',
      '$port:$remoteHost:$remotePort',
      '$sshUser@$sshNode',
    ]);
    _tunnels[port] = proc;

    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          port,
          timeout: const Duration(milliseconds: 300),
        );
        socket.destroy();
        return TeleportTunnel(
          dbName: '$sshUser@$sshNode',
          dbUser: dbUser,
          database: dbName,
          localPort: port,
          protocol: engine.name,
        );
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }

    proc.kill();
    _tunnels.remove(port);
    throw const TeleportException('Tiempo de espera agotado abriendo túnel SSH tsh');
  }

  @override
  Future<void> stopTunnel(int localPort) async {
    final proc = _tunnels.remove(localPort);
    proc?.kill();
  }

  @override
  Future<void> stopAllTunnels() async {
    for (final proc in _tunnels.values) {
      proc.kill();
    }
    _tunnels.clear();
  }

  @override
  Future<void> logout() async {
    await stopAllTunnels();
    await Process.run('tsh', ['logout']);
  }
}
