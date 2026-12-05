import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/api_meta.dart';
import '../models/vehicle_document.dart';
import '../providers/document_providers.dart';
import '../providers/file_providers.dart';
import '../providers/meta_providers.dart';
import '../repositories/api_exception.dart';
import '../repositories/file_access.dart';
import '../widgets/labelled_field.dart';
import '../widgets/notify.dart';

/// What this sheet is doing, which decides what it asks for.
enum DocumentFormMode {
  /// A paper the vehicle does not have yet: type, file and dates.
  upload,

  /// A replacement for one it has: a new file and new dates, under the same
  /// type - the backend takes the type from the paper being replaced and will
  /// not accept another, so this sheet does not offer one.
  renew,

  /// A correction to the description of a paper already on file. No file at
  /// all: the backend cannot replace the bytes of a stored paper, so neither
  /// can this.
  correct,
}

/// Uploads a paper, renews one, or corrects its details.
///
/// One sheet for the three, because they ask for almost the same things and
/// differ only in what the backend will accept. Keeping them together is what
/// stops the renewal form drifting away from the upload form.
Future<VehicleDocument?> showDocumentForm(
  BuildContext context, {
  required int vehicleId,
  required DocumentFormMode mode,
  String? vehicleNumber,
  VehicleDocument? document,
}) {
  return showShadSheet<VehicleDocument>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _DocumentForm(
      vehicleId: vehicleId,
      mode: mode,
      vehicleNumber: vehicleNumber,
      document: document,
    ),
  );
}

class _DocumentForm extends ConsumerStatefulWidget {
  const _DocumentForm({
    required this.vehicleId,
    required this.mode,
    this.vehicleNumber,
    this.document,
  });

  final int vehicleId;
  final DocumentFormMode mode;
  final String? vehicleNumber;
  final VehicleDocument? document;

  @override
  ConsumerState<_DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends ConsumerState<_DocumentForm> {
  late final TextEditingController _number = TextEditingController(
    text: widget.mode == DocumentFormMode.correct
        ? (widget.document?.documentNumber ?? '')
        : '',
  );
  late final TextEditingController _notes = TextEditingController(
    text: widget.mode == DocumentFormMode.correct
        ? (widget.document?.notes ?? '')
        : '',
  );

  late DocumentType _type =
      widget.document?.documentType ?? DocumentType.registration;
  late DateTime? _issueDate = widget.mode == DocumentFormMode.correct
      ? widget.document?.issueDate
      : null;
  late DateTime? _expiryDate = widget.mode == DocumentFormMode.correct
      ? widget.document?.expiryDate
      : null;

  PickedBytes? _file;
  String? _fileNotice;

  Map<String, String> _errors = {};
  String? _generalError;
  bool _saving = false;

  bool get _needsFile => widget.mode != DocumentFormMode.correct;

  @override
  void dispose() {
    _number.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  /// Chooses a file and reads it, refusing one the server would refuse anyway.
  ///
  /// The size and type limits come from `/api/meta`, so they are the server's
  /// own and move when it moves. Checking them here only saves the upload; the
  /// server checks again, and its answer is the one that counts.
  Future<void> _chooseFile() async {
    final limits = ref.read(apiMetaProvider).value?.limits;

    try {
      final picked = await ref.read(fileAccessProvider).pick(
        extensions: _extensionsFrom(limits),
      );
      if (!mounted || picked == null) {
        return;
      }

      final maxBytes = limits?.maxDocumentSizeBytes;
      if (maxBytes != null && picked.sizeBytes > maxBytes) {
        setState(() {
          _file = null;
          _fileNotice =
              '${picked.name} is ${Fmt.fileSize(picked.sizeBytes)}, over the '
              '${limits!.maxDocumentSize} the server accepts.';
        });
        return;
      }

      final allowed = limits?.allowedDocumentContentTypes;
      final type = picked.contentType?.toLowerCase();
      if (allowed != null && allowed.isNotEmpty && type != null &&
          !allowed.contains(type)) {
        setState(() {
          _file = null;
          _fileNotice =
              'The server does not accept $type. It accepts '
              '${allowed.join(', ')}.';
        });
        return;
      }

      setState(() {
        _file = PickedBytes(
          name: picked.name,
          bytes: picked.bytes,
          contentType: picked.contentType,
        );
        _fileNotice = null;
        _errors = {..._errors}..remove('file');
      });
    } on FileAccessUnavailable catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() => _fileNotice = failure.message);
    }
  }

