import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';

/// Full database schema explorer showing all tables, columns, foreign-key
/// relationships, and an interactive pan-and-zoom ER diagram.
class FullSchemaSheet extends StatefulWidget {
  const FullSchemaSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const FullSchemaSheet(),
    );
  }

  @override
  State<FullSchemaSheet> createState() => _FullSchemaSheetState();
}

class _FullSchemaSheetState extends State<FullSchemaSheet> {
  int _tab = 0;
  String _query = '';
  bool _loading = true;
  String? _error;
  Map<String, List<ColumnInfo>> _columns = const {};
  List<ForeignKeyInfo> _foreignKeys = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await context.read<AppState>().loadFullDatabaseSchema();
      if (!mounted) return;
      setState(() {
        _columns = res.columns;
        _foreignKeys = res.foreignKeys;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final theme = Theme.of(context);
    final tables = state.tables;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.account_tree_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.fullSchemaTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (!_loading && _error == null)
                        Text(
                          s.tablesAndRelationsSummary(
                            tables.length,
                            _foreignKeys.length,
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: _tab,
                children: {
                  0: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(s.schemaTabTables),
                  ),
                  1: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(s.schemaTabRelations),
                  ),
                  2: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(s.schemaTabDiagram),
                  ),
                },
                onValueChanged: (v) {
                  if (v != null) setState(() => _tab = v);
                },
              ),
            ),
            if (_tab != 2) ...[
              const SizedBox(height: 10),
              TextField(
                decoration: InputDecoration(
                  hintText: s.searchTableHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              ),
            ],
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Text(
                            _error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        )
                      : switch (_tab) {
                          0 => _buildTablesList(tables, scrollCtrl),
                          1 => _buildRelationsList(scrollCtrl),
                          _ => _buildDiagram(tables),
                        },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTablesList(List<TableInfo> tables, ScrollController scrollCtrl) {
    final theme = Theme.of(context);
    final filtered = _query.isEmpty
        ? tables
        : tables.where((t) {
            if (t.qualifiedName.toLowerCase().contains(_query)) return true;
            final cols = _columns[t.qualifiedName] ?? const [];
            return cols.any((c) => c.name.toLowerCase().contains(_query));
          }).toList();

    if (filtered.isEmpty) {
      return Center(child: Text(context.read<AppState>().strings.noMatchingTables));
    }

    return ListView.builder(
      controller: scrollCtrl,
      itemCount: filtered.length,
      itemBuilder: (_, idx) {
        final t = filtered[idx];
        final cols = _columns[t.qualifiedName] ?? const [];
        final fks = _foreignKeys
            .where((fk) => fk.qualifiedFromTable == t.qualifiedName || fk.fromTable == t.name)
            .toList();

        return Card(
          child: ExpansionTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: Text(
              t.qualifiedName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${cols.length} cols${fks.isNotEmpty ? ' · ${fks.length} FK' : ''}',
            ),
            children: cols.map((col) {
              final fkMatch = fks.where((f) => f.fromColumn == col.name).toList();
              return ListTile(
                dense: true,
                leading: Icon(
                  col.isPrimaryKey
                      ? Icons.vpn_key
                      : (fkMatch.isNotEmpty
                          ? Icons.link
                          : Icons.view_column_outlined),
                  size: 16,
                  color: col.isPrimaryKey
                      ? theme.colorScheme.primary
                      : (fkMatch.isNotEmpty
                          ? theme.colorScheme.tertiary
                          : theme.colorScheme.onSurfaceVariant),
                ),
                title: Text(
                  col.name,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    col.dataType,
                    col.isNullable ? 'NULL' : 'NOT NULL',
                    if (fkMatch.isNotEmpty)
                      '→ ${fkMatch.first.toTable}.${fkMatch.first.toColumn}',
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: col.isPrimaryKey
                    ? Chip(
                        label: const Text('PK', style: TextStyle(fontSize: 10)),
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      )
                    : null,
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildRelationsList(ScrollController scrollCtrl) {
    final s = context.read<AppState>().strings;
    final filtered = _query.isEmpty
        ? _foreignKeys
        : _foreignKeys.where((fk) {
            final hay =
                '${fk.fromTable} ${fk.fromColumn} ${fk.toTable} ${fk.toColumn} ${fk.constraintName}'
                    .toLowerCase();
            return hay.contains(_query);
          }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            s.noForeignKeysFound,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: scrollCtrl,
      itemCount: filtered.length,
      itemBuilder: (_, idx) {
        final fk = filtered[idx];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.link),
            title: Text(
              '${fk.fromTable}.${fk.fromColumn}  →  ${fk.toTable}.${fk.toColumn}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              fk.constraintName,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDiagram(List<TableInfo> tables) {
    final theme = Theme.of(context);
    if (tables.isEmpty) {
      return const SizedBox.shrink();
    }

    const cardWidth = 190.0;
    const cardHeight = 140.0;
    const gapX = 56.0;
    const gapY = 48.0;
    final colsCount = math.max(2, math.sqrt(tables.length).ceil());
    final rowsCount = (tables.length / colsCount).ceil();
    final canvasWidth = colsCount * (cardWidth + gapX) + 48;
    final canvasHeight = rowsCount * (cardHeight + gapY) + 48;

    final positions = <String, Rect>{};
    for (var i = 0; i < tables.length; i++) {
      final colIdx = i % colsCount;
      final rowIdx = i ~/ colsCount;
      final left = 24.0 + colIdx * (cardWidth + gapX);
      final top = 24.0 + rowIdx * (cardHeight + gapY);
      final rect = Rect.fromLTWH(left, top, cardWidth, cardHeight);
      positions[tables[i].qualifiedName] = rect;
      positions[tables[i].name] = rect;
    }

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: InteractiveViewer(
        constrained: false,
        boundaryMargin: const EdgeInsets.all(80),
        minScale: 0.4,
        maxScale: 2.2,
        child: SizedBox(
          width: canvasWidth,
          height: canvasHeight,
          child: Stack(
            children: [
              CustomPaint(
                size: Size(canvasWidth, canvasHeight),
                painter: _RelationPainter(
                  foreignKeys: _foreignKeys,
                  positions: positions,
                  lineColor: theme.colorScheme.primary,
                ),
              ),
              ...tables.map((t) {
                final rect = positions[t.qualifiedName]!;
                final cols = _columns[t.qualifiedName] ?? const [];
                final fkCols = _foreignKeys
                    .where((f) =>
                        f.qualifiedFromTable == t.qualifiedName ||
                        f.fromTable == t.name)
                    .map((f) => f.fromColumn)
                    .toSet();
                return Positioned(
                  left: rect.left,
                  top: rect.top,
                  width: rect.width,
                  height: rect.height,
                  child: Card(
                    elevation: 3,
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              t.name,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: theme.colorScheme.onPrimaryContainer,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: ListView(
                              padding: EdgeInsets.zero,
                              children: cols.take(6).map((c) {
                                final isFk = fkCols.contains(c.name);
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 1),
                                  child: Row(
                                    children: [
                                      Icon(
                                        c.isPrimaryKey
                                            ? Icons.vpn_key
                                            : (isFk
                                                ? Icons.link
                                                : Icons.circle_outlined),
                                        size: 11,
                                        color: c.isPrimaryKey
                                            ? theme.colorScheme.primary
                                            : (isFk
                                                ? theme.colorScheme.tertiary
                                                : theme.colorScheme.outline),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          c.name,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _RelationPainter extends CustomPainter {
  final List<ForeignKeyInfo> foreignKeys;
  final Map<String, Rect> positions;
  final Color lineColor;

  _RelationPainter({
    required this.foreignKeys,
    required this.positions,
    required this.lineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor.withValues(alpha: 0.7)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;

    for (final fk in foreignKeys) {
      final fromRect =
          positions[fk.qualifiedFromTable] ?? positions[fk.fromTable];
      final toRect = positions[fk.qualifiedToTable] ?? positions[fk.toTable];
      if (fromRect == null || toRect == null) continue;

      final start = fromRect.center;
      final end = toRect.center;
      final midX = (start.dx + end.dx) / 2;

      final path = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(midX, start.dy, midX, end.dy, end.dx, end.dy);

      canvas.drawPath(path, paint);
      canvas.drawCircle(start, 4, dotPaint);
      canvas.drawCircle(end, 4, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _RelationPainter oldDelegate) =>
      oldDelegate.foreignKeys != foreignKeys ||
      oldDelegate.positions != positions;
}
