import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:stark_vms_app/widgets/search_field.dart';

import 'harness.dart';

void main() {
  /// What the box has reported, in order. Null is "the box is empty", which is
  /// a different instruction to the list than an empty string would be.
  late List<String?> reported;

  setUp(() => reported = <String?>[]);

  Future<void> pumpField(WidgetTester tester, {String? initial}) async {
    await tester.pumpWidget(
      wrapped(
        SizedBox(
          width: 360,
          child: SearchField(initial: initial, onChanged: reported.add),
        ),
      ),
    );
  }

  testWidgets('typing reports once, not once per letter', (tester) async {
    await pumpField(tester);

    // A letter at a time, each well inside the debounce window.
    for (final text in ['h', 'hi', 'hia', 'hiac', 'hiace']) {
      await tester.enterText(find.byType(ShadInput), text);
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(reported, isEmpty, reason: 'it reported while still being typed in');

    await tester.pump(const Duration(milliseconds: 400));

    // The point of the debounce: five keystrokes would otherwise be five
    // requests, and the list would show whichever answered last.
    expect(reported, ['hiace']);
  });

  testWidgets('pressing enter does not wait for the debounce', (tester) async {
    await pumpField(tester);

    await tester.enterText(find.byType(ShadInput), 'truck');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(reported, ['truck']);

    // And the timer it cancelled does not fire a second time.
    await tester.pump(const Duration(milliseconds: 400));
    expect(reported, ['truck']);
  });

  testWidgets('an empty box reports null rather than an empty search', (
    tester,
  ) async {
    await pumpField(tester, initial: 'hiace');

    await tester.enterText(find.byType(ShadInput), '');
    await tester.pump(const Duration(milliseconds: 400));

    expect(reported, [null]);
  });

  testWidgets('whitespace is not a search', (tester) async {
    await pumpField(tester);

    await tester.enterText(find.byType(ShadInput), '   ');
    await tester.pump(const Duration(milliseconds: 400));

    expect(reported, [null]);
  });

  testWidgets('the clear button appears only when there is text', (
    tester,
  ) async {
    await pumpField(tester);
    expect(find.byIcon(LucideIcons.x), findsNothing);

    await tester.enterText(find.byType(ShadInput), 'bus');
    await tester.pump();
    expect(find.byIcon(LucideIcons.x), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();

    // Cleared at once - somebody who presses the cross has finished deciding.
    expect(reported, [null]);
    expect(find.byIcon(LucideIcons.x), findsNothing);
  });

  testWidgets('a pending report is dropped when the field goes away', (
    tester,
  ) async {
    await pumpField(tester);
    await tester.enterText(find.byType(ShadInput), 'van');
    await tester.pump(const Duration(milliseconds: 60));

    await tester.pumpWidget(wrapped(const SizedBox()));
    await tester.pump(const Duration(milliseconds: 400));

    // The timer was cancelled in dispose; left running it would call back
    // into a widget that is no longer there.
    expect(reported, isEmpty);
  });
}
