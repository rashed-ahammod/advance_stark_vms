import 'package:json_annotation/json_annotation.dart';

part 'page_response.g.dart';

/// One page of a list, exactly as every list endpoint returns it.
///
/// There is no page count and no total page number: the backend answers
/// `hasNext` instead, which is what an infinite list actually needs and what
/// lets it avoid a second count query on a filtered list. `totalElements` is
/// there for the "N vehicles" line above the list.
@JsonSerializable(genericArgumentFactories: true)
class PageResponse<T> {
  const PageResponse({
    required this.content,
    required this.hasNext,
    required this.totalElements,
  });

  final List<T> content;
  final bool hasNext;
  final int totalElements;

  /// Reads better at a call site that asks whether to stop fetching.
  bool get last => !hasNext;

  bool get isEmpty => content.isEmpty;

  factory PageResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Object? json) fromJsonT,
  ) => _$PageResponseFromJson(json, fromJsonT);

  Map<String, dynamic> toJson(Object? Function(T value) toJsonT) =>
      _$PageResponseToJson(this, toJsonT);
}
