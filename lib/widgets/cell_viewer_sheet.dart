import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_tokens.dart';

/// Modal bottom sheet showing full cell text or pretty-printed JSON with copy.
class CellViewerSheet extends StatelessWidget {
  final String columnName;
  final dynamic value;

  const CellViewerSheet({
    super.key,
    required this.columnName,
    required this.value,
  });

  static Future<void> show(
    BuildContext context, {
    required String columnName,
    required dynamic value,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CellViewerSheet(columnName: columnName, value: value),
    );
  }

  String _formatDisplay(dynamic raw) {
    if (raw == null) return 'NULL';
    if (raw is Map || raw is List) {
      return const JsonEncoder.withIndent('  ').convert(raw);
    }
    final str = raw.toString();
    final trimmed = str.trim();
    if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
        (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
      try {
        final decoded = jsonDecode(trimmed);
        return const JsonEncoder.withIndent('  ').convert(decoded);
      } catch (_) {
        // Not valid JSON; display raw text.
      }
    }
    return str;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    final formatted = _formatDisplay(value);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                PhosphorIcon(
                  PhosphorIconsDuotone.fileText,
                  color: AppTokens.accent(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        columnName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        s.cellDetailTitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: formatted));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(s.copiedToClipboardMsg)),
                    );
                  },
                  icon: const Icon(PhosphorIconsRegular.copy, size: 16),
                  label: Text(s.copyBtn),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(PhosphorIconsRegular.x, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: SingleChildScrollView(
                  controller: scrollCtrl,
                  child: SelectableText(
                    formatted,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
