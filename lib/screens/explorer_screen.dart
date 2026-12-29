import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../services/sql/query_result_exporter.dart';
import '../services/sql/sql_formatter.dart';
import '../state/app_state.dart';
import '../widgets/cell_viewer_sheet.dart';
import '../widgets/full_schema_sheet.dart';
import '../widgets/row_editor_sheet.dart';
import '../widgets/schema_sheet.dart';
import '../widgets/sql_editor_box.dart';
import '../widgets/sql_history_sheet.dart';

/// Responsive database explorer supporting searchable table selection,
/// column visibility, server-side ordering, card/table views, INSERT, UPDATE, and SQL.
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  int _tabIndex = 0;
  bool? _cardViewOverride;
  String _searchQuery = '';
  String? _lastTableKey;
  Set<String>? _visibleColumns;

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

  bool _useCardView(BuildContext context) {
    if (_cardViewOverride != null) return _cardViewOverride!;
    return MediaQuery.of(context).size.width < 640;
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
                        const Icon(Icons.table_rows_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.selectTableTitle(tables.length),
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: s.searchTableHint,
                        prefixIcon: const Icon(Icons.search),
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
                                        ? Icons.check_circle
                                        : Icons.table_chart_outlined,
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
      });
      await state.selectTable(selected);
    }
  }

  Future<void> _openSortSheet(AppState state, List<String> allColumns) async {
    if (allColumns.isEmpty) return;
    final s = state.strings;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) {
        String? pickedCol = state.orderBy;
        bool asc = state.ascending;
        return StatefulBuilder(
          builder: (ctx, setModalState) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.sort),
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
                const SizedBox(height: 10),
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
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: allColumns.length,
                    itemBuilder: (_, idx) {
                      final col = allColumns[idx];
                      final isSelected = pickedCol == col;
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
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
        );
      },
    );
  }

  Future<void> _openColumnsSheet(AppState state, List<String> allColumns) async {
    if (allColumns.isEmpty) return;
    final s = state.strings;

    final current = Set<String>.from(_visibleColumns ?? allColumns);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.view_column_outlined),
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
              const SizedBox(height: 8),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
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
              const SizedBox(height: 10),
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
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(state.strings.updateCompleted(affected))),
            );
          }
        },
        onDelete: () async {
          final affected = await state.deleteRow(primaryKeys);
          if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final cfg = state.activeDbConfig;
    final tunnel = state.activeTunnel;
    final isCardView = _useCardView(context);

    final tableKey = state.selectedTable?.qualifiedName;
    if (tableKey != _lastTableKey) {
      _lastTableKey = tableKey;
      _visibleColumns = null;
    }

    final subtitle = tunnel != null
        ? 'Teleport · 127.0.0.1:${tunnel.localPort}'
        : '${cfg?.engine.displayName ?? ''} · ${cfg?.host}:${cfg?.port}';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cfg?.database ?? 'pmtopen',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              state.toggleLocale();
            },
            icon: const Icon(Icons.language, size: 18),
            label: Text(state.locale.shortLabel),
          ),
          if (_tabIndex == 0)
            IconButton(
              tooltip: isCardView ? s.switchToTableTooltip : s.switchToCardsTooltip,
              icon: Icon(isCardView ? Icons.table_chart_outlined : Icons.view_agenda_outlined),
              onPressed: () {
                setState(() => _cardViewOverride = !isCardView);
              },
            ),
          if (state.canReconnect)
            IconButton(
              tooltip: s.reconnectTooltip,
              icon: const Icon(Icons.sync),
              onPressed: state.isLoading ? null : () => _reconnect(state),
            ),
          IconButton(
            tooltip: s.fullSchemaTooltip,
            icon: const Icon(Icons.account_tree_outlined),
            onPressed: state.isLoading
                ? null
                : () => FullSchemaSheet.show(context),
          ),
          IconButton(
            tooltip: s.disconnectTooltip,
            icon: const Icon(Icons.power_settings_new),
            onPressed: state.isLoading ? null : state.disconnectDb,
          ),
        ],
      ),
      body: SafeArea(
        child: _tabIndex == 0
            ? _buildTableTab(state, isCardView)
            : _buildSqlTab(state),
      ),
      floatingActionButton: _tabIndex == 0 && state.selectedTable != null
          ? FloatingActionButton.extended(
              onPressed: state.isLoading ? null : () => _openInsertSheet(state),
              icon: const Icon(Icons.add),
              label: Text(s.insertBtn),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.table_rows_outlined),
            selectedIcon: const Icon(Icons.table_rows),
            label: s.navTables,
          ),
          NavigationDestination(
            icon: const Icon(Icons.terminal_outlined),
            selectedIcon: const Icon(Icons.terminal),
            label: s.navSql,
          ),
        ],
      ),
    );
  }

  Widget _buildTableTab(AppState state, bool isCardView) {
    final s = state.strings;
    final data = state.tableData;
    final allCols = data?.columns ?? const <String>[];
    final visibleCols = _effectiveColumns(allCols);
    final filteredRows = data == null ? const <Map<String, dynamic>>[] : _filterRows(data.rows);
    final isCompactHeight = MediaQuery.of(context).size.height < 520;

    final tableSelector = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: state.isLoading || state.tables.isEmpty
          ? null
          : () => _openTablePicker(state),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: s.tableLabel,
          prefixIcon: const Icon(Icons.table_rows_outlined, size: 20),
          suffixIcon: const Icon(Icons.arrow_drop_down),
          isDense: true,
        ),
        child: Text(
          state.selectedTable?.qualifiedName ?? s.selectTablePlaceholder,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ),
    );

    final filterField = TextField(
      controller: _searchCtrl,
      decoration: InputDecoration(
        hintText: s.filterRecordsHint,
        prefixIcon: const Icon(Icons.search, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear, size: 18),
                onPressed: () {
                  _searchCtrl.clear();
                  setState(() => _searchQuery = '');
                },
              )
            : null,
        isDense: true,
      ),
      onChanged: (v) => setState(() => _searchQuery = v),
    );

    final actionButtons = <Widget>[
      IconButton.filledTonal(
        tooltip: state.orderBy != null
            ? s.sortActiveTooltip(state.orderBy!, state.ascending)
            : s.sortTooltip,
        icon: Badge(
          isLabelVisible: state.orderBy != null,
          label: Text(state.ascending ? '↑' : '↓'),
          child: const Icon(Icons.sort),
        ),
        onPressed: state.isLoading || allCols.isEmpty
            ? null
            : () => _openSortSheet(state, allCols),
      ),
      const SizedBox(width: 4),
      IconButton.filledTonal(
        tooltip: s.visibleColsTooltip(visibleCols.length, allCols.length),
        icon: Badge(
          isLabelVisible:
              allCols.isNotEmpty && visibleCols.length < allCols.length,
          label: Text('${visibleCols.length}'),
          child: const Icon(Icons.view_column_outlined),
        ),
        onPressed: state.isLoading || allCols.isEmpty
            ? null
            : () => _openColumnsSheet(state, allCols),
      ),
      const SizedBox(width: 4),
      IconButton.filledTonal(
        tooltip: s.schemaTooltip,
        icon: const Icon(Icons.schema_outlined),
        onPressed: state.isLoading || state.selectedTable == null
            ? null
            : () => SchemaSheet.show(
                  context,
                  table: state.selectedTable!,
                  columns: state.selectedColumns,
                ),
      ),
      const SizedBox(width: 4),
      PopupMenuButton<String>(
        tooltip: s.exportTooltip,
        enabled: !state.isLoading && data != null && data.rows.isNotEmpty,
        icon: const Icon(Icons.ios_share),
        style: IconButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
          foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
          disabledBackgroundColor:
              Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.12),
        ),
        onSelected: (fmt) {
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
        itemBuilder: (_) => [
          PopupMenuItem(value: 'csv', child: Text(s.exportCsvLabel)),
          PopupMenuItem(value: 'json', child: Text(s.exportJsonLabel)),
        ],
      ),
      const SizedBox(width: 4),
      IconButton.filledTonal(
        tooltip: s.reloadTableTooltip,
        icon: const Icon(Icons.refresh),
        onPressed: state.isLoading || state.selectedTable == null
            ? null
            : () => state.changePage(state.offset),
      ),
    ];

    return Column(
      children: [
        if (isCompactHeight)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Row(
              children: [
                Expanded(flex: 2, child: tableSelector),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: filterField),
                const SizedBox(width: 6),
                ...actionButtons,
              ],
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: tableSelector,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: filterField,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: actionButtons),
            ),
          ),
        ],
        if (state.isLoading) const LinearProgressIndicator(),
        if (state.errorMessage != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              state.errorMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: data == null
              ? Center(child: Text(s.selectTablePrompt))
              : isCardView
                  ? _buildCardList(
                      state,
                      visibleCols,
                      filteredRows,
                      onRowTap: (row) => _openUpdateSheet(state, row),
                    )
                  : _buildDataGrid(
                      state,
                      QueryResult(
                        columns: visibleCols,
                        rows: filteredRows,
                        affectedRows: data.affectedRows,
                        executionMs: data.executionMs,
                      ),
                      onSort: (col) => state.sortBy(col),
                      onRowTap: (row) => _openUpdateSheet(state, row),
                    ),
        ),
        if (data != null)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.rowsFooter(
                      filteredRows.length,
                      state.offset,
                      state.orderBy,
                      state.ascending,
                      data.executionMs,
                    ),
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: state.isLoading || state.offset == 0
                      ? null
                      : () => state.changePage(
                            (state.offset - state.pageSize).clamp(0, 1 << 30),
                          ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed:
                      state.isLoading || data.rows.length < state.pageSize
                          ? null
                          : () => state.changePage(state.offset + state.pageSize),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCardList(
    AppState state,
    List<String> columns,
    List<Map<String, dynamic>> rows, {
    required void Function(Map<String, dynamic> row) onRowTap,
  }) {
    if (rows.isEmpty) {
      return Center(child: Text(state.strings.noRowsToShow));
    }

    final pkNames = state.selectedColumns
        .where((c) => c.isPrimaryKey)
        .map((c) => c.name)
        .toSet();

    return ListView.separated(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 84),
      itemCount: rows.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final row = rows[index];
        final pkLabel = pkNames.isNotEmpty
            ? pkNames.map((k) => '$k: ${row[k]}').join(' · ')
            : state.strings.rowNumberLabel(state.offset + index + 1);

        final bodyCols = columns.where((c) => !pkNames.contains(c)).toList();

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              onRowTap(row);
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          pkLabel,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                  if (bodyCols.isNotEmpty) const SizedBox(height: 10),
                  ...bodyCols.asMap().entries.map(
                    (entry) {
                      final col = entry.value;
                      return Column(
                        children: [
                          if (entry.key > 0) const Divider(),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onLongPress: () => CellViewerSheet.show(
                                context,
                                columnName: col,
                                value: row[col],
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 112,
                                    child: Text(
                                      col,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _buildValueWidget(context, row[col]),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildValueWidget(BuildContext context, dynamic val) {
    if (val == null) {
      return Text(
        'NULL',
        style: TextStyle(
          fontStyle: FontStyle.italic,
          fontSize: 12,
          color: Theme.of(context).colorScheme.outline,
        ),
      );
    }
    if (val is bool) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          decoration: BoxDecoration(
            color: val
                ? Colors.green.withValues(alpha: 0.15)
                : Colors.red.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            val.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: val ? Colors.green.shade700 : Colors.red.shade700,
            ),
          ),
        ),
      );
    }
    return Text(
      val.toString(),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildDataGrid(
    AppState state,
    QueryResult result, {
    void Function(String column)? onSort,
    void Function(Map<String, dynamic> row)? onRowTap,
  }) {
    if (result.columns.isEmpty) {
      return Center(
        child: Text(
          state.strings.queryExecutedRows(result.affectedRows ?? 0),
        ),
      );
    }

    return Scrollbar(
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            showCheckboxColumn: false,
            headingRowColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            ),
            columns: result.columns
                .map(
                  (col) => DataColumn(
                    label: Text(
                      col,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onSort: onSort == null ? null : (_, _) => onSort(col),
                  ),
                )
                .toList(),
            rows: result.rows
                .map(
                  (row) => DataRow(
                    onSelectChanged:
                        onRowTap == null ? null : (_) => onRowTap(row),
                    cells: result.columns
                        .map(
                          (col) => DataCell(
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: _buildValueWidget(context, row[col]),
                            ),
                            onLongPress: () => CellViewerSheet.show(
                              context,
                              columnName: col,
                              value: row[col],
                            ),
                          ),
                        )
                        .toList(),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildSqlTab(AppState state) {
    final s = state.strings;
    final tableName = state.selectedTable?.qualifiedName ?? 'users';

    Widget buildEditor({required int minLines, required int maxLines}) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    ActionChip(
                      label: const Text('SELECT * LIMIT 20'),
                      onPressed: () {
                        _sqlCtrl.text = 'SELECT * FROM $tableName LIMIT 20;';
                        _sqlCtrl.selection = TextSelection.collapsed(
                          offset: _sqlCtrl.text.length,
                        );
                      },
                    ),
                    ActionChip(
                      label: const Text('COUNT(*)'),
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
              IconButton(
                tooltip: s.formatSqlTooltip,
                icon: const Icon(Icons.auto_fix_high, size: 20),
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
                icon: const Icon(Icons.history, size: 20),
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
                  icon: const Icon(Icons.ios_share, size: 20),
                  onSelected: (fmt) => _exportResult(
                    state,
                    _sqlResult!,
                    fmt,
                    'query_result',
                  ),
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'csv', child: Text(s.exportCsvLabel)),
                    PopupMenuItem(value: 'json', child: Text(s.exportJsonLabel)),
                  ],
                ),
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
                : const Icon(Icons.play_arrow),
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
                      icon: const Icon(Icons.sync, size: 16),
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
          : _buildDataGrid(state, _sqlResult!);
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
