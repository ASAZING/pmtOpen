import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../l10n/app_strings.dart';
import '../../theme/app_tokens.dart';

/// Top connection status bar showing database name, live connection pill,
/// host/tunnel subtitle, and responsive global actions (grouped in an options
/// bottom sheet on compact mobile screens).
class ConnectionHeader extends StatelessWidget {
  final String databaseName;
  final String connectionSubtitle;
  final AppStrings strings;
  final String localeShortLabel;
  final ThemeMode themeMode;
  final bool canReconnect;
  final bool isLoading;
  final ExplorerBreakpoint breakpoint;
  final ValueChanged<ThemeMode> onChangeThemeMode;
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
    required this.themeMode,
    required this.canReconnect,
    required this.isLoading,
    required this.breakpoint,
    required this.onChangeThemeMode,
    required this.onToggleLocale,
    required this.onReconnect,
    required this.onOpenFullSchema,
    required this.onDisconnect,
  });

  IconData _themeIcon(ThemeMode mode) => switch (mode) {
        ThemeMode.light => PhosphorIconsRegular.sun,
        ThemeMode.dark => PhosphorIconsRegular.moon,
        ThemeMode.system => PhosphorIconsRegular.circleHalf,
      };

  Future<void> _openSessionMenu(BuildContext context) async {
    HapticFeedback.selectionClick();
    final theme = Theme.of(context);
    final nextLocaleCode = localeShortLabel == 'ES' ? 'EN' : 'ES';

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
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppTokens.accent(ctx).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    child: PhosphorIcon(
                      PhosphorIconsDuotone.database,
                      size: 20,
                      color: AppTokens.accent(ctx),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          databaseName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          connectionSubtitle,
                          style: AppTokens.monoStyle(
                            ctx,
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  _ConnectedPill(label: strings.connectedStatus, compact: true),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(),
              if (canReconnect)
                ListTile(
                  leading: const Icon(PhosphorIconsRegular.arrowsClockwise),
                  title: Text(strings.reconnectTooltip),
                  enabled: !isLoading && onReconnect != null,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    onReconnect?.call();
                  },
                ),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.treeStructure),
                title: Text(strings.fullSchemaTooltip),
                enabled: !isLoading,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onOpenFullSchema();
                },
              ),
              ListTile(
                leading: const Icon(PhosphorIconsRegular.globeSimple),
                title: Text(strings.languageOptionLabel(nextLocaleCode)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onToggleLocale();
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      strings.themeSectionLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CupertinoSlidingSegmentedControl<ThemeMode>(
                      groupValue: themeMode,
                      children: {
                        ThemeMode.light: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(strings.themeLightLabel),
                        ),
                        ThemeMode.dark: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(strings.themeDarkLabel),
                        ),
                        ThemeMode.system: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(strings.themeSystemLabel),
                        ),
                      },
                      onValueChanged: (mode) {
                        if (mode != null) {
                          HapticFeedback.selectionClick();
                          Navigator.of(ctx).pop();
                          onChangeThemeMode(mode);
                        }
                      },
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: Icon(
                  PhosphorIconsRegular.power,
                  color: theme.colorScheme.error,
                ),
                title: Text(
                  strings.disconnectTooltip,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                enabled: !isLoading,
                onTap: () {
                  Navigator.of(ctx).pop();
                  onDisconnect();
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
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTokens.accent(context).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              border: Border.all(
                color: AppTokens.accent(context).withValues(alpha: 0.3),
                width: 0.8,
              ),
            ),
            child: PhosphorIcon(
              PhosphorIconsDuotone.database,
              size: 20,
              color: AppTokens.accent(context),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        databaseName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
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
          const SizedBox(width: 8),
          if (isCompact)
            Material(
              color: AppTokens.surfaceElevated(context),
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                onTap: () => _openSessionMenu(context),
                child: Tooltip(
                  message: strings.sessionOptionsTooltip,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                      border: Border.all(
                        color: AppTokens.hairline(context),
                        width: 0.8,
                      ),
                    ),
                    child: const Icon(PhosphorIconsRegular.dotsThree, size: 22),
                  ),
                ),
              ),
            )
          else ...[
            PopupMenuButton<ThemeMode>(
              tooltip: strings.themeTooltip,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 168),
              onSelected: (mode) {
                HapticFeedback.selectionClick();
                onChangeThemeMode(mode);
              },
              child: SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: Icon(_themeIcon(themeMode), size: 18),
                ),
              ),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: ThemeMode.light,
                  child: Row(
                    children: [
                      const Icon(PhosphorIconsRegular.sun, size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(strings.themeLightLabel)),
                      if (themeMode == ThemeMode.light)
                        Icon(
                          PhosphorIconsRegular.check,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: ThemeMode.dark,
                  child: Row(
                    children: [
                      const Icon(PhosphorIconsRegular.moon, size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(strings.themeDarkLabel)),
                      if (themeMode == ThemeMode.dark)
                        Icon(
                          PhosphorIconsRegular.check,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: ThemeMode.system,
                  child: Row(
                    children: [
                      const Icon(PhosphorIconsRegular.circleHalf, size: 18),
                      const SizedBox(width: 10),
                      Expanded(child: Text(strings.themeSystemLabel)),
                      if (themeMode == ThemeMode.system)
                        Icon(
                          PhosphorIconsRegular.check,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                HapticFeedback.selectionClick();
                onToggleLocale();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(PhosphorIconsRegular.globeSimple, size: 16),
                    const SizedBox(width: 4),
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
                icon: const Icon(PhosphorIconsRegular.arrowsClockwise, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                visualDensity: VisualDensity.compact,
                onPressed: isLoading ? null : onReconnect,
              ),
            IconButton(
              tooltip: strings.fullSchemaTooltip,
              icon: const Icon(PhosphorIconsRegular.treeStructure, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              visualDensity: VisualDensity.compact,
              onPressed: isLoading ? null : onOpenFullSchema,
            ),
            IconButton(
              tooltip: strings.disconnectTooltip,
              icon: Icon(
                PhosphorIconsRegular.power,
                size: 18,
                color: theme.colorScheme.error,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              visualDensity: VisualDensity.compact,
              onPressed: isLoading ? null : onDisconnect,
            ),
          ],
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
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 10 : 10.5,
              fontWeight: FontWeight.w600,
              color: AppTokens.semanticGreen,
            ),
          ),
        ],
      ),
    );
  }
}
