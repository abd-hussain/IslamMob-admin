import 'package:flutter_test/flutter_test.dart';
import 'package:islam_mob_admin/main.dart';

void main() {
  testWidgets('The panel starts and says which environment it manages', (
    tester,
  ) async {
    await tester.pumpWidget(const AdminApp());
    expect(find.text('Environment: development'), findsOneWidget);
  });
}