  /// The extensions worth offering, read off the content types the server
  /// allows rather than written out here where they could disagree.
  static List<String>? _extensionsFrom(MetaLimits? limits) {
    final types = limits?.allowedDocumentContentTypes;
    if (types == null || types.isEmpty) {
      return null;
    }
    const known = <String, String>{
      'application/pdf': 'pdf',
      'image/jpeg': 'jpg',
      'image/jpg': 'jpg',
      'image/png': 'png',
      'image/webp': 'webp',
      'image/heic': 'heic',
    };
    final extensions = {
      for (final type in types) ?known[type.toLowerCase()],
    };
    return extensions.isEmpty ? null : extensions.toList();
  }

  Map<String, String> _localErrors() {
    final found = <String, String>{};
    if (_needsFile && _file == null) {
      found['file'] = 'A file is required';
    }
    // The server refuses this too, and its answer is the authority; catching
    // it here only saves uploading a file that will be thrown away.
    if (_issueDate != null &&
        _expiryDate != null &&
        _expiryDate!.isBefore(_issueDate!)) {
      found['expiryDate'] = 'The expiry cannot be before the issue date';
    }
    return found;
  }

  Future<void> _save() async {
    final local = _localErrors();
    if (local.isNotEmpty) {
      setState(() {
        _errors = local;
        _generalError = null;
      });
      return;
    }

    setState(() {
      _errors = {};
      _generalError = null;
      _saving = true;
    });

    final notifier = ref.read(documentListProvider.notifier);
    final details = DocumentUpload(
      documentType: _type,
      documentNumber: _optional(_number),
      issueDate: _issueDate,
      expiryDate: _expiryDate,
      notes: _optional(_notes),
    );

    try {
      final saved = switch (widget.mode) {
        DocumentFormMode.upload => await notifier.upload(
          widget.vehicleId,
          details: details,
          file: _file!,
        ),
        DocumentFormMode.renew => await notifier.renew(
          widget.vehicleId,
          widget.document!.id,
          details: details,
          file: _file!,
        ),
        DocumentFormMode.correct => await notifier.save(
          widget.vehicleId,
          widget.document!.id,
          details: details,
          expiryChanged: _expiryDate != widget.document!.expiryDate,
        ),
      };

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
      showDone(context, switch (widget.mode) {
        DocumentFormMode.upload => '${saved.documentType.label} uploaded',
        DocumentFormMode.renew => '${saved.documentType.label} renewed',
        DocumentFormMode.correct => '${saved.documentType.label} saved',
      });
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _errors = failure.fieldErrors ?? const {};
        _generalError = failure.hasFieldErrors ? null : failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;
    final limits = ref.watch(apiMetaProvider).value?.limits;

    return ShadSheet(
      title: Text(switch (widget.mode) {
        DocumentFormMode.upload => 'Add a paper',
        DocumentFormMode.renew =>
          'Renew the ${widget.document!.documentType.label.toLowerCase()}',
        DocumentFormMode.correct =>
          'Correct the ${widget.document!.documentType.label.toLowerCase()}',
      }),
      description: Text(switch (widget.mode) {
        DocumentFormMode.upload =>
          'For ${widget.vehicleNumber ?? 'this vehicle'}. The scan and the '
              'kind of paper are required; the dates can be filled in later.',
        DocumentFormMode.renew =>
          'The paper on file stays, marked as renewed and pointing at this '
              'one, so the trail survives. It keeps its kind: a renewal is the '
              'same paper.',
        DocumentFormMode.correct =>
          'The details only. The scan already on file cannot be replaced - '
              'add a renewal, or delete this one and upload it again.',
      }),
      constraints: compact ? null : const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ShadButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? 'Saving'
                : switch (widget.mode) {
                    DocumentFormMode.upload => 'Upload',
                    DocumentFormMode.renew => 'Renew',
                    DocumentFormMode.correct => 'Save changes',
                  },
          ),
        ),
      ],
      child: SizedBox(
        height: compact ? 440 : double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_generalError case final message?) ...[
                _FormNotice(message: message, tone: Tone.critical),
                const SizedBox(height: Gap.lg),
              ],
              if (widget.mode != DocumentFormMode.renew)
                LabelledField(
                  label: 'Kind of paper',
                  error: _errors['documentType'],
                  child: ShadSelect<DocumentType>(
                    initialValue: _type,
                    placeholder: const Text('Choose a kind'),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _type = value);
                      }
                    },
                    selectedOptionBuilder: (context, value) =>
                        Text(value.label),
                    options: [
                      for (final type in DocumentType.values)
                        ShadOption<DocumentType>(
                          value: type,
                          child: Text(type.label),
                        ),
                    ],
                  ),
                ),
              if (widget.mode != DocumentFormMode.renew)
                const SizedBox(height: Gap.lg),
              if (_needsFile) ...[
                LabelledField(
                  label: 'Scan',
                  error: _errors['file'],
                  child: _FilePicker(
                    file: _file,
                    notice: _fileNotice,
                    limit: limits?.maxDocumentSize,
                    onChoose: _saving ? null : _chooseFile,
                  ),
                ),
                const SizedBox(height: Gap.lg),
              ],
              LabelledField(
                label: 'Paper number',
                error: _errors['documentNumber'],
                child: ShadInput(
                  controller: _number,
                  placeholder: const Text('Optional'),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                first: LabelledField(
                  label: 'Issued',
                  error: _errors['issueDate'],
                  child: _DayField(
                    value: _issueDate,
                    placeholder: 'Not recorded',
                    onChanged: (value) => setState(() => _issueDate = value),
                  ),
                ),
                second: LabelledField(
                  label: 'Expires',
                  error: _errors['expiryDate'],
                  child: _DayField(
                    value: _expiryDate,
                    placeholder: 'No expiry',
                    onChanged: (value) => setState(() => _expiryDate = value),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              LabelledField(
                label: 'Notes',
                error: _errors['notes'],
                child: ShadInput(
                  controller: _notes,
                  placeholder: const Text('Optional'),
                  maxLines: 3,
                ),
              ),
              if (widget.mode != DocumentFormMode.correct) ...[
                const SizedBox(height: Gap.md),
                Text(
                  // Said plainly, because a paper with no expiry date is not
                  // the same as one that never lapses.
                  'A paper with no expiry date is recorded as having none, '
                  'and is left out of what is counted as expiring.',
                  style: context.texts.muted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The chosen file, or the button that chooses one.
class _FilePicker extends StatelessWidget {
  const _FilePicker({
    required this.file,
    required this.notice,
    required this.limit,
    required this.onChoose,
  });

  final PickedBytes? file;
  final String? notice;
  final String? limit;
  final VoidCallback? onChoose;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ShadButton.outline(
              onPressed: onChoose,
              leading: const Icon(LucideIcons.upload, size: Measure.iconSm),
              child: Text(file == null ? 'Choose a file' : 'Choose another'),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Text(
                file == null
                    ? (limit == null
                          ? 'No file chosen'
                          : 'No file chosen · up to $limit')
                    : '${file!.name} · ${Fmt.fileSize(file!.sizeBytes)}',
                style: texts.small.copyWith(
                  color: surfaces.inkMuted,
                  fontFeatures: AppTheme.numericFeatures,
                ),
                maxLines: 2,
              ),
            ),
          ],
        ),
        if (notice case final message?) ...[
          const SizedBox(height: Gap.sm),
          _FormNotice(message: message, tone: Tone.warning),
        ],
      ],
    );
  }
}

/// A date, chosen or cleared. Clearing is allowed because most of these dates
/// are optional on the backend.
class _DayField extends StatelessWidget {
  const _DayField({
    required this.value,
    required this.placeholder,
    required this.onChanged,
  });

  final DateTime? value;
  final String placeholder;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    return ShadDatePicker(
      selected: value,
      placeholder: Text(placeholder),
      formatDate: Fmt.day,
      allowDeselection: true,
      onChanged: onChanged,
    );
  }
}

class _TwoUp extends StatelessWidget {
  const _TwoUp({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    if (Layout.of(context).isCompact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: Gap.lg), second],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: Gap.md),
        Expanded(child: second),
      ],
    );
  }
}

/// A sentence above the form, for an answer that names no field.
class _FormNotice extends StatelessWidget {
  const _FormNotice({required this.message, required this.tone});

  final String message;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final colours = context.toneColors(tone);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colours.tint,
        borderRadius: Corner.control,
        border: Border.all(color: colours.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              tone == Tone.critical
                  ? LucideIcons.circleAlert
                  : LucideIcons.triangleAlert,
              size: Measure.iconSm,
              color: colours.onTint,
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                message,
                style: context.texts.small.copyWith(color: colours.onTint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
