import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../models/db_types.dart';
import '../services/sql/sql_autocomplete.dart';

/// Multiline SQL textarea with an embedded IDE-style autocomplete popup
/// anchored to the cursor position inside the editor.
class SqlEditorBox extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String hintText;
  final String clearTooltip;
  final List<TableInfo> tables;
  final Map<String, List<ColumnInfo>> columnsByTable;
  final TableInfo? selectedTable;
  final int minLines;
  final int maxLines;
  final void Function(TableInfo table)? onPrefetchTable;
  final VoidCallback? onCleared;

  const SqlEditorBox({
    super.key,
    required this.controller,
    required this.labelText,
    required this.hintText,
    required this.clearTooltip,
    required this.tables,
    required this.columnsByTable,
    this.selectedTable,
    this.minLines = 7,
    this.maxLines = 14,
    this.onPrefetchTable,
    this.onCleared,
  });

  @override
  State<SqlEditorBox> createState() => _SqlEditorBoxState();
}

class _SqlEditorBoxState extends State<SqlEditorBox> {
  late final FocusNode _focusNode = FocusNode(onKeyEvent: _handleKeyEvent);
  final _popupScrollCtrl = ScrollController();
  bool _dismissedForCurrentToken = false;
  String _lastText = '';
  int _selectedIndex = 0;
  List<SqlSuggestion> _currentSuggestions = const [];

  static const _editorStyle = TextStyle(
    fontFamily: 'monospace',
    fontSize: 13,
    height: 1.4,
  );
  static const _contentPadding = EdgeInsets.fromLTRB(12, 12, 36, 12);

