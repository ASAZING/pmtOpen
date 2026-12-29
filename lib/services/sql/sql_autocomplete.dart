import '../../models/db_types.dart';

/// Category of a SQL autocomplete suggestion.
enum SqlSuggestionKind {
  table,
  column,
  function,
  keyword,
}

/// A single SQL autocomplete item with optional cursor offset adjustment.
class SqlSuggestion {
  final String label;
  final String insertText;
  final SqlSuggestionKind kind;
  final String? detail;
  final int cursorOffsetBack;

  const SqlSuggestion({
    required this.label,
    required this.insertText,
    required this.kind,
    this.detail,
    this.cursorOffsetBack = 0,
  });
}

/// Context-aware SQL autocomplete for tables, columns, functions, and keywords.
class SqlAutocomplete {
  static const List<SqlSuggestion> _functions = [
    SqlSuggestion(
      label: 'COUNT(*)',
      insertText: 'COUNT(*)',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
    ),
    SqlSuggestion(
      label: 'COUNT()',
      insertText: 'COUNT()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'SUM()',
      insertText: 'SUM()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'AVG()',
      insertText: 'AVG()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'MIN()',
      insertText: 'MIN()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'MAX()',
      insertText: 'MAX()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'COALESCE()',
      insertText: 'COALESCE()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'LOWER()',
      insertText: 'LOWER()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'UPPER()',
      insertText: 'UPPER()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'TRIM()',
      insertText: 'TRIM()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'LENGTH()',
      insertText: 'LENGTH()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'CONCAT()',
      insertText: 'CONCAT()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'SUBSTRING()',
      insertText: 'SUBSTRING()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'ROUND()',
      insertText: 'ROUND()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'ABS()',
      insertText: 'ABS()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'NOW()',
      insertText: 'NOW()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
    ),
    SqlSuggestion(
      label: 'CURRENT_DATE',
      insertText: 'CURRENT_DATE',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
    ),
    SqlSuggestion(
      label: 'CURRENT_TIMESTAMP',
      insertText: 'CURRENT_TIMESTAMP',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
    ),
    SqlSuggestion(
      label: 'DATE_TRUNC()',
      insertText: 'DATE_TRUNC()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
    SqlSuggestion(
      label: 'CAST()',
      insertText: 'CAST()',
      kind: SqlSuggestionKind.function,
      detail: 'fn',
      cursorOffsetBack: 1,
    ),
  ];

  static const List<String> _keywords = [
    'SELECT',
    'FROM',
    'WHERE',
    'AND',
    'OR',
    'NOT',
    'IN',
    'IS NULL',
    'IS NOT NULL',
    'LIKE',
    'ILIKE',
    'BETWEEN',
    'ORDER BY',
    'ASC',
    'DESC',
    'GROUP BY',
    'HAVING',
    'LIMIT',
    'OFFSET',
    'JOIN',
    'LEFT JOIN',
    'INNER JOIN',
    'ON',
    'AS',
    'DISTINCT',
    'INSERT INTO',
    'VALUES',
    'UPDATE',
    'SET',
    'DELETE FROM',
    'CASE WHEN',
    'THEN',
    'ELSE',
    'END',
  ];

  static final _tokenCharRe = RegExp(r'[a-zA-Z0-9_.]');
  static final _aliasRe = RegExp(
    r'\b(?:FROM|JOIN|UPDATE|INTO)\s+([a-zA-Z0-9_.]+)(?:\s+(?:AS\s+)?([a-zA-Z0-9_]+))?',
    caseSensitive: false,
  );

  /// Extracts the token range `[start, end)` immediately around/before [cursorOffset].
  static ({int start, int end, String token}) extractToken(
    String sql,
    int cursorOffset,
  ) {
    final safeCursor = cursorOffset.clamp(0, sql.length);
    var start = safeCursor;
    while (start > 0 && _tokenCharRe.hasMatch(sql[start - 1])) {
      start--;
    }
    return (
      start: start,
      end: safeCursor,
      token: sql.substring(start, safeCursor),
    );
  }

  /// Returns ranked SQL suggestions for the current cursor position.
  static List<SqlSuggestion> suggest({
    required String sql,
    required int cursorOffset,
    required List<TableInfo> tables,
    required Map<String, List<ColumnInfo>> columnsByTable,
    TableInfo? selectedTable,
    int maxResults = 16,
  }) {
    final tok = extractToken(sql, cursorOffset);
    final rawToken = tok.token;
    final lowerToken = rawToken.toLowerCase();

    final aliasMap = _extractTableAliases(sql, tables);
    final mentionedTables = _findMentionedTables(sql, tables, selectedTable);

    // 1. Dot-qualified completion: `table.col` or `alias.col`
    final dotIdx = rawToken.lastIndexOf('.');
    if (dotIdx != -1) {
      final qualifier = rawToken.substring(0, dotIdx).toLowerCase();
      final colPrefix = rawToken.substring(dotIdx + 1).toLowerCase();

      final targetTable = aliasMap[qualifier] ??
          _findTableByName(tables, qualifier);
      final cols = targetTable != null
          ? (columnsByTable[targetTable.qualifiedName] ?? const <ColumnInfo>[])
          : const <ColumnInfo>[];

      return cols
          .where((c) => c.name.toLowerCase().startsWith(colPrefix))
          .map(
            (c) => SqlSuggestion(
              label: c.name,
              insertText: '${rawToken.substring(0, dotIdx + 1)}${c.name}',
              kind: SqlSuggestionKind.column,
              detail: c.dataType,
            ),
          )
          .take(maxResults)
          .toList();
    }

    final prevWord = _previousKeyword(sql, tok.start);
    final expectsTable = const {
      'FROM',
      'JOIN',
      'INTO',
      'UPDATE',
      'TABLE',
    }.contains(prevWord);
    final expectsExpr = const {
      'SELECT',
      'WHERE',
      'AND',
      'OR',
      'ON',
      'BY',
      'HAVING',
      'SET',
      'DISTINCT',
    }.contains(prevWord);

    final results = <SqlSuggestion>[];
    final seen = <String>{};

    void addSuggestion(SqlSuggestion item) {
      final key = '${item.kind.name}:${item.label.toLowerCase()}';
      if (seen.add(key)) {
        results.add(item);
      }
    }

    bool matchesPrefix(String candidate) {
      if (lowerToken.isEmpty) return true;
      return candidate.toLowerCase().contains(lowerToken);
    }

    int prefixScore(String candidate) {
      if (lowerToken.isEmpty) return 0;
      final lc = candidate.toLowerCase();
      if (lc.startsWith(lowerToken)) return 0;
      return 1;
    }

    final tableSuggestions = tables
        .where((t) => matchesPrefix(t.name) || matchesPrefix(t.qualifiedName))
        .toList()
      ..sort((a, b) => prefixScore(a.name).compareTo(prefixScore(b.name)));

    final columnSuggestions = <SqlSuggestion>[];
    for (final t in mentionedTables) {
      final cols = columnsByTable[t.qualifiedName] ?? const <ColumnInfo>[];
      for (final c in cols) {
        if (matchesPrefix(c.name)) {
          columnSuggestions.add(
            SqlSuggestion(
              label: c.name,
              insertText: c.name,
              kind: SqlSuggestionKind.column,
              detail: '${t.name} · ${c.dataType}',
            ),
          );
        }
      }
    }
    columnSuggestions.sort(
      (a, b) => prefixScore(a.label).compareTo(prefixScore(b.label)),
    );

    final fnSuggestions = _functions
        .where((f) => matchesPrefix(f.label))
        .toList()
      ..sort((a, b) => prefixScore(a.label).compareTo(prefixScore(b.label)));

    final kwSuggestions = _keywords
        .where(matchesPrefix)
        .map(
          (kw) => SqlSuggestion(
            label: kw,
            insertText: kw,
            kind: SqlSuggestionKind.keyword,
          ),
        )
        .toList()
      ..sort((a, b) => prefixScore(a.label).compareTo(prefixScore(b.label)));

    if (expectsTable) {
      for (final t in tableSuggestions) {
        addSuggestion(
          SqlSuggestion(
            label: t.qualifiedName,
            insertText: t.qualifiedName,
            kind: SqlSuggestionKind.table,
            detail: t.schema.isNotEmpty ? t.schema : 'table',
          ),
        );
      }
      for (final kw in kwSuggestions) {
        addSuggestion(kw);
      }
    } else if (expectsExpr) {
      for (final c in columnSuggestions) {
        addSuggestion(c);
      }
      for (final f in fnSuggestions) {
        addSuggestion(f);
      }
      for (final t in tableSuggestions) {
        addSuggestion(
          SqlSuggestion(
            label: t.qualifiedName,
            insertText: t.qualifiedName,
            kind: SqlSuggestionKind.table,
            detail: t.schema.isNotEmpty ? t.schema : 'table',
          ),
        );
      }
      for (final kw in kwSuggestions) {
        addSuggestion(kw);
      }
    } else if (lowerToken.isEmpty) {
      for (final kw in kwSuggestions) {
        addSuggestion(kw);
      }
      for (final t in tableSuggestions) {
        addSuggestion(
          SqlSuggestion(
            label: t.qualifiedName,
            insertText: t.qualifiedName,
            kind: SqlSuggestionKind.table,
            detail: t.schema.isNotEmpty ? t.schema : 'table',
          ),
        );
      }
      for (final f in fnSuggestions) {
        addSuggestion(f);
      }
    } else {
      for (final c in columnSuggestions) {
        addSuggestion(c);
      }
      for (final t in tableSuggestions) {
        addSuggestion(
          SqlSuggestion(
            label: t.qualifiedName,
            insertText: t.qualifiedName,
            kind: SqlSuggestionKind.table,
            detail: t.schema.isNotEmpty ? t.schema : 'table',
          ),
        );
      }
      for (final f in fnSuggestions) {
        addSuggestion(f);
      }
      for (final kw in kwSuggestions) {
        addSuggestion(kw);
      }
    }

    return results.take(maxResults).toList();
  }

  /// Replaces the active token at [cursorOffset] with [suggestion].
  static ({String text, int selectionOffset}) applySuggestion(
    String sql,
    int cursorOffset,
    SqlSuggestion suggestion,
  ) {
    final tok = extractToken(sql, cursorOffset);
    final before = sql.substring(0, tok.start);
    final after = sql.substring(tok.end);
    final needsSpace = suggestion.cursorOffsetBack == 0 &&
        (after.isEmpty || !after.startsWith(RegExp(r'[\s,;)]')));
    final insertion =
        needsSpace ? '${suggestion.insertText} ' : suggestion.insertText;
    final newText = '$before$insertion$after';
    final newCursor = before.length +
        insertion.length -
        suggestion.cursorOffsetBack;
    return (text: newText, selectionOffset: newCursor);
  }

  static String? _previousKeyword(String sql, int tokenStart) {
    final before = sql.substring(0, tokenStart).trimRight();
    if (before.isEmpty) return null;
    final parts = before.split(RegExp(r'\s+'));
    if (parts.isEmpty) return null;
    return parts.last.toUpperCase();
  }

  static TableInfo? _findTableByName(List<TableInfo> tables, String raw) {
    final lower = raw.toLowerCase();
    for (final t in tables) {
      if (t.qualifiedName.toLowerCase() == lower ||
          t.name.toLowerCase() == lower) {
        return t;
      }
    }
    return null;
  }

  static Map<String, TableInfo> _extractTableAliases(
    String sql,
    List<TableInfo> tables,
  ) {
    final map = <String, TableInfo>{};
    for (final match in _aliasRe.allMatches(sql)) {
      final tableRaw = match.group(1);
      final aliasRaw = match.group(2);
      if (tableRaw == null) continue;
      final table = _findTableByName(tables, tableRaw);
      if (table == null) continue;
      map[table.name.toLowerCase()] = table;
      map[table.qualifiedName.toLowerCase()] = table;
      if (aliasRaw != null && !_keywords.contains(aliasRaw.toUpperCase())) {
        map[aliasRaw.toLowerCase()] = table;
      }
    }
    return map;
  }

  static List<TableInfo> _findMentionedTables(
    String sql,
    List<TableInfo> tables,
    TableInfo? selectedTable,
  ) {
    final lowerSql = sql.toLowerCase();
    final mentioned = <TableInfo>[];
    for (final t in tables) {
      if (lowerSql.contains(t.name.toLowerCase())) {
        mentioned.add(t);
      }
    }
    if (selectedTable != null && !mentioned.contains(selectedTable)) {
      mentioned.add(selectedTable);
    }
    return mentioned;
  }
}
