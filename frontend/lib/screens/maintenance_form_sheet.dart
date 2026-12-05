import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/maintenance_record.dart';
import '../providers/maintenance_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/labelled_field.dart';
import '../widgets/notify.dart';

/// Records a service, or corrects one already on file.
///
/// Two fields are required because the backend requires exactly two: the date
/// the work was done and what kind it was. Everything else - the cost, the
/// workshop, the odometer, the next service - is optional there too.
///
/// No currency is asked for or shown, because the backend names none. The cost
/// is whatever figure the office enters, in whatever currency it keeps its
/// books in.
Future<MaintenanceRecord?> showMaintenanceForm(
  BuildContext context, {
  required int vehicleId,
  String? vehicleNumber,
  MaintenanceRecord? record,
}) {
  return showShadSheet<MaintenanceRecord>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _MaintenanceForm(
      vehicleId: vehicleId,
      vehicleNumber: vehicleNumber,
      record: record,
    ),
  );
}

class _MaintenanceForm extends ConsumerStatefulWidget {
  const _MaintenanceForm({
    required this.vehicleId,
    this.vehicleNumber,
    this.record,
  });

  final int vehicleId;
  final String? vehicleNumber;
  final MaintenanceRecord? record;

  @override
  ConsumerState<_MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends ConsumerState<_MaintenanceForm> {
  late final Map<String, TextEditingController> _text = {
    for (final field in const [
      'cost',
      'workshopName',
      'workshopContact',
      'odometerReading',
      'notes',
    ])
      field: TextEditingController(text: _initialText(field)),
  };

  late DateTime _serviceDate = widget.record?.serviceDate ?? DateTime.now();
  late DateTime? _nextServiceDate = widget.record?.nextServiceDate;
  late MaintenanceType _type =
      widget.record?.maintenanceType ?? MaintenanceType.routineService;

  Map<String, String> _errors = {};
  String? _generalError;
  bool _saving = false;

  bool get _isEdit => widget.record?.id != null;

  String _initialText(String field) {
    final record = widget.record;
    if (record == null) {
      return '';
    }
    return switch (field) {
      'cost' => record.cost == null ? '' : Fmt.plain(record.cost!),
      'workshopName' => record.workshopName ?? '',
      'workshopContact' => record.workshopContact ?? '',
      'odometerReading' => record.odometerReading?.toString() ?? '',
      'notes' => record.notes ?? '',
      _ => '',
    };
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String field) => _text[field]!.text.trim();

  String? _optional(String field) =>
      _value(field).isEmpty ? null : _value(field);

  Map<String, String> _localErrors() {
    final found = <String, String>{};

    // Only what a number field can be wrong about, and what the server also
    // refuses: the rest of the checking is the server's.
    final cost = _value('cost');
    if (cost.isNotEmpty) {
      final parsed = double.tryParse(cost);
      if (parsed == null) {
        found['cost'] = 'Enter a number, or leave it empty';
      } else if (parsed < 0) {
        found['cost'] = 'A cost cannot be negative';
      }
    }

    final odometer = _value('odometerReading');
    if (odometer.isNotEmpty) {
      final parsed = int.tryParse(odometer);
      if (parsed == null) {
        found['odometerReading'] = 'Enter whole kilometres, or leave it empty';
      } else if (parsed < 0) {
        found['odometerReading'] = 'A reading cannot be negative';
      }
    }

    if (_nextServiceDate != null && _nextServiceDate!.isBefore(_serviceDate)) {
      found['nextServiceDate'] =
          'The next service cannot be before this one';
    }

    return found;
  }

  MaintenanceRecord _assemble() {
    return MaintenanceRecord(
      serviceDate: _serviceDate,
      maintenanceType: _type,
      cost: double.tryParse(_value('cost')),
      workshopName: _optional('workshopName'),
      workshopContact: _optional('workshopContact'),
      odometerReading: int.tryParse(_value('odometerReading')),
      nextServiceDate: _nextServiceDate,
      notes: _optional('notes'),
    );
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

    final notifier = ref.read(maintenanceListProvider.notifier);
    final record = _assemble();

    try {
      final saved = _isEdit
          ? await notifier.save(
              widget.vehicleId,
              widget.record!.id!,
              record,
            )
          : await notifier.create(widget.vehicleId, record);

      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
      showDone(
        context,
        _isEdit
            ? '${saved.maintenanceType.label} saved'
            : '${saved.maintenanceType.label} recorded',
      );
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

    return ShadSheet(
      title: Text(
        _isEdit
            ? 'Correct the ${widget.record!.maintenanceType.label.toLowerCase()}'
            : 'Record a service',
      ),
      description: Text(
        _isEdit
            ? 'The vehicle this was done to cannot be changed here; a service '
                  'belongs to one vehicle.'
            : 'For ${widget.vehicleNumber ?? 'this vehicle'}. The date and the '
                  'kind of work are required; the rest can be left empty.',
      ),
      constraints: compact ? null : const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ShadButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving ? 'Saving' : (_isEdit ? 'Save changes' : 'Record service'),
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
                _FormNotice(message: message),
                const SizedBox(height: Gap.lg),
              ],
              _TwoUp(
                first: LabelledField(
                  label: 'Kind of work',
                  error: _errors['maintenanceType'],
                  child: ShadSelect<MaintenanceType>(
                    initialValue: _type,
                    placeholder: const Text('Choose the work'),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _type = value);
                      }
                    },
                    selectedOptionBuilder: (context, value) =>
                        Text(value.label),
                    options: [
                      for (final type in MaintenanceType.values)
                        ShadOption<MaintenanceType>(
                          value: type,
                          child: Text(type.label),
                        ),
                    ],
                  ),
                ),
                second: LabelledField(
                  label: 'Serviced on',
                  error: _errors['serviceDate'],
                  child: ShadDatePicker(
                    selected: _serviceDate,
                    placeholder: const Text('Choose the day'),
                    formatDate: Fmt.day,
                    onChanged: (value) {
                      // Required by the backend, so it cannot be cleared: the
                      // picker keeps the day already chosen.
                      if (value != null) {
                        setState(() => _serviceDate = value);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                first: LabelledField(
                  label: 'Cost',
                  error: _errors['cost'],
                  child: ShadInput(
                    controller: _text['cost'],
                    placeholder: const Text('Optional'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                second: LabelledField(
                  label: 'Odometer (km)',
                  error: _errors['odometerReading'],
                  child: ShadInput(
                    controller: _text['odometerReading'],
                    placeholder: const Text('Optional'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ),
              const SizedBox(height: Gap.sm),
              Text(
                // Said once, here, because it is the one surprise in this
                // form: a reading from an old slip does not rewind the vehicle.
                'A reading higher than the vehicle shows moves the vehicle '
                'forward. A lower one is kept on this service only.',
                style: context.texts.muted,
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                first: LabelledField(
                  label: 'Workshop',
                  error: _errors['workshopName'],
                  child: ShadInput(
                    controller: _text['workshopName'],
                    placeholder: const Text('Optional'),
                  ),
                ),
                second: LabelledField(
                  label: 'Workshop contact',
                  error: _errors['workshopContact'],
                  child: ShadInput(
                    controller: _text['workshopContact'],
                    placeholder: const Text('Optional'),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              LabelledField(
                label: 'Next service',
                error: _errors['nextServiceDate'],
                child: ShadDatePicker(
                  selected: _nextServiceDate,
                  placeholder: const Text('Not planned'),
                  formatDate: Fmt.day,
                  allowDeselection: true,
                  onChanged: (value) =>
                      setState(() => _nextServiceDate = value),
                ),
              ),
              const SizedBox(height: Gap.sm),
              Text(
                'A plan made at this service. Recording a later service '
                'replaces it.',
                style: context.texts.muted,
              ),
              const SizedBox(height: Gap.lg),
              LabelledField(
                label: 'Notes',
                error: _errors['notes'],
                child: ShadInput(
                  controller: _text['notes'],
                  placeholder: const Text('Optional'),
                  maxLines: 3,
                ),
              ),
            ],
          ),
        ),
      ),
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
  const _FormNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colours = context.toneColors(Tone.critical);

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
              LucideIcons.circleAlert,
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
