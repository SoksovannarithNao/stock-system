import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_system/core/core.dart';
import 'package:stock_system/main.dart';

void main() {
  testWidgets('every bottom-nav tab opens its screen', (tester) async {
    await tester.pumpWidget(const StockSystemApp());

    for (final label in ['Products', 'Stock', 'Dashboard']) {
      await tester.tap(find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.text(label),
      ));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, label), findsOneWidget);
    }
  });

  group('formatQuantity', () {
    test('adds thousand separators and keeps the sign', () {
      expect(0.formatQuantity(), '0');
      expect(999.formatQuantity(), '999');
      expect(1000.formatQuantity(), '1,000');
      expect(1234567.formatQuantity(), '1,234,567');
      expect((-1234567).formatQuantity(), '-1,234,567');
      expect('-1,234'.formatQuantity(), '-1,234');
    });
  });

  test('truncate', () {
    expect('hello'.truncate(10), 'hello');
    expect('hello world'.truncate(5), 'hell…');
    expect('hello'.truncate(0), '');
  });
}
