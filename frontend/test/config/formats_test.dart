import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/formats.dart';

void main() {
  group('counts and amounts', () {
    test('a count is grouped, so four figures read as four figures', () {
      expect(Fmt.count(0), '0');
      expect(Fmt.count(1248), '1,248');
      expect(Fmt.count(120000), '120,000');
    });

    test('an amount shows decimals only when it has them', () {
      expect(Fmt.amount(18500), '18,500');
      expect(Fmt.amount(18500.5), '18,500.5');
      expect(Fmt.amount(18500.75), '18,500.75');
      // A cost of 18,500.00 is not more precise than 18,500.
      expect(Fmt.amount(18500.00), '18,500');
    });

    test('a missing amount is a dash, not a zero', () {
      // The backend sends null for a service whose cost was never recorded,
      // and showing 0 would claim it was free.
      expect(Fmt.amount(null), '-');
      expect(Fmt.kilometres(null), '-');
    });

    test('an odometer reading is whole kilometres', () {
      expect(Fmt.kilometres(50000), '50,000 km');
      expect(Fmt.kilometres(50000.4), '50,000 km');
    });
  });

  group('days', () {
    test('a day is written the way a date is read aloud', () {
      expect(Fmt.day(DateTime(2026, 12, 5)), '5 Dec 2026');
      expect(Fmt.longDay(DateTime(2026, 12, 5)), '5 December 2026');
      expect(Fmt.shortDay(DateTime(2026, 12, 5)), '5 Dec');
    });

    test('a missing date is a dash', () {
      expect(Fmt.day(null), '-');
    });

    test('a countdown says it in words, and the sign carries the past', () {
      expect(Fmt.inDays(0), 'today');
      expect(Fmt.inDays(1), 'tomorrow');
      expect(Fmt.inDays(12), 'in 12 days');
      expect(Fmt.inDays(-1), 'yesterday');
      expect(Fmt.inDays(-4), '4 days ago');
      // No date is not a zero countdown.
      expect(Fmt.inDays(null), 'No date');
    });

    test('a due date says how late it is, which is what gets acted on', () {
      expect(Fmt.overdueBy(0), 'due today');
      expect(Fmt.overdueBy(1), 'due tomorrow');
      expect(Fmt.overdueBy(9), 'due in 9 days');
      expect(Fmt.overdueBy(-1), 'overdue by a day');
      expect(Fmt.overdueBy(-30), 'overdue by 30 days');
    });

    test('the warning window is quoted, never assumed', () {
      // The backend configures it; the UI repeats whatever it was told.
      expect(Fmt.window(30), 'within 30 days');
      expect(Fmt.window(7), 'within 7 days');
      expect(Fmt.window(1), 'within a day');
    });
  });

  test('a part of a whole is grouped on both sides', () {
    expect(Fmt.of(20, 1480), '20 of 1,480');
  });
}
