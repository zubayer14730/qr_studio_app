import 'package:flutter_test/flutter_test.dart';
import 'package:qr_code_scanner_generet/main.dart';

void main() {
  testWidgets('QR Studio home screen loads', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('QR Studio'), findsOneWidget);
    expect(find.text('Scan QR Code'), findsOneWidget);
    expect(find.text('Generate QR Code'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Game'), findsOneWidget);
  });
}