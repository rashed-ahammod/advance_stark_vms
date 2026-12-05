import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/vehicle_document.dart';
import '../providers/api_providers.dart';
import '../providers/document_providers.dart';
import '../providers/file_providers.dart';
import '../repositories/api_exception.dart';
import '../repositories/file_access.dart';
import '../widgets/app_card.dart';
import '../widgets/countdown_badge.dart';
import '../widgets/notify.dart';
import '../widgets/section_header.dart';
import 'document_form_sheet.dart';

/// What can be done to one paper.
///
/// Renewing and deleting both reach the paper through the vehicle that owns
/// it, because that is where the backend keeps them. Saving a copy fetches the
/// bytes only when it is asked for: a list of papers never downloads the
/// scans.
Future<void> showDocumentActions(
  BuildContext context, {
  required VehicleDocument document,
  void Function(VehicleDocument? updated)? onDone,
}) {
  return showShadSheet<void>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) =>
        _DocumentActions(document: document, onDone: onDone),
  );
}

class _DocumentActions extends ConsumerStatefulWidget {
  const _DocumentActions({required this.document, this.onDone});

  final VehicleDocument document;
  final void Function(VehicleDocument? updated)? onDone;

  @override
  ConsumerState<_DocumentActions> createState() => _DocumentActionsState();
}

class _DocumentActionsState extends ConsumerState<_DocumentActions> {
  String? _busy;

  VehicleDocument get _document => widget.document;

  String get _kind => _document.documentType.label.toLowerCase();

  /// Saves the scan where the reader chooses. Two things can go wrong and they
  /// are not the same: the server may refuse the download, or this build may
  /// have no way to write a file. Both are said in their own words.
  Future<void> _saveCopy() async {
    if (_busy != null) {
      return;
    }
    setState(() => _busy = 'save');

    try {
      final file = await ref
          .read(documentRepositoryProvider)
          .downloadFile(_document.vehicleId, _document.id);
      if (!mounted) {
        return;
      }

      final path = await ref.read(fileAccessProvider).save(
        suggestedName: file.fileName,
        bytes: file.bytes,
      );
      if (!mounted) {
        return;
      }
      setState(() => _busy = null);

      // Null is a choice, not a failure: the reader closed the dialog.
      if (path != null) {
        showDone(context, 'Saved as ${file.fileName}');
      }
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = null);
      showFailure(context, failure, whileDoing: 'read the $_kind');
    } on FileAccessUnavailable catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = null);
      // Not showFailure: the server answered with the scan, and it is this
      // build that has nowhere to put it.
      showProblem(context, failure.message);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog.alert(
        title: Text('Delete this $_kind?'),
        description: Text(
          _document.archived
              ? 'The scan goes with it. This paper was already renewed, so '
                    'deleting it removes the trail, not the paper in force.'
              : 'The scan goes with it. Anything this paper renewed becomes '
                    'the one in force again, which may be a lapsed paper.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete paper'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _busy = 'delete');
    try {
      await ref
          .read(documentListProvider.notifier)
          .delete(_document.vehicleId, _document.id);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop();
      widget.onDone?.call(null);
      showDone(context, 'The $_kind was deleted');
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _busy = null);
      showFailure(context, failure, whileDoing: 'delete the $_kind');
    }
  }

  Future<void> _openForm(DocumentFormMode mode) async {
    final saved = await showDocumentForm(
      context,
      vehicleId: _document.vehicleId,
      mode: mode,
      vehicleNumber: _document.vehicleNumber,
      document: _document,
    );
    if (!mounted || saved == null) {
      return;
    }
    Navigator.of(context).pop();
    widget.onDone?.call(saved);
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;

    return ShadSheet(
      title: Text(_document.documentType.label),
      description: Text(_document.vehicleNumber),
      constraints: compact ? null : const BoxConstraints(maxWidth: 460),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CountdownBadge(
                status: _document.expiryStatus,
                days: _document.daysUntilExpiry,
              ),
              if (_document.archived) ...[
                const SizedBox(width: Gap.sm),
                Text('Renewed', style: context.texts.muted),
              ],
            ],
          ),
          const SizedBox(height: Gap.md),
          Text(
            '${_document.fileName ?? 'No file name'} · '
            '${Fmt.fileSize(_document.fileSize)}',
            style: context.texts.muted.copyWith(
              fontFeatures: AppTheme.numericFeatures,
            ),
          ),
          const SizedBox(height: Gap.lg),
          const SectionHeader(title: 'The scan'),
          const SizedBox(height: Gap.md),
          _Action(
            icon: LucideIcons.download,
            label: 'Save a copy',
            detail: 'Keeps the name it was uploaded under',
            busy: _busy == 'save',
            enabled: _busy == null,
            onPressed: _saveCopy,
          ),
          const SizedBox(height: Gap.xl),
          const SectionHeader(title: 'The paper'),
          const SizedBox(height: Gap.md),
          if (!_document.archived) ...[
            _Action(
              icon: LucideIcons.fileUp,
              label: 'Renew it',
              detail: 'A new scan and new dates, under the same kind',
              enabled: _busy == null,
              onPressed: () => _openForm(DocumentFormMode.renew),
            ),
            const SizedBox(height: Gap.sm),
          ],
          _Action(
            icon: LucideIcons.pencil,
            label: 'Correct the details',
            detail: 'Number, dates and notes - not the scan',
            enabled: _busy == null,
            onPressed: () => _openForm(DocumentFormMode.correct),
          ),
          const SizedBox(height: Gap.sm),
          _Action(
            icon: LucideIcons.trash2,
            label: 'Delete paper',
            detail: _document.archived
                ? 'Removes this step of the trail'
                : 'Whatever it renewed becomes current again',
            destructive: true,
            busy: _busy == 'delete',
            enabled: _busy == null,
            onPressed: _confirmDelete,
          ),
        ],
      ),
    );
  }
}

/// One pressable line in the sheet; a card rather than a button, because these
/// rows carry a second line and a button's height is fixed by its size.
class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onPressed,
    this.enabled = true,
    this.busy = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onPressed;
  final bool enabled;
  final bool busy;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;
    final ink = destructive
        ? context.toneColors(Tone.critical).accent
        : null;

    return AppCard(
      onTap: enabled ? onPressed : null,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.md,
        vertical: Gap.md,
      ),
      child: Row(
        children: [
          Icon(icon, size: Measure.iconMd, color: ink ?? surfaces.inkMuted),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  busy ? 'Working' : label,
                  style: texts.p.copyWith(
                    fontWeight: FontWeight.w600,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(detail, style: texts.muted, maxLines: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
