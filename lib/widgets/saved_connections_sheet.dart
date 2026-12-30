import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';
import '../theme/app_tokens.dart';

/// Dedicated modal module for browsing, connecting, editing, and deleting
/// saved database connection profiles.
class SavedConnectionsSheet extends StatelessWidget {
  final void Function(SavedConnection conn) onLoadIntoForm;

  const SavedConnectionsSheet({
    super.key,
    required this.onLoadIntoForm,
  });

  static Future<void> show(
    BuildContext context, {
    required void Function(SavedConnection conn) onLoadIntoForm,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SavedConnectionsSheet(onLoadIntoForm: onLoadIntoForm),
    );
  }

  Future<void> _connectSaved(BuildContext context, SavedConnection conn) async {
    final state = context.read<AppState>();
    final s = state.strings;
    String? passwordOverride;

    if (conn.type != SavedConnectionType.teleportDb &&
        conn.password.isEmpty) {
      final passCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(s.enterPasswordTitle),
          content: TextField(
            controller: passCtrl,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(
              labelText: s.passwordLabel,
              border: const OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(s.connectBtn),
            ),
          ],
        ),
      );
      passwordOverride = passCtrl.text;
      passCtrl.dispose();
      if (ok != true || !context.mounted) return;
    }

    Navigator.of(context).pop();
    try {
      await state.connectSaved(conn, passwordOverride: passwordOverride);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  Future<void> _deleteSaved(BuildContext context, SavedConnection conn) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(s.deleteConnectionTitle),
        content: Text(s.deleteConnectionBody(conn.name)),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.deleteBtn),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await state.deleteSavedConnection(conn.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final items = state.savedConnections;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                PhosphorIcon(
                  PhosphorIconsDuotone.bookmarksSimple,
                  color: AppTokens.accent(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.savedConnectionsCount(items.length),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(PhosphorIconsRegular.x, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PhosphorIcon(
                              PhosphorIconsDuotone.bookmarksSimple,
                              size: 42,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              s.noSavedConnectionsTitle,
                              style: Theme.of(context).textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              s.noSavedConnectionsBody,
                              style: Theme.of(context).textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollCtrl,
                      itemCount: items.length,
                      itemBuilder: (ctx, index) {
                        final conn = items[index];
                        final icon = switch (conn.type) {
                          SavedConnectionType.direct =>
                            PhosphorIconsDuotone.hardDrives,
                          SavedConnectionType.teleportDb =>
                            PhosphorIconsDuotone.key,
                          SavedConnectionType.teleportSsh =>
                            PhosphorIconsDuotone.plugsConnected,
                        };
                        return Card(
                          child: ListTile(
                            leading: PhosphorIcon(
                              icon,
                              color: AppTokens.accent(ctx),
                            ),
                            title: Text(
                              conn.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(conn.subtitle),
                            onTap: state.isLoading
                                ? null
                                : () => _connectSaved(context, conn),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: s.loadInFormTooltip,
                                  icon: const Icon(
                                    PhosphorIconsRegular.pencilSimple,
                                    size: 19,
                                  ),
                                  onPressed: state.isLoading
                                      ? null
                                      : () {
                                          Navigator.of(context).pop();
                                          onLoadIntoForm(conn);
                                        },
                                ),
                                IconButton(
                                  tooltip: s.deleteBtn,
                                  icon: const Icon(
                                    PhosphorIconsRegular.trash,
                                    size: 19,
                                  ),
                                  onPressed: state.isLoading
                                      ? null
                                      : () => _deleteSaved(context, conn),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
