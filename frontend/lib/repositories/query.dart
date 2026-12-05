/// Helpers shared by the repositories when they build a query.
library;

/// An empty search box is no search at all.
///
/// Sending `search=` would be a filter the backend has to interpret, and
/// "matches the empty string" is not what an untouched box means.
String? trimmedOrNull(String? value) {
  final trimmed = value?.trim();
  return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
}
