import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/context_ext.dart';

/// Calculator-style keypad. Always laid out left-to-right (like a real
/// calculator) regardless of the app language. Emits keys understood by
/// `AmountCalculator.press`.
class AmountKeypad extends StatelessWidget {
  const AmountKeypad({super.key, required this.onKey});

  final ValueChanged<String> onKey;

  static const List<List<String>> layout = [
    ['C', '⌫', '÷', '×'],
    ['7', '8', '9', '-'],
    ['4', '5', '6', '+'],
    ['1', '2', '3', '='],
    ['0', '00', '000', '.'],
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in layout)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (var i = 0; i < row.length; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: _KeyButton(label: row[i], onKey: onKey)),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({required this.label, required this.onKey});

  final String label;
  final ValueChanged<String> onKey;

  bool get _isOperator => const {'+', '-', '×', '÷'}.contains(label);

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final Color bg;
    final Color fg;
    if (label == '=') {
      bg = cs.primary;
      fg = cs.onPrimary;
    } else if (label == 'C') {
      bg = cs.errorContainer;
      fg = cs.onErrorContainer;
    } else if (_isOperator || label == '⌫') {
      bg = cs.secondaryContainer;
      fg = cs.onSecondaryContainer;
    } else {
      bg = cs.surfaceContainerHighest;
      fg = cs.onSurface;
    }

    final Widget child = label == '⌫'
        ? Icon(Icons.backspace_outlined, color: fg, size: 22)
        : Text(
            label == '-' ? '−' : label,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: fg),
          );

    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: ValueKey('key_$label'),
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            onKey(label);
          },
          onLongPress: label == '⌫' ? () => onKey('C') : null,
          child: SizedBox(height: 52, child: Center(child: child)),
        ),
      ),
    );
  }
}
