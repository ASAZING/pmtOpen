import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../l10n/app_strings.dart';
import '../../models/db_types.dart';
import '../../theme/app_tokens.dart';

/// Responsive toolbar with table selector, search field, filter/sort,
/// secondary actions (grouped into an options sheet on mobile), and Insert.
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

  Future<void> _openTableOptionsSheet(BuildContext context) async {
    HapticFeedback.selectionClick();
    final theme = Theme.of(context);
    final canExport = !isLoading && hasRows && onExport != null;
    final colsFiltered = totalColCount > 0 && visibleColCount < totalColCount;

    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  PhosphorIcon(
                    PhosphorIconsDuotone.table,
                    size: 20,
                    color: AppTokens.accent(ctx),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      selectedTable?.qualifiedName ??
                          strings.tableOptionsTooltip,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTokens.surfaceElevated(ctx),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppTokens.hairline(ctx),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      strings.rowsCountBadge(rowCount),
                      style: AppTokens.monoStyle(
                        ctx,
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.arrowClockwise),
                title: Text(strings.reloadTableTooltip),
                enabled: onRefresh != null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  HapticFeedback.lightImpact();
                  onRefresh?.call();
                },
              ),
              ListTile(
                leading: Icon(
                  PhosphorIconsRegular.columns,
                  color: colsFiltered ? AppTokens.accent(ctx) : null,
                ),
                title: Text(
                  totalColCount > 0
                      ? strings.visibleColsTitle(visibleColCount, totalColCount)
                      : strings.columnsShort,
                ),
                enabled: onOpenColumns != null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onOpenColumns?.call();
                },
              ),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.graph),
                title: Text(strings.schemaTooltip),
                enabled: onOpenSchema != null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onOpenSchema?.call();
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.export),
                title: Text(strings.exportCsvLabel),
                enabled: canExport,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onExport?.call('csv');
                },
              ),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.bracketsCurly),
                title: Text(strings.exportJsonLabel),
                enabled: canExport,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onExport?.call('json');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = breakpoint == ExplorerBreakpoint.compact;
    final colsFiltered = totalColCount > 0 && visibleColCount < totalColCount;

    final tableSelector = _TableSelectorPill(
      label: selectedTable?.qualifiedName ?? strings.selectTablePlaceholder,
      countLabel: isCompact ? '$rowCount' : null,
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
          prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass, size: 17),
          suffixIcon: searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(PhosphorIconsRegular.x, size: 15),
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
      icon: PhosphorIconsRegular.funnelSimple,
      label: isCompact
          ? (activeFilterCount > 0 ? '$activeFilterCount' : '')
          : strings.filtersBtn(activeFilterCount),
      tooltip: strings.sortTooltip,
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
      icon: const Icon(PhosphorIconsRegular.plus, size: 16),
      label: Text(strings.insertRowBtn),
    );

    final secondaryActions = <Widget>[
      _ToolbarActionChip(
        icon: PhosphorIconsRegular.columns,
        label: colsFiltered
            ? '${strings.columnsShort} ($visibleColCount)'
            : strings.columnsShort,
        isActive: colsFiltered,
        onTap: onOpenColumns,
      ),
      const SizedBox(width: 6),
      _ToolbarActionChip(
        icon: PhosphorIconsRegular.graph,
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
          icon: PhosphorIconsRegular.export,
          label: strings.exportShort,
          enabled: !isLoading && hasRows && onExport != null,
        ),
      ),
      const SizedBox(width: 6),
      _ToolbarActionChip(
        icon: PhosphorIconsRegular.arrowClockwise,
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
        horizontal: isCompact ? 12 : 16,
        vertical: isCompact ? 8 : 10,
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
                  if (selectedTable != null) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: strings.insertRowBtn,
                      child: Material(
                        color: onInsertRow != null
                            ? AppTokens.accent(context)
                            : AppTokens.accent(context).withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusSm),
                          onTap: onInsertRow,
                          child: const SizedBox(
                            width: 38,
                            height: 38,
                            child: Icon(
                              PhosphorIconsRegular.plus,
                              size: 19,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  Tooltip(
                    message: strings.tableOptionsTooltip,
                    child: Material(
                      color: colsFiltered
                          ? AppTokens.accent(context).withValues(alpha: 0.14)
                          : AppTokens.surfaceElevated(context),
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                        onTap: () => _openTableOptionsSheet(context),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusSm),
                            border: Border.all(
                              color: colsFiltered
                                  ? AppTokens.accent(context)
                                      .withValues(alpha: 0.45)
                                  : AppTokens.hairline(context),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            PhosphorIconsRegular.dotsThreeVertical,
                            size: 20,
                            color: colsFiltered
                                ? AppTokens.accent(context)
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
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
  final String? countLabel;
  final VoidCallback? onTap;

  const _TableSelectorPill({
    required this.label,
    this.countLabel,
    this.onTap,
  });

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
              PhosphorIcon(
                PhosphorIconsDuotone.table,
                size: 17,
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
              if (countLabel != null) ...[
                const SizedBox(width: 6),
                Text(
                  countLabel!,
                  style: AppTokens.monoStyle(
                    context,
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(width: 2),
              const Icon(PhosphorIconsRegular.caretDown, size: 15),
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
  final String? tooltip;
  final bool isActive;
  final bool enabled;
  final VoidCallback? onTap;

  const _ToolbarActionChip({
    required this.icon,
    required this.label,
    this.tooltip,
    this.isActive = false,
    this.enabled = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTokens.accent(context);
    final isDisabled = !enabled ||
        (onTap == null &&
            enabled == true &&
            label != 'Exportar' &&
            label != 'Export');
    final fg = isActive
        ? accent
        : Theme.of(context).colorScheme.onSurface.withValues(
              alpha: enabled ? 0.88 : 0.35,
            );

    final chip = Material(
      color: isActive
          ? accent.withValues(alpha: 0.14)
          : AppTokens.surfaceElevated(context),
      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: EdgeInsets.symmetric(
            horizontal: label.isEmpty ? 10 : 10,
          ),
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
                size: 17,
                color: isDisabled && onTap == null
                    ? Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.35)
                    : fg,
              ),
              if (label.isNotEmpty) ...[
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
            ],
          ),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: chip);
    }
    return chip;
  }
}
