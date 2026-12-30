import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../services/sql/query_result_exporter.dart';
import '../services/sql/sql_formatter.dart';
import '../state/app_state.dart';
import '../theme/app_tokens.dart';
import '../widgets/explorer/audit_data_grid.dart';
import '../widgets/explorer/bottom_nav_bar.dart';
import '../widgets/explorer/connection_header.dart';
import '../widgets/explorer/pagination_footer.dart';
import '../widgets/explorer/record_inspector_panel.dart';
import '../widgets/explorer/table_toolbar.dart';
import '../widgets/full_schema_sheet.dart';
import '../widgets/row_editor_sheet.dart';
import '../widgets/schema_sheet.dart';
import '../widgets/sql_editor_box.dart';
import '../widgets/sql_history_sheet.dart';

/// Main database explorer screen with responsive breakpoints (compact, medium,
/// expanded), fixed-header data grid, record inspector, and SQL console.
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  int _tabIndex = 0;
  String _searchQuery = '';
  String? _lastTableKey;
  Set<String>? _visibleColumns;
  Map<String, dynamic>? _selectedRow;

  final _searchCtrl = TextEditingController();
  final _sqlCtrl = TextEditingController();
  QueryResult? _sqlResult;
  String? _sqlError;
  bool _runningSql = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _sqlCtrl.dispose();
    super.dispose();
  }

  Future<void> _reconnect(AppState state) async {
    try {
      await state.reconnect();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.strings.reconnectedMsg)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  List<String> _effectiveColumns(List<String> allColumns) {
    final visible = _visibleColumns;
    if (visible == null) return allColumns;
    final filtered = allColumns.where(visible.contains).toList();
    return filtered.isEmpty ? allColumns : filtered;
  }

  Future<void> _openTablePicker(AppState state) async {
    final tables = state.tables;
    final s = state.strings;
    if (tables.isEmpty) return;

    final selected = await showModalBottomSheet<TableInfo>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final filtered = query.trim().isEmpty
                ? tables
                : tables
                    .where(
                      (t) => t.qualifiedName
                          .toLowerCase()
                          .contains(query.trim().toLowerCase()),
                    )
                    .toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.7,
              minChildSize: 0.4,
              maxChildSize: 0.92,
              builder: (_, scrollCtrl) => Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  16 + MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        PhosphorIcon(
                          PhosphorIconsDuotone.table,
                          color: AppTokens.accent(ctx),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.selectTableTitle(tables.length),
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(PhosphorIconsRegular.x, size: 20),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      decoration: InputDecoration(
                        hintText: s.searchTableHint,
                        prefixIcon: const Icon(
                          PhosphorIconsRegular.magnifyingGlass,
                          size: 18,
                        ),
                        isDense: true,
                      ),
                      onChanged: (v) => setModalState(() => query = v),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(child: Text(s.noMatchingTables))
                          : ListView.builder(
                              controller: scrollCtrl,
                              itemCount: filtered.length,
                              itemBuilder: (_, index) {
                                final t = filtered[index];
                                final isSelected = t == state.selectedTable;
                                return ListTile(
                                  dense: true,
                                  leading: Icon(
                                    isSelected
                                        ? PhosphorIconsFill.checkCircle
                                        : PhosphorIconsRegular.table,
                                    color: isSelected
                                        ? Theme.of(ctx).colorScheme.primary
                                        : null,
                                  ),
                                  title: Text(t.name),
                                  subtitle: t.schema.isNotEmpty
                                      ? Text(t.schema)
                                      : null,
                                  selected: isSelected,
                                  onTap: () => Navigator.of(ctx).pop(t),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (selected != null && selected != state.selectedTable && mounted) {
      _searchCtrl.clear();
      setState(() {
        _searchQuery = '';
        _visibleColumns = null;
        _selectedRow = null;
      });
      await state.selectTable(selected);
    }
  }

  Future<void> _openSortSheet(AppState state, List<String> allColumns) async {
    if (allColumns.isEmpty) return;
    final s = state.strings;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        String? pickedCol = state.orderBy;
        bool asc = state.ascending;
        return StatefulBuilder(
          builder: (ctx, setModalState) => DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      PhosphorIcon(
                        PhosphorIconsDuotone.arrowsDownUp,
                        color: AppTokens.accent(ctx),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.sortSheetTitle,
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                      if (pickedCol != null)
                        TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            state.setSort(null, true);
                          },
                          child: Text(s.clearSort),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoSlidingSegmentedControl<bool>(
                      groupValue: asc,
                      children: {
                        true: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.ascLabel),
                        ),
                        false: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: Text(s.descLabel),
                        ),
                      },
                      onValueChanged: (v) {
                        if (v != null) setModalState(() => asc = v);
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      itemCount: allColumns.length,
                      itemBuilder: (_, idx) {
                        final col = allColumns[idx];
                        final isSelected = pickedCol == col;
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            isSelected
                                ? PhosphorIconsFill.radioButton
                                : PhosphorIconsRegular.circle,
                            color: isSelected
                                ? Theme.of(ctx).colorScheme.primary
                                : null,
                          ),
                          title: Text(col),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            state.setSort(col, asc);
                          },
                        );
                      },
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

  Future<void> _openColumnsSheet(
      AppState state, List<String> allColumns) async {
    if (allColumns.isEmpty) return;
    final s = state.strings;

    final current = Set<String>.from(_visibleColumns ?? allColumns);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    PhosphorIcon(
                      PhosphorIconsDuotone.columns,
                      color: AppTokens.accent(ctx),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.visibleColsTitle(current.length, allColumns.length),
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setModalState(() {
                          current
                            ..clear()
                            ..addAll(allColumns);
                        });
                      },
                      child: Text(s.allLabel),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: allColumns.length,
                    itemBuilder: (_, idx) {
                      final col = allColumns[idx];
                      final checked = current.contains(col);
                      return CheckboxListTile(
                        dense: true,
                        value: checked,
                        title: Text(col),
                        onChanged: (v) {
                          setModalState(() {
                            if (v == true) {
                              current.add(col);
                            } else if (current.length > 1) {
                              current.remove(col);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () {
                    setState(() => _visibleColumns = current);
                    Navigator.of(ctx).pop();
                  },
                  child: Text(s.applyLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openInsertSheet(AppState state) async {
    final table = state.selectedTable;
    if (table == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RowEditorSheet(
        table: table,
        columns: state.selectedColumns,
        onSave: (values) async {
          final affected = await state.insertRow(values);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.strings.insertCompleted(affected))),
            );
          }
        },
      ),
    );
  }

  Future<void> _openUpdateSheet(
    AppState state,
    Map<String, dynamic> row,
  ) async {
    final table = state.selectedTable;
    if (table == null) return;

    final pkCols = state.selectedColumns.where((c) => c.isPrimaryKey).toList();
    if (pkCols.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(state.strings.noPkMessage),
        ),
      );
      return;
    }

    final primaryKeys = <String, dynamic>{
      for (final pk in pkCols) pk.name: row[pk.name],
    };

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => RowEditorSheet(
        table: table,
        columns: state.selectedColumns,
        existingRow: row,
        onSave: (values) async {
          final affected = await state.updateRow(values, primaryKeys);
          if (mounted) {
            setState(() => _selectedRow = null);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.strings.updateCompleted(affected))),
            );
          }
        },
        onDelete: () async {
          final affected = await state.deleteRow(primaryKeys);
          if (mounted) {
            setState(() => _selectedRow = null);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.strings.deleteCompleted(affected))),
            );
          }
        },
      ),
    );
  }

  Future<void> _exportResult(
    AppState state,
    QueryResult result,
    String format,
    String title,
  ) async {
    final content = format == 'csv'
        ? QueryResultExporter.toCsv(result)
        : QueryResultExporter.toJson(result);
    final mimeType = format == 'csv' ? 'text/csv' : 'application/json';
    final sharedNatively = await QueryResultExporter.shareFile(
      content: content,
      fileName: '$title.$format',
      mimeType: mimeType,
    );
    if (!sharedNatively && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(state.strings.copiedToClipboardMsg)),
      );
    }
  }

  Future<void> _runSql(AppState state) async {
    final sql = _sqlCtrl.text.trim();
    if (sql.isEmpty) return;

    if (SqlSafetyChecker.requiresConfirmation(sql)) {
      final s = state.strings;
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: Text(s.dangerousSqlTitle),
          content: Text(s.dangerousSqlBody),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(s.cancel),
            ),
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(s.runAnywayBtn),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _runningSql = true;
      _sqlError = null;
    });
    try {
      final res = await state.executeSql(sql);
      setState(() => _sqlResult = res);
    } catch (e) {
      setState(() => _sqlError = e.toString());
    } finally {
      setState(() => _runningSql = false);
    }
  }

  List<Map<String, dynamic>> _filterRows(List<Map<String, dynamic>> rows) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return rows;
    return rows.where((row) {
      return row.values.any(
        (v) => v != null && v.toString().toLowerCase().contains(q),
      );
    }).toList();
  }

  void _handleRowSelected(
    AppState state,
    ExplorerBreakpoint breakpoint,
    Map<String, dynamic> row,
  ) {
    if (breakpoint == ExplorerBreakpoint.compact) {
      RecordInspectorPanel.showBottomSheet(
        context,
        row: row,
        strings: state.strings,
        onEdit: () => _openUpdateSheet(state, row),
      );
      return;
    }
    setState(() => _selectedRow = row);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final cfg = state.activeDbConfig;
    final tunnel = state.activeTunnel;

    final tableKey = state.selectedTable?.qualifiedName;
    if (tableKey != _lastTableKey) {
      _lastTableKey = tableKey;
      _visibleColumns = null;
      _selectedRow = null;
    }

    final subtitle = tunnel != null
        ? 'Teleport · 127.0.0.1:${tunnel.localPort}'
        : '${cfg?.engine.displayName ?? ''} · ${cfg?.host}:${cfg?.port}';

    return LayoutBuilder(
      builder: (context, constraints) {
        final breakpoint = breakpointForWidth(constraints.maxWidth);

        return Scaffold(
          backgroundColor: AppTokens.bg(context),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                ConnectionHeader(
                  databaseName: cfg?.database ?? 'PMTOpen',
                  connectionSubtitle: subtitle,
                  strings: s,
                  localeShortLabel: state.locale.shortLabel,
                  themeMode: state.themeMode,
                  canReconnect: state.canReconnect,
                  isLoading: state.isLoading,
                  breakpoint: breakpoint,
                  onChangeThemeMode: state.setThemeMode,
                  onToggleLocale: state.toggleLocale,
                  onReconnect: () => _reconnect(state),
                  onOpenFullSchema: () => FullSchemaSheet.show(context),
                  onDisconnect: state.disconnectDb,
                ),
                Expanded(
                  child: _tabIndex == 0
                      ? _buildTableTab(state, breakpoint)
                      : _buildSqlTab(state, breakpoint),
                ),
              ],
            ),
          ),
          bottomNavigationBar: BottomNavBar(
            selectedIndex: _tabIndex,
            strings: s,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
          ),
        );
      },
    );
  }

  Widget _buildTableTab(AppState state, ExplorerBreakpoint breakpoint) {
    final s = state.strings;
    final data = state.tableData;
    final allCols = data?.columns ?? const <String>[];
    final visibleCols = _effectiveColumns(allCols);
    final filteredRows =
        data == null ? const <Map<String, dynamic>>[] : _filterRows(data.rows);

    final activeFilterCount =
        (state.orderBy != null ? 1 : 0) + (_searchQuery.trim().isNotEmpty ? 1 : 0);

    final inspectorOpen =
        breakpoint != ExplorerBreakpoint.compact && _selectedRow != null;
    final inspectorWidth =
        breakpoint == ExplorerBreakpoint.expanded ? 400.0 : 340.0;

    final toolbar = TableToolbar(
      breakpoint: breakpoint,
      strings: s,
      selectedTable: state.selectedTable,
      rowCount: filteredRows.length,
      activeFilterCount: activeFilterCount,
      visibleColCount: visibleCols.length,
      totalColCount: allCols.length,
      isLoading: state.isLoading,
      hasRows: data != null && data.rows.isNotEmpty,
      searchController: _searchCtrl,
      searchQuery: _searchQuery,
      onSearchChanged: (v) => setState(() => _searchQuery = v),
      onClearSearch: () {
        _searchCtrl.clear();
        setState(() => _searchQuery = '');
      },
      onOpenTablePicker: state.isLoading || state.tables.isEmpty
          ? null
          : () => _openTablePicker(state),
      onOpenSort: state.isLoading || allCols.isEmpty
          ? null
          : () => _openSortSheet(state, allCols),
      onOpenColumns: state.isLoading || allCols.isEmpty
          ? null
          : () => _openColumnsSheet(state, allCols),
      onOpenSchema: state.isLoading || state.selectedTable == null
          ? null
          : () => SchemaSheet.show(
                context,
                table: state.selectedTable!,
                columns: state.selectedColumns,
              ),
      onExport: (fmt) {
        if (data == null) return;
        final filtered = QueryResult(
          columns: visibleCols,
          rows: filteredRows,
          affectedRows: data.affectedRows,
          executionMs: data.executionMs,
        );
        _exportResult(
          state,
          filtered,
          fmt,
          state.selectedTable?.name ?? 'export',
        );
      },
      onRefresh: state.isLoading || state.selectedTable == null
          ? null
          : () => state.changePage(state.offset),
      onInsertRow: state.isLoading || state.selectedTable == null
          ? null
          : () => _openInsertSheet(state),
    );

    final gridArea = data == null
        ? Center(child: Text(s.selectTablePrompt))
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AuditDataGrid(
                  result: QueryResult(
                    columns: visibleCols,
                    rows: filteredRows,
                    affectedRows: data.affectedRows,
                    executionMs: data.executionMs,
                  ),
                  strings: s,
                  orderBy: state.orderBy,
                  ascending: state.ascending,
                  selectedRow: _selectedRow,
                  onSort: (col) => state.sortBy(col),
                  onRowTap: (row) =>
                      _handleRowSelected(state, breakpoint, row),
                ),
              ),
              if (breakpoint != ExplorerBreakpoint.compact)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: inspectorOpen ? inspectorWidth : 0,
                  clipBehavior: Clip.hardEdge,
                  decoration: const BoxDecoration(),
                  child: inspectorOpen
                      ? OverflowBox(
                          alignment: Alignment.topLeft,
                          minWidth: inspectorWidth,
                          maxWidth: inspectorWidth,
                          child: RecordInspectorPanel(
                            row: _selectedRow!,
                            strings: s,
                            onClose: () =>
                                setState(() => _selectedRow = null),
                            onEdit: () =>
                                _openUpdateSheet(state, _selectedRow!),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          );

    final footer = data == null
        ? null
        : PaginationFooter(
            rowCount: filteredRows.length,
            offset: state.offset,
            pageSize: state.pageSize,
            executionMs: data.executionMs,
            isLoading: state.isLoading,
            hasMore: data.rows.length >= state.pageSize,
            breakpoint: breakpoint,
            strings: s,
            onPrevPage: () => state.changePage(
              (state.offset - state.pageSize).clamp(0, 1 << 30),
            ),
            onNextPage: () => state.changePage(state.offset + state.pageSize),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxHeight < 240) {
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              children: [
                toolbar,
                if (state.isLoading) const LinearProgressIndicator(minHeight: 2),
                if (state.errorMessage != null)
                  Container(
                    width: double.infinity,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Text(
                      state.errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontSize: 12,
                      ),
                    ),
                  ),
                SizedBox(height: 180, child: gridArea),
                ?footer,
              ],
            ),
          );
        }

        return Column(
          children: [
            toolbar,
            if (state.isLoading) const LinearProgressIndicator(minHeight: 2),
            if (state.errorMessage != null)
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                color: Theme.of(context).colorScheme.errorContainer,
                child: Text(
                  state.errorMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                    fontSize: 12,
                  ),
                ),
              ),
            Expanded(child: gridArea),
            ?footer,
          ],
        );
      },
    );
  }

  Widget _buildSqlTab(AppState state, ExplorerBreakpoint breakpoint) {
    final s = state.strings;
    final tableName = state.selectedTable?.qualifiedName ?? 'users';

    final isCompact = breakpoint == ExplorerBreakpoint.compact;

    Widget buildEditor({required int minLines, required int maxLines}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ActionChip(
                        label: const Text('SELECT * LIMIT 20'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _sqlCtrl.text = 'SELECT * FROM $tableName LIMIT 20;';
                          _sqlCtrl.selection = TextSelection.collapsed(
                            offset: _sqlCtrl.text.length,
                          );
                        },
                      ),
                      const SizedBox(width: 6),
                      ActionChip(
                        label: const Text('COUNT(*)'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          _sqlCtrl.text = 'SELECT COUNT(*) FROM $tableName;';
                          _sqlCtrl.selection = TextSelection.collapsed(
                            offset: _sqlCtrl.text.length,
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (isCompact)
                PopupMenuButton<String>(
                  tooltip: s.sqlOptionsTooltip,
                  icon: const Icon(PhosphorIconsRegular.dotsThree, size: 22),
                  onSelected: (action) {
                    switch (action) {
                      case 'format':
                        final formatted = SqlFormatter.format(_sqlCtrl.text);
                        _sqlCtrl.text = formatted;
                        _sqlCtrl.selection = TextSelection.collapsed(
                          offset: formatted.length,
                        );
                      case 'history':
                        SqlHistorySheet.show(
                          context,
                          onSelectSql: (sql) {
                            _sqlCtrl.text = sql;
                            _sqlCtrl.selection = TextSelection.collapsed(
                              offset: sql.length,
                            );
                          },
                        );
                      case 'csv':
                      case 'json':
                        if (_sqlResult != null && _sqlResult!.rows.isNotEmpty) {
                          _exportResult(
                            state,
                            _sqlResult!,
                            action,
                            'query_result',
                          );
                        }
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'format',
                      child: Row(
                        children: [
                          const Icon(PhosphorIconsRegular.magicWand, size: 18),
                          const SizedBox(width: 10),
                          Text(s.formatSqlTooltip),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'history',
                      child: Row(
                        children: [
                          const Icon(
                            PhosphorIconsRegular.clockCounterClockwise,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Text(s.sqlHistoryTooltip),
                        ],
                      ),
                    ),
                    if (_sqlResult != null && _sqlResult!.rows.isNotEmpty) ...[
                      const PopupMenuDivider(),
                      PopupMenuItem(
                        value: 'csv',
                        child: Row(
                          children: [
                            const Icon(PhosphorIconsRegular.export, size: 18),
                            const SizedBox(width: 10),
                            Text(s.exportCsvLabel),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'json',
                        child: Row(
                          children: [
                            const Icon(
                              PhosphorIconsRegular.bracketsCurly,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Text(s.exportJsonLabel),
                          ],
                        ),
                      ),
                    ],
                  ],
                )
              else ...[
                IconButton(
                  tooltip: s.formatSqlTooltip,
                  icon: const Icon(PhosphorIconsRegular.magicWand, size: 20),
                  onPressed: () {
                    final formatted = SqlFormatter.format(_sqlCtrl.text);
                    _sqlCtrl.text = formatted;
                    _sqlCtrl.selection = TextSelection.collapsed(
                      offset: formatted.length,
                    );
                  },
                ),
                IconButton(
                  tooltip: s.sqlHistoryTooltip,
                  icon: const Icon(
                    PhosphorIconsRegular.clockCounterClockwise,
                    size: 20,
                  ),
                  onPressed: () => SqlHistorySheet.show(
                    context,
                    onSelectSql: (sql) {
                      _sqlCtrl.text = sql;
                      _sqlCtrl.selection = TextSelection.collapsed(
                        offset: sql.length,
                      );
                    },
                  ),
                ),
                if (_sqlResult != null && _sqlResult!.rows.isNotEmpty)
                  PopupMenuButton<String>(
                    tooltip: s.exportTooltip,
                    icon: const Icon(PhosphorIconsRegular.export, size: 20),
                    onSelected: (fmt) => _exportResult(
                      state,
                      _sqlResult!,
                      fmt,
                      'query_result',
                    ),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'csv', child: Text(s.exportCsvLabel)),
                      PopupMenuItem(
                        value: 'json',
                        child: Text(s.exportJsonLabel),
                      ),
                    ],
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SqlEditorBox(
            controller: _sqlCtrl,
            labelText: s.sqlInputLabel,
            hintText: s.sqlHintComplex,
            clearTooltip: s.clearSqlTooltip,
            tables: state.tables,
            columnsByTable: state.tableColumnsCache,
            selectedTable: state.selectedTable,
            minLines: minLines,
            maxLines: maxLines,
            onPrefetchTable: state.ensureTableColumnsLoaded,
            onCleared: () => setState(() => _sqlError = null),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _runningSql ? null : () => _runSql(state),
            icon: _runningSql
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(PhosphorIconsRegular.play, size: 18),
            label: Text(s.runSqlBtn),
          ),
          if (_sqlError != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _sqlError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (state.canReconnect)
                    TextButton.icon(
                      onPressed:
                          state.isLoading ? null : () => _reconnect(state),
                      icon: const Icon(
                        PhosphorIconsRegular.arrowsClockwise,
                        size: 16,
                      ),
                      label: Text(s.reconnectTooltip),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    }

    Widget buildResults() {
      return _sqlResult == null
          ? Center(child: Text(s.sqlResultsPlaceholder))
          : AuditDataGrid(
              result: _sqlResult!,
              strings: s,
            );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscapeSplit =
            constraints.maxWidth >= 560 && constraints.maxHeight < 520;

        if (isLandscapeSplit) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 5,
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: buildEditor(minLines: 5, maxLines: 10),
                  ),
                ),
                const VerticalDivider(width: 24),
                Expanded(
                  flex: 6,
                  child: buildResults(),
                ),
              ],
            ),
          );
        }

        if (constraints.maxHeight < 340) {
          return ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(12),
            children: [
              buildEditor(minLines: 3, maxLines: 6),
              const SizedBox(height: 12),
              SizedBox(height: 220, child: buildResults()),
            ],
          );
        }

        return Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildEditor(minLines: 7, maxLines: 12),
              const SizedBox(height: 8),
              Expanded(child: buildResults()),
            ],
          ),
        );
      },
    );
  }
}
