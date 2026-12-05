import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/design.dart';

/// One dropdown filter, with "any" as its resting state.
///
/// The unfiltered state is the placeholder rather than an option in the list:
/// a row reading "Any status" would sit among the real statuses as though it
/// were one of them. Choosing the value that is already chosen clears it, and
/// the list's own "Clear filters" button is the obvious way out.
class FilterSelect<T> extends StatelessWidget {
  const FilterSelect({
    required this.placeholder,
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
    this.width = 160,
  });

  /// What the control says while nothing is chosen - "Any status", not
  /// "Status", so an untouched filter reads as a state rather than a label.
  final String placeholder;

  final List<(T, String)> options;
  final T? selected;
  final ValueChanged<T?> onChanged;
  final double width;

  @override
  Widget build(BuildContext context) {
    final labels = {for (final (value, label) in options) value: label};

    return SizedBox(
      width: width,
      child: ShadSelect<T>(
        // Keyed by the selection so that clearing the filters elsewhere is
        // reflected here: the control takes an initial value, not a bound one.
        key: ValueKey(selected),
        initialValue: selected,
        placeholder: Text(placeholder),
        allowDeselection: true,
        onChanged: onChanged,
        selectedOptionBuilder: (context, value) =>
            Text(labels[value] ?? '$value'),
        options: [
          for (final (value, label) in options)
            ShadOption<T>(value: value, child: Text(label)),
        ],
      ),
    );
  }
}

/// The sort control: which field, and which way.
///
/// The fields come from `GET /api/meta`, which reports the backend's own
/// `SORTABLE_FIELDS`, so the menu cannot offer a field that would come back as
/// a `400`. While the metadata is still loading the control is disabled rather
/// than guessing a list.
class SortControl extends StatelessWidget {
  const SortControl({
    required this.fields,
    required this.selected,
    required this.ascending,
    required this.onField,
    required this.onDirection,
    super.key,
  });

  /// Field name as the wire spells it, paired with how it reads.
  final List<(String, String)> fields;

  final String? selected;
  final bool ascending;
  final ValueChanged<String> onField;
  final VoidCallback onDirection;

  @override
  Widget build(BuildContext context) {
    final labels = {for (final (field, label) in fields) field: label};

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 184,
          child: ShadSelect<String>(
            key: ValueKey(selected),
            enabled: fields.isNotEmpty,
            initialValue: selected,
            placeholder: Text(
              fields.isEmpty ? 'Loading sort options' : 'Sort by',
            ),
            onChanged: (field) {
              if (field != null) {
                onField(field);
              }
            },
            selectedOptionBuilder: (context, value) =>
                Text('Sort: ${labels[value] ?? value}'),
            options: [
              for (final (field, label) in fields)
                ShadOption<String>(value: field, child: Text(label)),
            ],
          ),
        ),
        const SizedBox(width: Gap.sm),
        ShadTooltip(
          builder: (context) =>
              Text(ascending ? 'Lowest first' : 'Highest first'),
          child: ShadButton.outline(
            onPressed: fields.isEmpty ? null : onDirection,
            // The arrow is the state, so it carries a label of its own for a
            // reader who cannot see which way it points.
            child: Icon(
              ascending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
              size: Measure.iconSm,
              semanticLabel: ascending ? 'Ascending' : 'Descending',
            ),
          ),
        ),
      ],
    );
  }
}
