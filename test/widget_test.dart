import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tcb_live/widgets/common.dart';

void main() {
  testWidgets('LineBadge mostra o número da carreira sem quebrar linha',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: LineBadge(label: '1001', colorValue: 0xFFC62828),
          ),
        ),
      ),
    );
    expect(find.text('1001'), findsOneWidget);
    final text = tester.widget<Text>(find.text('1001'));
    expect(text.maxLines, 1);
  });

  testWidgets('EmptyState apresenta título e subtítulo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EmptyState(
            icon: Icons.bus_alert,
            title: 'Sem passagens',
            subtitle: 'Tenta mais tarde.',
          ),
        ),
      ),
    );
    expect(find.text('Sem passagens'), findsOneWidget);
    expect(find.text('Tenta mais tarde.'), findsOneWidget);
  });
}
