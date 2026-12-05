import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// How numbers and dates are written, everywhere in the app.
///
/// One place, because a figure that reads `12000` in one card and `12,000` in
/// the next makes the reader wonder whether they are the same figure.
///
/// Note what is *not* here: a currency symbol. The backend stores a service's
/// cost as a plain decimal and names no currency anywhere - not in the entity,
/// not in the API documentation - so the app does not put one in front of it.
/// Printing a symbol the server never said would be a guess shown as fact; the
/// labels say "Cost" and the figures are grouped so they are readable.
class Fmt {
  const Fmt._();

  /// `DateFormat` needs its locale's symbols loaded before it will build, and
  /// does it once here rather than in `main`. Doing it in `main` would work
  /// for the app and then throw in every test and every tool that formats a
  /// date without starting the app - which is exactly what happened.
  ///
  /// The locale is fixed rather than taken from the device: the figures beside
  /// these dates are grouped in English digits, and a date in Bengali numerals
  /// next to `1,248` would read as two different documents.
  static bool _localeReady = false;

  static void _ensureLocale() {
    if (!_localeReady) {
      initializeDateFormatting('en');
      _localeReady = true;
    }
  }

  static final NumberFormat _grouped = NumberFormat.decimalPattern('en');
  static final NumberFormat _decimal = NumberFormat('#,##0.##', 'en');
  static final NumberFormat _compact = NumberFormat.compact(locale: 'en');

  static DateFormat get _day => DateFormat('d MMM yyyy', 'en');
  static DateFormat get _shortDay => DateFormat('d MMM', 'en');
  static DateFormat get _monthDay => DateFormat('d MMMM yyyy', 'en');

  /// A count: `1,248`.
  static String count(int value) => _grouped.format(value);

  /// A cost or a distance - two decimals at most, and only when they say
  /// something. `18,500` rather than `18,500.00`.
  static String amount(num? value) =>
      value == null ? '-' : _decimal.format(value);

  /// A figure for an input box: `18500`, `18500.5`. No grouping, because a
  /// field showing `18,500` would not parse back when it was saved again.
  static String plain(num value) {
    final whole = value.toInt();
    return value == whole ? '$whole' : '$value';
  }

  /// For a tight space, where the exact figure is one tap away: `12K`.
  static String compact(num value) => _compact.format(value);

  /// A file's size, in the units the server itself uses when it names the
  /// limit: `4.6 MB`, `812 KB`. Decimal, not binary, for the same reason -
  /// a "5 MB limit" beside a file the client called 4.8 MiB would not add up
  /// for the reader.
  static String fileSize(int? bytes) {
    if (bytes == null) {
      return '-';
    }
    if (bytes < 1000) {
      return '$bytes B';
    }
    if (bytes < 1000000) {
      return '${_decimal.format(bytes / 1000)} KB';
    }
    return '${_decimal.format(bytes / 1000000)} MB';
  }

  /// An odometer reading, which is always a whole number of kilometres.
  static String kilometres(num? value) =>
      value == null ? '-' : '${_grouped.format(value.round())} km';

  /// A day: `5 Dec 2026`. Every date in this API is a day, never an instant.
  static String day(DateTime? value) {
    if (value == null) {
      return '-';
    }
    _ensureLocale();
    return _day.format(value);
  }

  /// A day with no year, for a list where the year is already established.
  static String shortDay(DateTime? value) {
    if (value == null) {
      return '-';
    }
    _ensureLocale();
    return _shortDay.format(value);
  }

  /// A day written out, for a page's "as of" line.
  static String longDay(DateTime? value) {
    if (value == null) {
      return '-';
    }
    _ensureLocale();
    return _monthDay.format(value);
  }

  /// A countdown in words, from a day count the backend worked out.
  ///
  /// The sign carries the meaning: negative is in the past. The app never does
  /// this subtraction itself - the server counts every date against one
  /// "today", and a client that counted its own would disagree with the
  /// figures beside it whenever the two clocks differed or midnight passed
  /// while the page was open.
  static String inDays(int? days) {
    if (days == null) {
      return 'No date';
    }
    return switch (days) {
      0 => 'today',
      1 => 'tomorrow',
      -1 => 'yesterday',
      < 0 => '${-days} days ago',
      _ => 'in $days days',
    };
  }

  /// The same count, said as how late something is.
  static String overdueBy(int days) => switch (days) {
    0 => 'due today',
    1 => 'due tomorrow',
    -1 => 'overdue by a day',
    < 0 => 'overdue by ${-days} days',
    _ => 'due in $days days',
  };

  /// A window the backend configured: "within 30 days".
  static String window(int days) =>
      days == 1 ? 'within a day' : 'within $days days';

  /// `3 of 48`, for a filtered count against a total.
  static String of(int part, int whole) =>
      '${count(part)} of ${count(whole)}';
}
