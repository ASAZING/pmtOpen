import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_tokens.dart';

/// Modal bottom sheet for browsing executed SQL queries and favorites.
class SqlHistorySheet extends StatefulWidget {
  final void Function(String sql) onSelectSql;

  const SqlHistorySheet({super.key, required this.onSelectSql});

  static Future<void> show(
    BuildContext context, {
    required void Function(String sql) onSelectSql,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SqlHistorySheet(onSelectSql: onSelectSql),
    );
  }

  @override
  State<SqlHistorySheet> createState() => _SqlHistorySheetState();
}

class _SqlHistorySheetState extends State<SqlHistorySheet> {
  bool _favoritesOnly = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final items = _favoritesOnly
        ? state.sqlHistory.where((h) => h.isFavorite).toList()
        : state.sqlHistory;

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
                PhosphorIcon(
                  PhosphorIconsDuotone.clockCounterClockwise,
                  color: AppTokens.accent(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.sqlHistoryTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (state.sqlHistory.isNotEmpty)
                  TextButton(
                    onPressed: () => state.clearSqlHistory(),
                    child: Text(s.clearHistoryBtn),
                  ),
                IconButton(
                  icon: const Icon(PhosphorIconsRegular.x, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Row(
              children: [
                FilterChip(
                  label: Text(s.favoritesOnlyLabel),
                  selected: _favoritesOnly,
                  onSelected: (v) => setState(() => _favoritesOnly = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(s.noSqlHistory))
                  : ListView.builder(
                      controller: scrollCtrl,
                      itemCount: items.length,
                      itemBuilder: (_, idx) {
                        final item = items[idx];
                        return Card(
                          child: ListTile(
                            title: Text(
                              item.sql,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12.5,
                              ),
                            ),
                            onTap: () {
                              Navigator.of(context).pop();
                              widget.onSelectSql(item.sql);
                            },
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: s.favoriteTooltip,
                                  icon: Icon(
                                    item.isFavorite
                                        ? PhosphorIconsFill.star
                                        : PhosphorIconsRegular.star,
                                    color: item.isFavorite
                                        ? AppTokens.semanticAmber
                                        : null,
                                  ),
                                  onPressed: () =>
                                      state.toggleSqlFavorite(item.sql),
                                ),
                                IconButton(
                                  tooltip: s.deleteBtn,
                                  icon: const Icon(
                                    PhosphorIconsRegular.trash,
                                    size: 19,
                                  ),
                                  onPressed: () =>
                                      state.deleteSqlHistoryItem(item.sql),
                                ),
                              ],
                            ),
                          ),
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
