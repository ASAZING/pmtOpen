import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_strings.dart';
import '../../theme/app_tokens.dart';

/// Top connection status bar showing database name, live connection pill,
/// host/tunnel subtitle, and quick global actions.
class ConnectionHeader extends StatelessWidget {
  final String databaseName;
  final String connectionSubtitle;
  final AppStrings strings;
  final String localeShortLabel;
  final bool canReconnect;
  final bool isLoading;
  final ExplorerBreakpoint breakpoint;
  final VoidCallback onToggleLocale;
  final VoidCallback? onReconnect;
  final VoidCallback onOpenFullSchema;
  final VoidCallback onDisconnect;

  const ConnectionHeader({
    super.key,
    required this.databaseName,
    required this.connectionSubtitle,
    required this.strings,
    required this.localeShortLabel,
    required this.canReconnect,
    required this.isLoading,
    required this.breakpoint,
    required this.onToggleLocale,
    required this.onReconnect,
    required this.onOpenFullSchema,
    required this.onDisconnect,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = breakpoint == ExplorerBreakpoint.compact;
    final theme = Theme.of(context);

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
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppTokens.accent(context).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: AppTokens.accent(context).withValues(alpha: 0.3),
                width: 0.8,
              ),
            ),
            child: Icon(
              Icons.storage_rounded,
              size: 18,
              color: AppTokens.accent(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      databaseName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    _ConnectedPill(
                      label: strings.connectedStatus,
                      compact: isCompact,
                    ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  connectionSubtitle,
                  style: AppTokens.monoStyle(
                    context,
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              HapticFeedback.selectionClick();
              onToggleLocale();
            },
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCompact ? 6 : 8,
                vertical: 6,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.language, size: 16),
                  const SizedBox(width: 3),
                  Text(
                    localeShortLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (canReconnect)
            IconButton(
              tooltip: strings.reconnectTooltip,
              icon: const Icon(Icons.sync, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 30, height: 32),
              visualDensity: VisualDensity.compact,
              onPressed: isLoading ? null : onReconnect,
            ),
          IconButton(
            tooltip: strings.fullSchemaTooltip,
            icon: const Icon(Icons.account_tree_outlined, size: 18),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 32),
            visualDensity: VisualDensity.compact,
            onPressed: isLoading ? null : onOpenFullSchema,
          ),
          IconButton(
            tooltip: strings.disconnectTooltip,
            icon: Icon(
              Icons.power_settings_new,
              size: 18,
              color: theme.colorScheme.error,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 30, height: 32),
            visualDensity: VisualDensity.compact,
            onPressed: isLoading ? null : onDisconnect,
          ),
        ],
      ),
    );
  }
}

class _ConnectedPill extends StatelessWidget {
  final String label;
  final bool compact;

  const _ConnectedPill({required this.label, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 7,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: AppTokens.semanticGreen.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppTokens.semanticGreen.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppTokens.semanticGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 10 : 10.5,
                fontWeight: FontWeight.w600,
                color: AppTokens.semanticGreen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
