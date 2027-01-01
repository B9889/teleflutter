import 'package:flutter_test/flutter_test.dart';
import 'package:teleflutter_android/main.dart';

void main() {
  testWidgets('shows the StringSession connection screen', (tester) async {
    await tester.pumpWidget(const TeleflutterApp());
    expect(find.text('تسجيل جلسة تيليجرام'), findsOneWidget);
    expect(find.text('API ID'), findsOneWidget);
    expect(find.text('API Hash'), findsOneWidget);
  });
}
