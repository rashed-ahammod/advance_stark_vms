import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';

/// A search box that waits for the typing to stop.
///
/// The debounce is here rather than in the provider on purpose: a keystroke is
/// a UI event, and sending one request per letter would put six requests in
/// flight for "hiace" and leave the list showing whichever answered last.
/// Enter sends immediately, because somebody who presses it has finished.
class SearchField extends StatefulWidget {
  const SearchField({
    required this.onChanged,
    super.key,
    this.initial,
    this.placeholder = 'Search',
    this.debounce = const Duration(milliseconds: 350),
  });

  /// Called with the text once it has settled, or null when the box is empty.
  final ValueChanged<String?> onChanged;

  final String? initial;
  final String placeholder;

  /// Long enough to cover ordinary typing, short enough that the list does not
  /// feel detached from the box.
  final Duration debounce;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial ?? '',
  );
  Timer? _timer;

  @override
  void dispose() {
    // Left running, this would fire into a disposed widget's callback after
    // the screen was gone.
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onTyped(String text) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, () => _send(text));
    setState(() {});
  }

  void _send(String text) {
    final trimmed = text.trim();
    widget.onChanged(trimmed.isEmpty ? null : trimmed);
  }

  void _submit(String text) {
    _timer?.cancel();
    _send(text);
  }

  void _clear() {
    _timer?.cancel();
    _controller.clear();
    setState(() {});
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;

    return ShadInput(
      controller: _controller,
      placeholder: Text(widget.placeholder),
      onChanged: _onTyped,
      onSubmitted: _submit,
      textInputAction: TextInputAction.search,
      leading: Padding(
        padding: const EdgeInsets.only(left: Gap.xs),
        child: Icon(
          LucideIcons.search,
          size: Measure.iconSm,
          color: context.surfaces.inkFaint,
        ),
      ),
      // Only when there is something to clear: a permanent cross invites a
      // press that does nothing.
      trailing: hasText
          ? ShadButton.ghost(
              width: 24,
              height: 24,
              padding: EdgeInsets.zero,
              onPressed: _clear,
              child: const Icon(LucideIcons.x, size: Measure.iconSm),
            )
          : null,
    );
  }
}
