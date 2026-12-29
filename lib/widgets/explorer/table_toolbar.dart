import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_strings.dart';
import '../../models/db_types.dart';
import '../../theme/app_tokens.dart';

/// Responsive toolbar with table selector, search field, filter/sort,
/// secondary actions (Columns, ER, Export, Refresh), and primary Insert action.
class TableToolbar extends StatelessWidget {
  final ExplorerBreakpoint breakpoint;
  final AppStrings strings;
  final TableInfo? selectedTable;
  final int rowCount;
  final int activeFilterCount;
  final int visibleColCount;
  final int totalColCount;
  final bool isLoading;
  final bool hasRows;
  final TextEditingController searchController;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback? onOpenTablePicker;
  final VoidCallback? onOpenSort;
  final VoidCallback? onOpenColumns;
  final VoidCallback? onOpenSchema;
  final ValueChanged<String>? onExport;
  final VoidCallback? onRefresh;
  final VoidCallback? onInsertRow;

  const TableToolbar({
    super.key,
    required this.breakpoint,
    required this.strings,
    required this.selectedTable,
    required this.rowCount,
    required this.activeFilterCount,
    required this.visibleColCount,
    required this.totalColCount,
    required this.isLoading,
    required this.hasRows,
    required this.searchController,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onOpenTablePicker,
    required this.onOpenSort,
    required this.onOpenColumns,
    required this.onOpenSchema,
    required this.onExport,
    required this.onRefresh,
    required this.onInsertRow,
  });

  @override
  Widget build(BuildContext context) {
    final tableSelector = _TableSelectorPill(
      label: selectedTable?.qualifiedName ?? strings.selectTablePlaceholder,
      onTap: onOpenTablePicker,
    );

    final rowCountChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTokens.surfaceElevated(context),
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        border: Border.all(color: AppTokens.hairline(context), width: 0.8),
      ),
      child: Text(
        strings.rowsCountBadge(rowCount),
        style: AppTokens.monoStyle(
          context,
          fontSize: 11.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );

    final searchField = SizedBox(
      height: 38,
      child: TextField(
        controller: searchController,
        onChanged: onSearchChanged,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: strings.filterRecordsHint,
          prefixIcon: const Icon(Icons.search, size: 18),
          suffixIcon: searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 16),
                  onPressed: onClearSearch,
                )
              : null,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
      ),
    );

    final filterBtn = _ToolbarActionChip(
      icon: Icons.filter_list,
      label: strings.filtersBtn(activeFilterCount),
      isActive: activeFilterCount > 0,
      onTap: onOpenSort,
    );

    final insertBtn = FilledButton.icon(
      onPressed: onInsertRow,
      style: FilledButton.styleFrom(
        backgroundColor: AppTokens.accent(context),
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        ),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      icon: const Icon(Icons.add, size: 16),
      label: Text(strings.insertRowBtn),
    );

    final secondaryActions = <Widget>[
      _ToolbarActionChip(
        icon: Icons.view_column_outlined,
        label: totalColCount > 0 && visibleColCount < totalColCount
            ? '${strings.columnsShort} ($visibleColCount)'
            : strings.columnsShort,
        isActive: totalColCount > 0 && visibleColCount < totalColCount,
        onTap: onOpenColumns,
      ),
      const SizedBox(width: 6),
      _ToolbarActionChip(
        icon: Icons.schema_outlined,
        label: strings.erShort,
        onTap: onOpenSchema,
      ),
      const SizedBox(width: 6),
      PopupMenuButton<String>(
        enabled: !isLoading && hasRows && onExport != null,
        onSelected: onExport,
        itemBuilder: (_) => [
          PopupMenuItem(value: 'csv', child: Text(strings.exportCsvLabel)),
          PopupMenuItem(value: 'json', child: Text(strings.exportJsonLabel)),
        ],
        child: _ToolbarActionChip(
          icon: Icons.ios_share,
          label: strings.exportShort,
          enabled: !isLoading && hasRows && onExport != null,
        ),
      ),
      const SizedBox(width: 6),
      _ToolbarActionChip(
        icon: Icons.refresh,
        label: strings.refreshShort,
        onTap: onRefresh == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onRefresh!();
              },
      ),
    ];

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: breakpoint == ExplorerBreakpoint.compact ? 12 : 16,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface(context),
        border: Border(
          bottom: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
      ),
      child: switch (breakpoint) {
        ExplorerBreakpoint.compact => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: tableSelector),
                  const SizedBox(width: 8),
                  rowCountChip,
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 8),
                  filterBtn,
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (selectedTable != null) ...[
                      insertBtn,
                      const SizedBox(width: 8),
                    ],
                    ...secondaryActions,
                  ],
                ),
              ),
            ],
          ),
        ExplorerBreakpoint.medium => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 230),
                    child: tableSelector,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: searchField),
                  const SizedBox(width: 8),
                  filterBtn,
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          rowCountChip,
                          const SizedBox(width: 8),
                          ...secondaryActions,
                        ],
                      ),
                    ),
                  ),
                  if (selectedTable != null) ...[
                    const SizedBox(width: 8),
                    insertBtn,
                  ],
                ],
              ),
            ],
          ),
        ExplorerBreakpoint.expanded => Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 180, maxWidth: 240),
                child: tableSelector,
              ),
              const SizedBox(width: 10),
              Expanded(child: searchField),
              const SizedBox(width: 8),
              filterBtn,
              const SizedBox(width: 6),
              ...secondaryActions,
              if (selectedTable != null) ...[
                const SizedBox(width: 10),
                insertBtn,
              ],
            ],
          ),
      },
    );
  }
}

class _TableSelectorPill extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _TableSelectorPill({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTokens.surfaceElevated(context),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(color: AppTokens.hairline(context), width: 0.8),
          ),
          child: Row(
            children: [
              Icon(
                Icons.table_rows_outlined,
                size: 16,
                color: AppTokens.accent(context),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(Icons.keyboard_arrow_down, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final bool enabled;
  final VoidCallback? onTap;

  const _ToolbarActionChip({
    required this.icon,
    required this.label,
    this.isActive = false,
    this.enabled = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTokens.accent(context);
    final isDisabled = !enabled || (onTap == null && enabled == true && label != 'Exportar' && label != 'Export');
    final fg = isActive
        ? accent
        : Theme.of(context).colorScheme.onSurface.withValues(
              alpha: enabled ? 0.88 : 0.35,
            );

    return Material(
      color: isActive
          ? accent.withValues(alpha: 0.14)
          : AppTokens.surfaceElevated(context),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            border: Border.all(
              color: isActive
                  ? accent.withValues(alpha: 0.45)
                  : AppTokens.hairline(context),
              width: 0.8,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: isDisabled && onTap == null
                    ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35)
                    : fg,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
