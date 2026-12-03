import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:stock_system/app/bootstrap.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app boots into the foundation screen', (tester) async {
    await bootstrap();
    await tester.pumpAndSettle();

    expect(find.text('Stock System'), findsWidgets);
    expect(find.text('Local database ready'), findsOneWidget);
    expect(find.text('Main'), findsOneWidget);
  });
}
