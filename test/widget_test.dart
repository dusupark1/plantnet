import 'package:flutter_test/flutter_test.dart';
import 'package:plantnet/main.dart';

void main() {
  testWidgets('PlantNet app shows the identification screen', (tester) async {
    await tester.pumpWidget(const PlantNetApp());
    expect(find.text('What plant is this?'), findsOneWidget);
    expect(find.text('Identify plant'), findsOneWidget);
  });
}
