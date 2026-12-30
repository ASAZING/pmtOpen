import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../l10n/app_strings.dart';
import '../../models/db_types.dart';
import '../../theme/app_tokens.dart';
import '../cell_viewer_sheet.dart';

/// Fixed-header, horizontally and vertically scrollable data grid with
/// semantic translucent chips, tabular monospace metrics, and Cupertino scrollbars.
class AuditDataGrid extends StatefulWidget {
  final QueryResult result;
  final AppStrings strings;
  final String? orderBy;
  final bool ascending;
  final Map<String, dynamic>? selectedRow;
  final ValueChanged<String>? onSort;
  final ValueChanged<Map<String, dynamic>>? onRowTap;

  const AuditDataGrid({
    super.key,
    required this.result,
    required this.strings,
    this.orderBy,
    this.ascending = true,
    this.selectedRow,
    this.onSort,
    this.onRowTap,
  });

  @override
  State<AuditDataGrid> createState() => _AuditDataGridState();
}

class _AuditDataGridState extends State<AuditDataGrid> {
  final _verticalCtrl = ScrollController();
  final _horizontalCtrl = ScrollController();

  @override
  void dispose() {
    _verticalCtrl.dispose();
    _horizontalCtrl.dispose();
    super.dispose();
  }

  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final _timestampRegex = RegExp(r'^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}');

  double _columnWidth(String col) {
    final lower = col.toLowerCase();
    if (lower == 'id' || lower.endsWith('_id')) return 148;
    if (lower == 'action' || lower == 'status' || lower == 'active') return 112;
    if (lower == 'entity' || lower == 'role') return 116;
    if (lower == 'metadata' || lower == 'notes' || lower == 'email') return 220;
    if (lower.contains('created') ||
        lower.contains('updated') ||
        lower.contains('timestamp')) {
      return 172;
    }
    return 154;
  }

  @override
  Widget build(BuildContext context) {
    final cols = widget.result.columns;
    final rows = widget.result.rows;

    if (cols.isEmpty) {
      return Center(
        child: Text(
          widget.strings.queryExecutedRows(widget.result.affectedRows ?? 0),
        ),
      );
    }

    if (rows.isEmpty) {
      return Center(
        child: Text(
          widget.strings.noRowsToShow,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      );
    }

    final totalWidth = cols.fold<double>(0, (sum, c) => sum + _columnWidth(c));

    return LayoutBuilder(
      builder: (context, constraints) {
        final gridWidth =
            totalWidth < constraints.maxWidth ? constraints.maxWidth : totalWidth;

        return CupertinoScrollbar(
          controller: _horizontalCtrl,
          thumbVisibility: false,
          child: SingleChildScrollView(
            controller: _horizontalCtrl,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: gridWidth,
              height: constraints.maxHeight,
              child: Column(
                children: [
                  _buildHeaderRow(context, cols),
                  Expanded(
                    child: CupertinoScrollbar(
                      controller: _verticalCtrl,
                      child: ListView.builder(
                        controller: _verticalCtrl,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: rows.length,
                        itemBuilder: (context, index) =>
                            _buildDataRow(context, cols, rows[index]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeaderRow(BuildContext context, List<String> cols) {
    final theme = Theme.of(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTokens.surfaceElevated(context),
        border: Border(
          bottom: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
      ),
      child: Row(
        children: cols.map((col) {
          final isSorted = widget.orderBy == col;
          return SizedBox(
            width: _columnWidth(col),
            child: InkWell(
              onTap: widget.onSort == null
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      widget.onSort!(col);
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        col,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                          color: isSorted
                              ? AppTokens.accent(context)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isSorted)
                      Icon(
                        widget.ascending
                            ? PhosphorIconsRegular.arrowUp
                            : PhosphorIconsRegular.arrowDown,
                        size: 13,
                        color: AppTokens.accent(context),
                      ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDataRow(
    BuildContext context,
    List<String> cols,
    Map<String, dynamic> row,
  ) {
    final isSelected = identical(widget.selectedRow, row) ||
        (widget.selectedRow != null &&
            widget.selectedRow.toString() == row.toString());

    return Material(
      color: isSelected
          ? AppTokens.accent(context).withValues(alpha: 0.12)
          : AppTokens.surface(context),
      child: InkWell(
        onTap: widget.onRowTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onRowTap!(row);
              },
        child: Container(
          height: 46,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppTokens.hairline(context), width: 0.8),
            ),
          ),
          child: Row(
            children: cols.map((col) {
              final val = row[col];
              return SizedBox(
                width: _columnWidth(col),
                child: GestureDetector(
                  onLongPress: () => CellViewerSheet.show(
                    context,
                    columnName: col,
                    value: val,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _buildCellValue(context, col, val),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildCellValue(BuildContext context, String col, dynamic val) {
    if (val == null) {
      return Text(
        'NULL',
        style: AppTokens.monoStyle(
          context,
          fontSize: 11.5,
          color: Theme.of(context).colorScheme.outline,
        ).copyWith(fontStyle: FontStyle.italic),
      );
    }

    if (val is bool) {
      return _SemanticChip(
        label: val.toString(),
        color: val ? AppTokens.semanticGreen : AppTokens.semanticRed,
      );
    }

    final str = val.toString();
    final upper = str.toUpperCase();
    final lowerCol = col.toLowerCase();

    if (lowerCol == 'action' || upper == 'CREATE' || upper == 'UPDATE' || upper == 'DELETE') {
      final color = switch (upper) {
        'CREATE' => AppTokens.semanticGreen,
        'UPDATE' => AppTokens.semanticAmber,
        'DELETE' => AppTokens.semanticRed,
        _ => AppTokens.accent(context),
      };
      return _SemanticChip(label: upper, color: color);
    }

    if (lowerCol == 'entity' ||
        str == 'User' ||
        str == 'Office' ||
        str == 'Shipment') {
      final color = switch (str) {
        'User' => AppTokens.accent(context),
        'Office' => AppTokens.semanticCyan,
        'Shipment' => AppTokens.semanticAmber,
        _ => AppTokens.accent(context),
      };
      return _SemanticChip(label: str, color: color);
    }

    final isMono = val is num ||
        lowerCol == 'id' ||
        lowerCol.endsWith('_id') ||
        _uuidRegex.hasMatch(str) ||
        _timestampRegex.hasMatch(str);

    if (isMono) {
      return Text(
        str,
        style: AppTokens.monoStyle(context, fontSize: 12),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Text(
      str,
      style: const TextStyle(fontSize: 12.5),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class _SemanticChip extends StatelessWidget {
  final String label;
  final Color color;

  const _SemanticChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
