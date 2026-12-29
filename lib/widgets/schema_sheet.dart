import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';

/// Modal bottom sheet displaying table column metadata (type, PK, nullable, default).
class SchemaSheet extends StatelessWidget {
  final TableInfo table;
  final List<ColumnInfo> columns;

  const SchemaSheet({
    super.key,
    required this.table,
    required this.columns,
  });

  static Future<void> show(
    BuildContext context, {
    required TableInfo table,
    required List<ColumnInfo> columns,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SchemaSheet(table: table, columns: columns),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.schema_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.schemaTitle(table.qualifiedName),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                itemCount: columns.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, idx) {
                  final col = columns[idx];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      col.isPrimaryKey
                          ? Icons.vpn_key
                          : Icons.view_column_outlined,
                      size: 18,
                      color: col.isPrimaryKey
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    title: Text(
                      col.name,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      [
                        col.dataType,
                        col.isNullable ? 'NULL' : 'NOT NULL',
                        if (col.defaultValue != null)
                          'default: ${col.defaultValue}',
                      ].join(' · '),
                    ),
                    trailing: col.isPrimaryKey
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'PK',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                            ),
                          )
                        : null,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
