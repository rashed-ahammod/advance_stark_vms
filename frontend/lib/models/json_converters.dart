import 'package:json_annotation/json_annotation.dart';

/// A Java `LocalDate` - a calendar day with no time and no zone.
///
/// Dart has only `DateTime`, and its `toIso8601String()` writes the time too,
/// which the backend refuses when it is parsing a `LocalDate`. So a day is
/// written back as the ten characters it arrived as. Reading needs no help:
/// `DateTime.parse('2026-12-05')` is local midnight on that day.
class LocalDateConverter implements JsonConverter<DateTime, String> {
  const LocalDateConverter();

  @override
  DateTime fromJson(String json) => DateTime.parse(json);

  @override
  String toJson(DateTime object) => _asDay(object);
}

/// The same, for a day that may be absent - an expiry date that was never
/// recorded, say. Absent stays absent rather than becoming today.
class NullableLocalDateConverter implements JsonConverter<DateTime?, String?> {
  const NullableLocalDateConverter();

  @override
  DateTime? fromJson(String? json) =>
      json == null ? null : DateTime.parse(json);

  @override
  String? toJson(DateTime? object) => object == null ? null : _asDay(object);
}

/// A calendar day as the backend spells it, for the places a date travels as
/// a query parameter rather than inside a JSON body - a maintenance list's
/// `from` and `to`, say.
String apiDay(DateTime value) => _asDay(value);

String _asDay(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year.toString().padLeft(4, '0')}-$month-$day';
}

/// Money, as the backend's `BigDecimal` reaches a JSON client.
///
/// It arrives as a JSON number - `18500.50` - which is already a double by the
/// time any converter sees it, so nothing is gained by holding it as a string.
/// A double carries about fifteen significant digits, far more than a service
/// bill needs, and every total this app shows is one the backend computed.
/// Totals are never re-added here from rows on screen.
double? costFromJson(num? value) => value?.toDouble();
