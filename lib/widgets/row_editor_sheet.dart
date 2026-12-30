import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:provider/provider.dart';

import '../models/db_types.dart';
import '../state/app_state.dart';
import '../theme/app_tokens.dart';

/// Modal bottom sheet for inserting a new row or updating an existing row.
class RowEditorSheet extends StatefulWidget {
  final TableInfo table;
  final List<ColumnInfo> columns;
  final Map<String, dynamic>? existingRow;
  final Future<void> Function(Map<String, dynamic> values) onSave;
  final Future<void> Function()? onDelete;

  const RowEditorSheet({
    super.key,
    required this.table,
    required this.columns,
    this.existingRow,
    required this.onSave,
    this.onDelete,
  });

  bool get isUpdate => existingRow != null;

  @override
  State<RowEditorSheet> createState() => _RowEditorSheetState();
}

class _RowEditorSheetState extends State<RowEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers;
  late final Map<String, bool> _isNull;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controllers = {};
    _isNull = {};

    for (final col in widget.columns) {
      final initial = widget.existingRow?[col.name];
      final startNull = widget.isUpdate
          ? initial == null
          : (col.isNullable && col.defaultValue != null);
      _isNull[col.name] = startNull;
      _controllers[col.name] = TextEditingController(
        text: initial == null ? '' : initial.toString(),
      );
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  dynamic _parseValue(ColumnInfo col, String raw) {
    final type = col.dataType.toLowerCase();
    if (type.contains('bool')) {
      final lower = raw.trim().toLowerCase();
      if (lower == 'true' || lower == '1' || lower == 't') return true;
      if (lower == 'false' || lower == '0' || lower == 'f') return false;
    }
    if (type.contains('int') || type.contains('serial')) {
      final n = int.tryParse(raw.trim());
      if (n != null) return n;
    }
    if (type.contains('numeric') ||
        type.contains('decimal') ||
        type.contains('float') ||
        type.contains('double') ||
        type.contains('real')) {
      final d = double.tryParse(raw.trim());
      if (d != null) return d;
    }
    return raw;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final payload = <String, dynamic>{};
      for (final col in widget.columns) {
        final nullChecked = _isNull[col.name] ?? false;
        final text = _controllers[col.name]!.text;

        if (!widget.isUpdate && text.isEmpty && col.defaultValue != null) {
          // Let the database apply its DEFAULT value when inserting.
          continue;
        }
        if (widget.isUpdate && col.isPrimaryKey) {
          // Primary keys are used in WHERE, not overwritten by default.
          continue;
        }

        if (nullChecked) {
          payload[col.name] = null;
        } else {
          payload[col.name] = _parseValue(col, text);
        }
      }

      await widget.onSave(payload);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmAndDelete() async {
    final onDelete = widget.onDelete;
    if (onDelete == null) return;
    final s = context.read<AppState>().strings;
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(s.deleteRowConfirmTitle),
        content: Text(s.deleteRowConfirmBody),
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
    if (ok != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await onDelete();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>().strings;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              PhosphorIcon(
                widget.isUpdate
                    ? PhosphorIconsDuotone.pencilSimple
                    : PhosphorIconsDuotone.plusSquare,
                color: AppTokens.accent(context),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.isUpdate ? "UPDATE" : "INSERT"} · ${widget.table.name}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                icon: const Icon(PhosphorIconsRegular.x, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Flexible(
            child: Form(
              key: _formKey,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.columns.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final col = widget.columns[index];
                  final isNull = _isNull[col.name] ?? false;
                  final readOnlyPk = widget.isUpdate && col.isPrimaryKey;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            col.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            col.dataType,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (col.isPrimaryKey) ...[
                            const SizedBox(width: 6),
                            const Chip(
                              label: Text('PK', style: TextStyle(fontSize: 10)),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                            ),
                          ],
                          const Spacer(),
                          if (col.isNullable && !readOnlyPk)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('NULL', style: TextStyle(fontSize: 12)),
                                const SizedBox(width: 4),
                                Switch.adaptive(
                                  value: isNull,
                                  onChanged: (v) {
                                    setState(() => _isNull[col.name] = v);
                                  },
                                ),
                              ],
                            ),
                        ],
                      ),
                      TextFormField(
                        controller: _controllers[col.name],
                        enabled: !isNull && !readOnlyPk,
                        decoration: InputDecoration(
                          border: const OutlineInputBorder(),
                          isDense: true,
                          hintText: col.defaultValue != null
                              ? 'Default: ${col.defaultValue}'
                              : (isNull ? 'NULL' : s.valuePlaceholder),
                        ),
                        validator: (val) {
                          if (readOnlyPk || isNull) return null;
                          if (!widget.isUpdate && col.defaultValue != null) {
                            return null;
                          }
                          if (!col.isNullable && (val == null || val.isEmpty)) {
                            return s.requiredFieldError;
                          }
                          return null;
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              if (widget.isUpdate && widget.onDelete != null) ...[
                OutlinedButton.icon(
                  onPressed: _saving ? null : _confirmAndDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const Icon(PhosphorIconsRegular.trash, size: 18),
                  label: Text(s.deleteBtn),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(PhosphorIconsRegular.floppyDisk, size: 18),
                  label: Text(
                    widget.isUpdate ? s.saveUpdateBtn : s.executeInsertBtn,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
