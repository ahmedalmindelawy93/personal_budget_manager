/// Pure logic behind the calculator-style amount keypad.
///
/// The expression is kept as a plain string using the ASCII '-' and the
/// symbols '×' and '÷'. Results are rounded to whole dinars.
class AmountCalculator {
  AmountCalculator._();

  static const int maxDigitsPerNumber = 13;
  static const int maxDecimals = 3;
  static const double _maxMagnitude = 9e15;

  static bool isOperator(String c) => c == '+' || c == '-' || c == '×' || c == '÷';

  /// Applies a key press and returns the new expression.
  /// Keys: '0'-'9', '00', '000', '.', '+', '-', '×', '÷', '=', 'C', '⌫'.
  static String press(String expr, String key) {
    switch (key) {
      case 'C':
        return '';
      case '⌫':
        return expr.isEmpty ? expr : expr.substring(0, expr.length - 1);
      case '=':
        {
          final v = evaluate(expr);
          return v == null ? expr : '$v';
        }
      case '+':
      case '-':
      case '×':
      case '÷':
        {
          if (expr.isEmpty) return expr;
          final last = expr[expr.length - 1];
          if (isOperator(last)) return expr.substring(0, expr.length - 1) + key;
          if (last == '.') return expr.substring(0, expr.length - 1) + key;
          return expr + key;
        }
      case '.':
        {
          final cur = _currentNumber(expr);
          if (cur.contains('.')) return expr;
          if (cur.isEmpty) return '${expr}0.';
          return '$expr.';
        }
      default:
        {
          if (!RegExp(r'^\d{1,3}$').hasMatch(key)) return expr;
          final cur = _currentNumber(expr);
          var k = key;
          if (cur.isEmpty && k.length > 1) k = '0'; // "00"/"000" on an empty number
          final dot = cur.indexOf('.');
          if (dot >= 0) {
            final decimals = cur.length - dot - 1;
            if (decimals + k.length > maxDecimals) return expr;
          }
          if (cur.replaceAll('.', '').length + k.length > maxDigitsPerNumber) return expr;
          if (cur == '0') {
            if (k.startsWith('0')) return expr; // no leading zeros
            return expr.substring(0, expr.length - 1) + k;
          }
          return expr + k;

        }
    }
  }

  static String _currentNumber(String expr) {
    var i = expr.length;
    while (i > 0 && !isOperator(expr[i - 1])) {
      i--;
    }
    return expr.substring(i);
  }

  /// Evaluates the expression (ignoring a dangling operator or dot).
  /// Returns null when the expression is empty or invalid (e.g. division by zero).
  static int? evaluate(String expr) {
    var e = expr;
    while (e.isNotEmpty && (isOperator(e[e.length - 1]) || e[e.length - 1] == '.')) {
      e = e.substring(0, e.length - 1);
    }
    if (e.isEmpty) return null;

    final numbers = <double>[];
    final ops = <String>[];
    final buf = StringBuffer();
    for (final ch in e.split('')) {
      if (isOperator(ch)) {
        if (buf.isEmpty) return null;
        final n = double.tryParse(buf.toString());
        if (n == null) return null;
        numbers.add(n);
        buf.clear();
        ops.add(ch);
      } else {
        buf.write(ch);
      }
    }
    final lastNum = double.tryParse(buf.toString());
    if (lastNum == null) return null;
    numbers.add(lastNum);

    // First pass: × and ÷.
    final nums2 = <double>[numbers.first];
    final ops2 = <String>[];
    for (var i = 0; i < ops.length; i++) {
      final op = ops[i];
      final rhs = numbers[i + 1];
      if (op == '×') {
        nums2[nums2.length - 1] = nums2.last * rhs;
      } else if (op == '÷') {
        if (rhs == 0) return null;
        nums2[nums2.length - 1] = nums2.last / rhs;
      } else {
        ops2.add(op);
        nums2.add(rhs);
      }
    }
    // Second pass: + and -.
    var result = nums2.first;
    for (var i = 0; i < ops2.length; i++) {
      result = ops2[i] == '+' ? result + nums2[i + 1] : result - nums2[i + 1];
    }
    if (result.isNaN || result.isInfinite || result.abs() > _maxMagnitude) return null;
    return result.round();
  }

  /// True when the expression contains an operator (so a preview result is useful).
  static bool hasOperator(String expr) => expr.split('').any(isOperator);
}
