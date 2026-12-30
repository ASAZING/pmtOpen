import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../l10n/app_strings.dart';
import '../../theme/app_tokens.dart';

/// Record inspector that renders as a side panel on medium/expanded screens
/// or as a modal bottom sheet on compact screens.
class RecordInspectorPanel extends StatelessWidget {
  final Map<String, dynamic> row;
  final AppStrings strings;
  final VoidCallback onClose;
  final VoidCallback? onEdit;
  final bool isBottomSheet;

  const RecordInspectorPanel({
    super.key,
    required this.row,
    required this.strings,
    required this.onClose,
    this.onEdit,
    this.isBottomSheet = false,
  });

  static Future<void> showBottomSheet(
    BuildContext context, {
    required Map<String, dynamic> row,
    required AppStrings strings,
    VoidCallback? onEdit,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (_, _) => RecordInspectorPanel(
          row: row,
          strings: strings,
          isBottomSheet: true,
          onClose: () => Navigator.of(ctx).pop(),
          onEdit: onEdit == null
              ? null
              : () {
                  Navigator.of(ctx).pop();
                  onEdit();
                },
        ),
      ),
    );
  }

  void _copy(BuildContext context, String text) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(strings.copiedToClipboardMsg),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  String _prettyJson(dynamic value) {
    try {
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(value);
    } catch (_) {
      return value.toString();
    }
  }

  Map<String, dynamic>? _tryParseMetadata() {
    final raw = row['metadata'] ?? row['meta'] ?? row['payload'];
    if (raw == null) return null;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final jsonString = _prettyJson(row);
    final actor = row['actor'] ?? row['user'] ?? row['email'] ?? row['customer'];
    final timestamp =
        row['created_at'] ?? row['updated_at'] ?? row['timestamp'];
    final metadataMap = _tryParseMetadata();

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppTokens.hairline(context), width: 0.8),
            ),
          ),
          child: Row(
            children: [
              PhosphorIcon(
                PhosphorIconsDuotone.bracketsCurly,
                size: 19,
                color: AppTokens.accent(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.recordDetailsTitle,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onEdit != null)
                IconButton(
                  tooltip: strings.editRowBtn,
                  icon: const Icon(PhosphorIconsRegular.pencilSimple, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onEdit,
                ),
              IconButton(
                tooltip: strings.copyJsonBtn,
                icon: const Icon(PhosphorIconsRegular.copySimple, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: () => _copy(context, jsonString),
              ),
              IconButton(
                tooltip: strings.closeTooltip,
                icon: const Icon(PhosphorIconsRegular.x, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: onClose,
              ),
            ],
          ),
        ),
        Expanded(
          child: CupertinoScrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (actor != null || timestamp != null) ...[
                    _SectionBox(
                      children: [
                        if (actor != null)
                          _KeyValueTile(
                            label: strings.auditActorSectionLabel,
                            value: actor.toString(),
                            mono: true,
                            onTap: () => _copy(context, actor.toString()),
                          ),
                        if (actor != null && timestamp != null)
                          Divider(
                            color: AppTokens.hairline(context),
                            height: 14,
                          ),
                        if (timestamp != null)
                          _KeyValueTile(
                            label: strings.timestampSectionLabel,
                            value: timestamp.toString(),
                            mono: true,
                            onTap: () => _copy(context, timestamp.toString()),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (metadataMap != null) ...[
                    _SectionHeader(title: strings.metadataSectionLabel),
                    const SizedBox(height: 6),
                    _SectionBox(
                      children: metadataMap.entries.map((e) {
                        final valStr = e.value is Map || e.value is List
                            ? jsonEncode(e.value)
                            : '${e.value}';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: _KeyValueTile(
                            label: e.key,
                            value: valStr,
                            mono: true,
                            onTap: () => _copy(context, valStr),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _SectionHeader(title: strings.fieldsSectionLabel),
                  const SizedBox(height: 6),
                  _SectionBox(
                    children: row.entries.map((e) {
                      final valStr = e.value == null ? 'NULL' : '${e.value}';
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _KeyValueTile(
                          label: e.key,
                          value: valStr,
                          mono: true,
                          isNull: e.value == null,
                          onTap: () => _copy(context, valStr),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _SectionHeader(title: strings.jsonSectionLabel),
                      ),
                      TextButton.icon(
                        onPressed: () => _copy(context, jsonString),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        icon: const Icon(PhosphorIconsRegular.copy, size: 14),
                        label: Text(
                          strings.copyJsonBtn,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    onTap: () => _copy(context, jsonString),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTokens.bg(context),
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        border: Border.all(
                          color: AppTokens.hairline(context),
                          width: 0.8,
                        ),
                      ),
                      child: SelectableText(
                        jsonString,
                        style: AppTokens.monoStyle(context, fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );

    if (isBottomSheet) {
      return Container(
        decoration: BoxDecoration(
          color: AppTokens.surface(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppTokens.surface(context),
        border: Border(
          left: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
      ),
      child: content,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  final List<Widget> children;

  const _SectionBox({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTokens.surfaceElevated(context),
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppTokens.hairline(context), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _KeyValueTile extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;
  final bool isNull;
  final VoidCallback onTap;

  const _KeyValueTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.mono = false,
    this.isNull = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 100,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                style: mono
                    ? AppTokens.monoStyle(
                        context,
                        fontSize: 12,
                        color: isNull
                            ? theme.colorScheme.outline
                            : theme.colorScheme.onSurface,
                      )
                    : TextStyle(
                        fontSize: 12.5,
                        color: isNull
                            ? theme.colorScheme.outline
                            : theme.colorScheme.onSurface,
                      ),
              ),
            ),
            Icon(
              PhosphorIconsRegular.copy,
              size: 12,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}
