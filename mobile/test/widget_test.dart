import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/src/app.dart';

void main() {
  testWidgets('renders the MedChain splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: MedChainApp()));
    await tester.pump();
    expect(find.text('MedChain'), findsOneWidget);

    // Drain the splash navigation timer so no timer remains at test teardown.
    await tester.pump(const Duration(seconds: 3));
  });
}
