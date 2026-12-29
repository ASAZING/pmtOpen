import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';
import '../widgets/row_editor_sheet.dart';

/// Main database explorer supporting table browsing, INSERT, UPDATE, and custom SQL.
class ExplorerScreen extends StatefulWidget {
  const ExplorerScreen({super.key});

  @override
  State<ExplorerScreen> createState() => _ExplorerScreenState();
}

class _ExplorerScreenState extends State<ExplorerScreen> {
  int _tabIndex = 0;
  final _sqlCtrl = TextEditingController();
  QueryResult? _sqlResult;
  String? _sqlError;
  bool _runningSql = false;

  @override
  void dispose() {
    _sqlCtrl.dispose();
    super.dispose();
  }

  Future<void> _openInsertSheet(AppState state) async {
    final table = state.selectedTable;
    if (table == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => RowEditorSheet(
        table: table,
        columns: state.selectedColumns,
        onSave: (values) async {
          final affected = await state.insertRow(values);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('INSERT completado ($affected fila/s)')),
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
        const SnackBar(
          content: Text(
            'Esta tabla no tiene Primary Key; usa la Consola SQL para actualizar.',
          ),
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
      builder: (_) => RowEditorSheet(
        table: table,
        columns: state.selectedColumns,
        existingRow: row,
        onSave: (values) async {
          final affected = await state.updateRow(values, primaryKeys);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('UPDATE completado ($affected fila/s)')),
            );
          }
        },
      ),
    );
  }

  Future<void> _runSql(AppState state) async {
    final sql = _sqlCtrl.text.trim();
    if (sql.isEmpty) return;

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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final cfg = state.activeDbConfig;
    final tunnel = state.activeTunnel;

    final subtitle = tunnel != null
        ? 'Teleport · 127.0.0.1:${tunnel.localPort}'
        : '${cfg?.engine.displayName ?? ''} · ${cfg?.host}:${cfg?.port}';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(cfg?.database ?? 'pmtOpen', style: const TextStyle(fontSize: 16)),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Desconectar',
            icon: const Icon(Icons.power_settings_new),
            onPressed: state.isLoading ? null : state.disconnectDb,
          ),
        ],
      ),
      body: _tabIndex == 0 ? _buildTableTab(state) : _buildSqlTab(state),
      floatingActionButton: _tabIndex == 0 && state.selectedTable != null
          ? FloatingActionButton.extended(
              onPressed: state.isLoading ? null : () => _openInsertSheet(state),
              icon: const Icon(Icons.add),
              label: const Text('Insertar'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.table_rows),
            label: 'Tablas',
          ),
          NavigationDestination(
            icon: Icon(Icons.terminal),
            label: 'SQL',
          ),
        ],
      ),
    );
  }

  Widget _buildTableTab(AppState state) {
    final tables = state.tables;
    final data = state.tableData;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TableInfo>(
                  initialValue: state.selectedTable,
                  decoration: const InputDecoration(
                    labelText: 'Tabla',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: tables
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(
                            t.qualifiedName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: state.isLoading
                      ? null
                      : (t) {
                          if (t != null) state.selectTable(t);
                        },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Recargar tabla',
                icon: const Icon(Icons.refresh),
                onPressed: state.isLoading || state.selectedTable == null
                    ? null
                    : () => state.changePage(state.offset),
              ),
            ],
          ),
        ),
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
              ? const Center(child: Text('Selecciona una tabla para ver sus datos.'))
              : _buildDataGrid(
                  data,
                  onSort: (col) => state.sortBy(col),
                  onRowTap: (row) => _openUpdateSheet(state, row),
                ),
        ),
        if (data != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              children: [
                Text(
                  'Offset ${state.offset} · ${data.rows.length} filas (${data.executionMs} ms)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const Spacer(),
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

  Widget _buildDataGrid(
    QueryResult result, {
    void Function(String column)? onSort,
    void Function(Map<String, dynamic> row)? onRowTap,
  }) {
    if (result.columns.isEmpty) {
      return Center(
        child: Text(
          'Consulta ejecutada. Filas afectadas: ${result.affectedRows ?? 0}',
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
                              child: Text(
                                row[col]?.toString() ?? 'NULL',
                                overflow: TextOverflow.ellipsis,
                                style: row[col] == null
                                    ? const TextStyle(
                                        fontStyle: FontStyle.italic,
                                        color: Colors.grey,
                                      )
                                    : null,
                              ),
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
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _sqlCtrl,
            minLines: 3,
            maxLines: 7,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Consulta SQL (SELECT / INSERT / UPDATE)',
              hintText: 'SELECT * FROM users LIMIT 20;',
              border: OutlineInputBorder(),
            ),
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
            label: const Text('Ejecutar SQL'),
          ),
          if (_sqlError != null) ...[
            const SizedBox(height: 8),
            Text(
              _sqlError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: _sqlResult == null
                ? const Center(child: Text('Los resultados aparecerán aquí.'))
                : _buildDataGrid(_sqlResult!),
          ),
        ],
      ),
    );
  }
}
