import 'package:flutter_test/flutter_test.dart';
import 'package:personal_budget_manager/core/calculator.dart';

String keys(List<String> ks) => ks.fold('', AmountCalculator.press);

void main() {
  group('AmountCalculator', () {
    test('digits build a number', () {
      expect(keys(['1', '2', '5', '0', '0', '0']), '125000');
      expect(AmountCalculator.evaluate('125000'), 125000);
    });

    test('00 and 000 keys speed up large amounts', () {
      expect(keys(['5', '000']), '5000');
      expect(keys(['2', '5', '00', '000']), '2500000');
      expect(keys(['000']), '0');
    });

    test('no leading zeros', () {
      expect(keys(['0', '0', '7']), '7');
      expect(keys(['0', '5']), '5');
    });

    test('arithmetic with precedence', () {
      expect(AmountCalculator.evaluate('2+3×4'), 14);
      expect(AmountCalculator.evaluate('10-4÷2'), 8);
      expect(AmountCalculator.evaluate('1000×3-500'), 2500);
    });

    test('equals replaces the expression with its result', () {
      expect(keys(['5', '000', '+', '2', '500', '=']), '7500');
    });

    test('operators replace each other and cannot lead', () {
      expect(keys(['+', '5']), '5');
      expect(keys(['5', '+', '×', '2']), '5×2');
    });

    test('dangling operator is ignored in the result', () {
      expect(AmountCalculator.evaluate('500+'), 500);
    });

    test('decimal input is limited and rounded to whole dinars', () {
      expect(keys(['1', '.', '5']), '1.5');
      expect(keys(['1', '.', '5', '.']), '1.5');
      expect(AmountCalculator.evaluate('1.5'), 2);
      expect(AmountCalculator.evaluate('1.4'), 1);
      expect(keys(['.', '5']), '0.5');
      expect(keys(['1', '.', '1', '2', '3', '4']), '1.123');
    });

    test('floating point noise does not leak into dinars', () {
      expect(AmountCalculator.evaluate('0.1+0.2'), 0);
      expect(AmountCalculator.evaluate('1000.1+2000.2'), 3000);
    });

    test('backspace and clear', () {
      expect(keys(['1', '2', '3', '⌫']), '12');
      expect(keys(['⌫']), '');
      expect(keys(['1', '2', 'C']), '');
    });

    test('invalid expressions return null', () {
      expect(AmountCalculator.evaluate(''), isNull);
      expect(AmountCalculator.evaluate('5÷0'), isNull);
    });

    test('digit count per number is capped', () {
      var e = '';
      for (var i = 0; i < 30; i++) {
        e = AmountCalculator.press(e, '9');
      }
      expect(e.length, AmountCalculator.maxDigitsPerNumber);
    });
  });
}
