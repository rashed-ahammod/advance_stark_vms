import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/design.dart';
import '../providers/export_providers.dart';
import '../repositories/api_exception.dart';
import '../repositories/file_access.dart';
import 'notify.dart';

/// Takes the list's CSV and offers to save it.
///
/// Three answers, said differently, because they mean different things. The
/// file was written: the reader is told where. The reader dismissed the save
/// dialog: nothing is said, because they already know - a toast reading
/// "cancelled" tells them what they just did. This build has no way to write
/// a file at all: that is said plainly, and it is not the server's fault.
///
/// A refusal from the server is shown as the server wrote it. "This export
/// would contain 12000 rows, which is more than the limit of 10000. Narrow it
/// with the filters and try again" is the only sentence that tells the reader
/// what to do next, and no wording invented here could do better.
class ExportButton extends ConsumerWidget {
  const ExportButton({required this.kind, super.key, this.label = 'Export'});

  final ExportKind kind;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(exportProvider);
    final busy = running == kind;

    return ShadButton.outline(
      // Disabled while any export runs, not only this one: they all go
      // through one notifier, so a second press would be ignored anyway and a
      // live-looking button that does nothing is worse than a dull one.
      onPressed: running != null ? null : () => _run(context, ref),
      leading: Icon(
        busy ? LucideIcons.loader : LucideIcons.download,
        size: Measure.iconSm,
      ),
      child: Text(busy ? 'Exporting' : label),
    );
  }

  Future<void> _run(BuildContext context, WidgetRef ref) async {
    try {
      final result = await ref.read(exportProvider.notifier).run(kind);
      if (!context.mounted || result == null) {
        return;
      }
      if (result.savedAs case final path?) {
        showDone(context, 'Saved to $path');
      }
    } on FileAccessUnavailable catch (failure) {
      if (!context.mounted) {
        return;
      }
      // The rows were read; there is simply nowhere to put them.
      showProblem(context, failure.message);
    } on ApiException catch (failure) {
      if (!context.mounted) {
        return;
      }
      showFailure(context, failure, whileDoing: 'export the $label');
    }
  }
}
