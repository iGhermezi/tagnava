// TagNava smoke test: the app opens and shows its hero title.

import 'package:flutter_test/flutter_test.dart';

import 'package:tunetag/main.dart';

void main() {
  testWidgets('App opens with hero title', (WidgetTester tester) async {
    await tester.pumpWidget(const TagNavaApp());
    await tester.pump();

    expect(find.text('تگ، کاور و متن آهنگ‌ها را مرتب کن'), findsOneWidget);
  });
}
