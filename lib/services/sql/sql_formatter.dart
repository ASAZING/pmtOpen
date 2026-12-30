/// Lightweight SQL formatter and destructive-query detector.
class SqlFormatter {
  static const List<String> _newlineClauses = [
    'SELECT',
    'FROM',
    'WHERE',
    'LEFT JOIN',
    'RIGHT JOIN',
    'INNER JOIN',
    'OUTER JOIN',
    'FULL JOIN',
    'JOIN',
    'ON',
    'GROUP BY',
    'HAVING',
    'ORDER BY',
    'LIMIT',
    'OFFSET',
    'INSERT INTO',
    'VALUES',
    'UPDATE',
    'SET',
    'DELETE FROM',
    'UNION ALL',
    'UNION',
  ];

  static const List<String> _indentedClauses = ['AND', 'OR'];

  /// Formats a SQL query with readable line breaks and uppercased keywords
  /// while preserving single-quoted and double-quoted literals.
  static String format(String rawSql) {
    final trimmed = rawSql.trim();
    if (trimmed.isEmpty) return '';

    final tokens = _tokenizePreservingStrings(trimmed);
    final out = StringBuffer();
    var i = 0;

    while (i < tokens.length) {
      final tok = tokens[i];
      if (tok.isLiteral) {
        if (out.isNotEmpty && !out.toString().endsWith('\n')) {
          out.write(' ');
        }
        out.write(tok.text);
        i++;
        continue;
      }

      // Check two-word clauses first.
      final twoWord = (i + 1 < tokens.length && !tokens[i + 1].isLiteral)
          ? '${tok.text.toUpperCase()} ${tokens[i + 1].text.toUpperCase()}'
          : null;
      if (twoWord != null && _newlineClauses.contains(twoWord)) {
        if (out.isNotEmpty) out.write('\n');
        out.write(twoWord);
        i += 2;
        continue;
      }

      final upper = tok.text.toUpperCase();
      if (_newlineClauses.contains(upper)) {
        if (out.isNotEmpty) out.write('\n');
        out.write(upper);
        i++;
        continue;
      }

      if (_indentedClauses.contains(upper)) {
        if (out.isNotEmpty) out.write('\n  ');
        out.write(upper);
        i++;
        continue;
      }

      if (tok.text == ',' || tok.text == ';') {
        out.write(tok.text);
        i++;
        continue;
      }

      if (out.isNotEmpty &&
          !out.toString().endsWith('\n') &&
          !out.toString().endsWith('(')) {
        out.write(' ');
      }
      out.write(tok.text);
      i++;
    }

    return out.toString().trim();
  }

  static List<({String text, bool isLiteral})> _tokenizePreservingStrings(
    String sql,
  ) {
    final result = <({String text, bool isLiteral})>[];
    final buf = StringBuffer();
    var i = 0;

    void flushWord() {
      if (buf.isNotEmpty) {
        result.add((text: buf.toString(), isLiteral: false));
        buf.clear();
      }
    }

    while (i < sql.length) {
      final ch = sql[i];
      if (ch == "'" || ch == '"') {
        flushWord();
        final quote = ch;
        final lit = StringBuffer(quote);
        i++;
        while (i < sql.length) {
          final c = sql[i];
          lit.write(c);
          if (c == quote) {
            if (i + 1 < sql.length && sql[i + 1] == quote) {
              i++;
              lit.write(sql[i]);
            } else {
              break;
            }
          }
          i++;
        }
        result.add((text: lit.toString(), isLiteral: true));
        i++;
        continue;
      }

      if (RegExp(r'\s').hasMatch(ch)) {
        flushWord();
        i++;
        continue;
      }

      if (ch == ',' || ch == ';') {
        flushWord();
        result.add((text: ch, isLiteral: false));
        i++;
        continue;
      }

      buf.write(ch);
      i++;
    }
    flushWord();
    return result;
  }
}

/// Checks whether a SQL statement is potentially destructive and should ask
/// for user confirmation before execution.
class SqlSafetyChecker {
  static final _stripStringsRe = RegExp(r"'(?:''|[^'])*'");
  static final _stripDollarStringsRe = RegExp(r'\$([A-Za-z0-9_]*)\$[\s\S]*?\$\1\$');
  static final _stripLineCommentsRe = RegExp(r'--[^\n]*');
  static final _stripBlockCommentsRe = RegExp(r'/\*[\s\S]*?\*/');
  static final _destructiveRe = RegExp(r'\b(DROP|TRUNCATE|ALTER|DELETE)\b');
  static final _updateRe = RegExp(r'\bUPDATE\b');
  static final _whereRe = RegExp(r'\bWHERE\b');

  static bool requiresConfirmation(String rawSql) {
    final cleaned = rawSql
        .replaceAll(_stripBlockCommentsRe, ' ')
        .replaceAll(_stripLineCommentsRe, ' ')
        .replaceAll(_stripDollarStringsRe, "''")
        .replaceAll(_stripStringsRe, "''")
        .toUpperCase();

    for (final rawStmt in cleaned.split(';')) {
      final stmt = rawStmt.trim();
      if (stmt.isEmpty) continue;
      if (_destructiveRe.hasMatch(stmt)) {
        return true;
      }

      // Strip parenthesized subqueries/CTEs so a WHERE inside a CTE or SET
      // subquery cannot mask an unfiltered top-level UPDATE.
      final topLevel = _stripParenthesized(stmt);
      final updateMatch = _updateRe.firstMatch(topLevel);
      if (updateMatch != null) {
        final afterUpdate = topLevel.substring(updateMatch.end);
        if (!_whereRe.hasMatch(afterUpdate)) {
          return true;
        }
      }
    }
    return false;
  }

  static String _stripParenthesized(String sql) {
    final buf = StringBuffer();
    var depth = 0;
    for (var i = 0; i < sql.length; i++) {
      final ch = sql[i];
      if (ch == '(') {
        depth++;
        buf.write(' ');
      } else if (ch == ')') {
        if (depth > 0) depth--;
        buf.write(' ');
      } else if (depth == 0) {
        buf.write(ch);
      }
    }
    return buf.toString();
  }
}