  @override
  void initState() {
    super.initState();
    _lastText = widget.controller.text;
    widget.controller.addListener(_onTextOrSelectionChanged);
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextOrSelectionChanged);
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    _popupScrollCtrl.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (!_focusNode.hasFocus) {
      _dismissedForCurrentToken = false;
    }
    setState(() {});
  }

  void _onTextOrSelectionChanged() {
    if (!mounted) return;
    final currentText = widget.controller.text;
    if (currentText != _lastText) {
      _lastText = currentText;
      _dismissedForCurrentToken = false;
      _selectedIndex = 0;
      final lower = currentText.toLowerCase();
      for (final t in widget.tables) {
        if (lower.contains(t.name.toLowerCase()) &&
            !widget.columnsByTable.containsKey(t.qualifiedName)) {
          widget.onPrefetchTable?.call(t);
        }
      }
    }
    setState(() {});
  }

  bool _shouldShowPopup(String sql, int cursorOffset) {
    if (!_focusNode.hasFocus || _dismissedForCurrentToken) return false;
    if (sql.trim().isEmpty) return false;
    final tok = SqlAutocomplete.extractToken(sql, cursorOffset);
    if (tok.token.isNotEmpty) return true;
    // Also show right after a trailing space following a SQL clause keyword.
    final before = sql.substring(0, cursorOffset);
    if (!before.endsWith(' ')) return false;
    final trimmed = before.trimRight().toUpperCase();
    return const [
      'SELECT',
      'FROM',
      'JOIN',
      'WHERE',
      'AND',
      'OR',
      'ON',
      'SET',
      'INTO',
      'UPDATE',
      'BY',
      'HAVING',
    ].any((kw) => trimmed.endsWith(kw));
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_currentSuggestions.isEmpty) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _selectedIndex = (_selectedIndex + 1) % _currentSuggestions.length;
      });
      _scrollToSelected();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _selectedIndex =
            (_selectedIndex - 1 + _currentSuggestions.length) %
                _currentSuggestions.length;
      });
      _scrollToSelected();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      final idx = _selectedIndex.clamp(0, _currentSuggestions.length - 1);
      _applySuggestion(_currentSuggestions[idx]);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      setState(() => _dismissedForCurrentToken = true);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scrollToSelected() {
    if (!_popupScrollCtrl.hasClients) return;
    const approxItemHeight = 32.0;
    final targetOffset = (_selectedIndex * approxItemHeight).clamp(
      0.0,
      _popupScrollCtrl.position.maxScrollExtent,
    );
    _popupScrollCtrl.jumpTo(targetOffset);
  }

  void _applySuggestion(SqlSuggestion suggestion) {
    final cursor = widget.controller.selection.baseOffset >= 0
        ? widget.controller.selection.baseOffset
        : widget.controller.text.length;
    final applied = SqlAutocomplete.applySuggestion(
      widget.controller.text,
      cursor,
      suggestion,
    );
    _dismissedForCurrentToken = true;
    _selectedIndex = 0;
    widget.controller.value = TextEditingValue(
      text: applied.text,
      selection: TextSelection.collapsed(offset: applied.selectionOffset),
    );
  }

  Offset _computeCaretOffset(String text, int cursorOffset, double maxWidth) {
    final safeOffset = cursorOffset.clamp(0, text.length);
    final painter = TextPainter(
      text: TextSpan(text: text, style: _editorStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: (maxWidth - _contentPadding.horizontal).clamp(40, 2000));

    final caret = painter.getOffsetForCaret(
      TextPosition(offset: safeOffset),
      Rect.zero,
    );
    return Offset(
      caret.dx + _contentPadding.left,
      caret.dy + _contentPadding.top,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sql = widget.controller.text;
    final cursor = widget.controller.selection.baseOffset >= 0
        ? widget.controller.selection.baseOffset
        : sql.length;

    final showPopup = _shouldShowPopup(sql, cursor);
    final suggestions = showPopup
        ? SqlAutocomplete.suggest(
            sql: sql,
            cursorOffset: cursor,
            tables: widget.tables,
            columnsByTable: widget.columnsByTable,
            selectedTable: widget.selectedTable,
            maxResults: 12,
          )
        : const <SqlSuggestion>[];
    _currentSuggestions = suggestions;
    final safeSelectedIndex = suggestions.isEmpty
        ? 0
        : _selectedIndex.clamp(0, suggestions.length - 1);

    final borderColor = _focusNode.hasFocus
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            widget.labelText,
            style: theme.textTheme.labelMedium?.copyWith(
              color: _focusNode.hasFocus
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final boxWidth = constraints.maxWidth;
            const popupWidth = 250.0;
            const popupMaxHeight = 156.0;
            final caret = _computeCaretOffset(sql, cursor, boxWidth);
            final lineHeight =
                (_editorStyle.fontSize ?? 13) * (_editorStyle.height ?? 1.4);

            // Estimate container height from minLines so the popup stays
            // comfortably inside the editor box.
            final minBoxHeight =
                widget.minLines * lineHeight + _contentPadding.vertical;

            final leftPos = caret.dx.clamp(
              8.0,
              (boxWidth - popupWidth - 8.0).clamp(8.0, boxWidth),
            );
            final fitsBelow =
                caret.dy + lineHeight + popupMaxHeight <= minBoxHeight;
            final topPos = fitsBelow
                ? caret.dy + lineHeight + 2
                : (caret.dy - popupMaxHeight - 2).clamp(4.0, minBoxHeight);

            return TextFieldTapRegion(
              child: Container(
                constraints: BoxConstraints(minHeight: minBoxHeight),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: borderColor,
                    width: _focusNode.hasFocus ? 1.5 : 1,
                  ),
                ),
                child: Stack(
                children: [
                  TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    minLines: widget.minLines,
                    maxLines: widget.maxLines,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: _editorStyle,
                    decoration: InputDecoration(
                      hintText: widget.hintText,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      contentPadding: _contentPadding,
                      isDense: true,
                    ),
                  ),
                  if (sql.isNotEmpty)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: IconButton(
                        tooltip: widget.clearTooltip,
                        icon: const Icon(PhosphorIconsRegular.x, size: 17),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          widget.controller.clear();
                          widget.onCleared?.call();
                        },
                      ),
                    ),
                  if (suggestions.isNotEmpty)
                    Positioned(
                      left: leftPos,
                      top: topPos,
                      width: popupWidth.clamp(160, boxWidth - 16),
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(10),
                        color: theme.colorScheme.surfaceContainerHigh,
                        clipBehavior: Clip.antiAlias,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: popupMaxHeight,
                          ),
                          child: ListView.separated(
                            controller: _popupScrollCtrl,
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            shrinkWrap: true,
                            itemCount: suggestions.length,
                            separatorBuilder: (_, _) => Divider(
                              height: 1,
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.4),
                            ),
                            itemBuilder: (_, idx) {
                              final item = suggestions[idx];
                              final icon = switch (item.kind) {
                                SqlSuggestionKind.table =>
                                  PhosphorIconsRegular.table,
                                SqlSuggestionKind.column =>
                                  PhosphorIconsRegular.columns,
                                SqlSuggestionKind.function =>
                                  PhosphorIconsRegular.function,
                                SqlSuggestionKind.keyword =>
                                  PhosphorIconsRegular.code,
                              };
                              final iconColor = switch (item.kind) {
                                SqlSuggestionKind.table =>
                                  theme.colorScheme.primary,
                                SqlSuggestionKind.column =>
                                  theme.colorScheme.tertiary,
                                SqlSuggestionKind.function =>
                                  theme.colorScheme.secondary,
                                SqlSuggestionKind.keyword =>
                                  theme.colorScheme.onSurfaceVariant,
                              };
                              final isSelected = idx == safeSelectedIndex;
                              return InkWell(
                                onHover: (hovering) {
                                  if (hovering && _selectedIndex != idx) {
                                    setState(() => _selectedIndex = idx);
                                  }
                                },
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _applySuggestion(item);
                                  _focusNode.requestFocus();
                                },
                                child: Container(
                                  color: isSelected
                                      ? theme.colorScheme.primaryContainer
                                          .withValues(alpha: 0.45)
                                      : null,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(icon, size: 15, color: iconColor),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          item.label,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (item.detail != null) ...[
                                        const SizedBox(width: 6),
                                        Text(
                                          item.detail!,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            fontSize: 11,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              ),
            );
          },
        ),
      ],
    );
  }
}
