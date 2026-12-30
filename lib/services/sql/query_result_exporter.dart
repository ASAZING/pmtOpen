import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../models/db_types.dart';

/// Converts [QueryResult] to CSV or JSON and shares/copies it.
class QueryResultExporter {
  static const _channel = MethodChannel('com.openpsg/keepalive');

  static String toCsv(QueryResult result) {
    final buf = StringBuffer();
    buf.writeln(result.columns.map(_escapeCsv).join(','));
    for (final row in result.rows) {
      buf.writeln(
        result.columns.map((col) => _escapeCsv(row[col])).join(','),
      );
    }
    return buf.toString();
  }

  static String toJson(QueryResult result) {
    final sanitized = result.rows.map((row) {
      return {
        for (final col in result.columns) col: _jsonSafe(row[col]),
      };
    }).toList();
    return const JsonEncoder.withIndent('  ').convert(sanitized);
  }

  /// Strips directory separators and unsafe characters from an export file name.
  static String sanitizeFileName(String raw) {
    final base = raw.split(RegExp(r'[/\\]')).last;
    final cleaned = base
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceFirst(RegExp(r'^\.+'), '');
    if (cleaned.isEmpty) return 'export.txt';
    return cleaned.length > 120 ? cleaned.substring(0, 120) : cleaned;
  }

  /// Writes [content] to a temporary file and opens the native Android share
  /// sheet with `EXTRA_STREAM`, or copies to clipboard on desktop.
  /// Returns `true` if shared natively, `false` if copied to clipboard.
  static Future<bool> shareFile({
    required String content,
    required String fileName,
    required String mimeType,
  }) async {
    final safeName = sanitizeFileName(fileName);
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _channel.invokeMethod<void>('shareFile', {
          'content': content,
          'fileName': safeName,
          'mimeType': mimeType,
        });
        return true;
      } catch (e) {
        debugPrint('OpenPSG shareFile fallback to clipboard: $e');
      }
    }
    await Clipboard.setData(ClipboardData(text: content));
    return false;
  }

  static String _escapeCsv(dynamic value) {
    if (value == null) return '';
    final str = value.toString();
    if (str.contains(',') ||
        str.contains('"') ||
        str.contains('\n') ||
        str.contains('\r')) {
      return '"${str.replaceAll('"', '""')}"';
    }
    return str;
  }

  static dynamic _jsonSafe(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    if (value is DateTime) return value.toIso8601String();
    if (value is List || value is Map) return value;
    return value.toString();
  }
}
