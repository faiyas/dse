import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dse_procurement/widgets/horizontal_table_nav_wrapper.dart';

void main() {
  testWidgets('HorizontalTableNavWrapper renders child and scroll controls', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HorizontalTableNavWrapper(
            title: 'Test Table',
            child: SizedBox(
              width: 1500,
              height: 200,
              child: const Text('Wide Content'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Test Table'), findsOneWidget);
    expect(find.text('Wide Content'), findsOneWidget);
    expect(find.byType(HorizontalTableNavWrapper), findsOneWidget);
    expect(find.text('Left'), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);
  });

  testWidgets('HorizontalScrollArrowControls handles tap cleanly', (tester) async {
    final controller = ScrollController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              HorizontalScrollArrowControls(controller: controller),
              Expanded(
                child: SingleChildScrollView(
                  controller: controller,
                  scrollDirection: Axis.horizontal,
                  child: Container(width: 2000, height: 100, color: Colors.blue),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(HorizontalScrollArrowControls), findsOneWidget);
    expect(find.text('Right'), findsOneWidget);

    // Tap Right button
    await tester.tap(find.text('Right'));
    await tester.pumpAndSettle();

    expect(controller.offset, greaterThan(0));

    controller.dispose();
  });
}
