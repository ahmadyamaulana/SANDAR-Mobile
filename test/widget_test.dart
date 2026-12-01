import 'package:flutter_test/flutter_test.dart';
import 'package:sandar_mobile/main.dart';

void main() {
  testWidgets('Halaman Login SANDAR tampil', (WidgetTester tester) async {
    await tester.pumpWidget(const SandarApp());
    expect(find.text('SANDAR'), findsOneWidget);
  });
}