import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mobile/app/clockai_app.dart';

void main() {
  testWidgets('ClockAI splash renders', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: ClockAiApp()));
    await tester.pump();

    expect(find.text('ClockAI'), findsOneWidget);
  });
}
