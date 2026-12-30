import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../l10n/app_strings.dart';
import '../../theme/app_tokens.dart';

/// Bottom pagination and query metrics bar with tabular monospace numbers.
class PaginationFooter extends StatelessWidget {
  final int rowCount;
  final int offset;
  final int pageSize;
  final int executionMs;
  final bool isLoading;
  final bool hasMore;
  final ExplorerBreakpoint breakpoint;
  final AppStrings strings;
  final VoidCallback onPrevPage;
  final VoidCallback onNextPage;

  const PaginationFooter({
    super.key,
    required this.rowCount,
    required this.offset,
    required this.pageSize,
    required this.executionMs,
    required this.isLoading,
    required this.hasMore,
    required this.breakpoint,
    required this.strings,
    required this.onPrevPage,
    required this.onNextPage,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = breakpoint == ExplorerBreakpoint.compact;
    final theme = Theme.of(context);

    final summaryText = isCompact
        ? '$rowCount · Offset $offset · $executionMs ms'
        : strings.showingRowsFooter(rowCount, offset, executionMs);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 12 : 16,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: AppTokens.surface(context),
        border: Border(
          top: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              summaryText,
              style: AppTokens.monoStyle(
                context,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          _PageButton(
            icon: PhosphorIconsRegular.caretLeft,
            enabled: !isLoading && offset > 0,
            onPressed: () {
              HapticFeedback.selectionClick();
              onPrevPage();
            },
          ),
          const SizedBox(width: 6),
          _PageButton(
            icon: PhosphorIconsRegular.caretRight,
            enabled: !isLoading && hasMore,
            onPressed: () {
              HapticFeedback.selectionClick();
              onNextPage();
            },
          ),
        ],
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  const _PageButton({
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 30,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(32, 30),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          side: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
        child: Icon(icon, size: 18),
      ),
    );
  }
}
