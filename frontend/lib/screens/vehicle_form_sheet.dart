import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../models/vehicle.dart';
import '../providers/vehicle_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/labelled_field.dart';
import '../widgets/notify.dart';

/// Adds a vehicle, or edits one.
///
/// Four fields are required because the backend requires exactly four -
/// number, type, brand and model - and the rest are optional there too. The
/// client checks only what it can check without guessing: that those four are
/// present and that a number typed into a number box is one. Everything else
/// is the server's to judge, and what it says comes back on the field it names.
///
/// Three things are deliberately not here. The status has its own endpoint with
/// its own transition rules, so the form sends back the status the vehicle
/// already has, which the backend treats as a no-op. The photo is uploaded
/// separately. And the assignment is made through the driver endpoints, which
/// is why the contact fields below are read-only while a driver is assigned:
/// the backend overwrites them with that driver's details, and a box that
/// quietly discards what you type into it is worse than one you cannot type in.
Future<Vehicle?> showVehicleForm(BuildContext context, {Vehicle? vehicle}) {
  return showShadSheet<Vehicle>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _VehicleForm(vehicle: vehicle),
  );
}

class _VehicleForm extends ConsumerStatefulWidget {
  const _VehicleForm({this.vehicle});

  final Vehicle? vehicle;

  @override
  ConsumerState<_VehicleForm> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<_VehicleForm> {
  late final Map<String, TextEditingController> _text = {
    for (final field in const [
      'vehicleNumber',
      'brand',
      'model',
      'manufacturingYear',
      'color',
      'seatingCapacity',
      'currentOdometer',
      'driverName',
      'driverPhone',
    ])
      field: TextEditingController(text: _initialText(field)),
  };

  late VehicleType? _type = widget.vehicle?.vehicleType;
  late FuelType? _fuel = widget.vehicle?.fuelType;

  Map<String, String> _errors = {};
  String? _generalError;
  bool _saving = false;

  bool get _isEdit => widget.vehicle?.id != null;

  /// While a driver is formally assigned, the contact fields mirror that
  /// driver and anything typed here would be thrown away by the backend.
  bool get _contactLocked => widget.vehicle?.hasAssignedDriver ?? false;

  String _initialText(String field) {
    final vehicle = widget.vehicle;
    if (vehicle == null) {
      return '';
    }
    return switch (field) {
      'vehicleNumber' => vehicle.vehicleNumber,
      'brand' => vehicle.brand,
      'model' => vehicle.model,
      'manufacturingYear' => vehicle.manufacturingYear?.toString() ?? '',
      'color' => vehicle.color ?? '',
      'seatingCapacity' => vehicle.seatingCapacity?.toString() ?? '',
      'currentOdometer' => vehicle.currentOdometer?.toString() ?? '',
      'driverName' => vehicle.driverName ?? '',
      'driverPhone' => vehicle.driverPhone ?? '',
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

  /// What the client can judge on its own, and no more.
  Map<String, String> _localErrors() {
    final found = <String, String>{};
    if (_value('vehicleNumber').isEmpty) {
      found['vehicleNumber'] = 'A vehicle number is required';
    }
    if (_type == null) {
      found['vehicleType'] = 'Choose what kind of vehicle this is';
    }
    if (_value('brand').isEmpty) {
      found['brand'] = 'A brand is required';
    }
    if (_value('model').isEmpty) {
      found['model'] = 'A model is required';
    }
    for (final field in const [
      'manufacturingYear',
      'seatingCapacity',
      'currentOdometer',
    ]) {
      final text = _value(field);
      if (text.isEmpty) {
        continue;
      }
      final number = int.tryParse(text);
      if (number == null) {
        found[field] = 'Enter a whole number';
      } else if (number < 0) {
        // The backend's own rule for the odometer; the other two cannot
        // sensibly be negative either.
        found[field] = 'This cannot be negative';
      }
    }
    return found;
  }

  int? _number(String field) {
    final text = _value(field);
    return text.isEmpty ? null : int.tryParse(text);
  }

  Vehicle _assemble() {
    final existing = widget.vehicle;
    return Vehicle(
      vehicleNumber: _value('vehicleNumber'),
      vehicleType: _type!,
      brand: _value('brand'),
      model: _value('model'),
      manufacturingYear: _number('manufacturingYear'),
      color: _value('color').isEmpty ? null : _value('color'),
      fuelType: _fuel,
      seatingCapacity: _number('seatingCapacity'),
      currentOdometer: _number('currentOdometer'),
      driverName: _contactLocked
          ? existing?.driverName
          : (_value('driverName').isEmpty ? null : _value('driverName')),
      driverPhone: _contactLocked
          ? existing?.driverPhone
          : (_value('driverPhone').isEmpty ? null : _value('driverPhone')),
      // Unchanged by design: a status move goes through the status endpoint,
      // and sending the current one back is a no-op the backend permits.
      status: existing?.status ?? VehicleStatus.available,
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

    final notifier = ref.read(vehicleListProvider.notifier);
    final vehicle = _assemble();

    try {
      final saved = _isEdit
          ? await notifier.save(widget.vehicle!.id!, vehicle)
          : await notifier.create(vehicle);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
      showDone(
        context,
        _isEdit
            ? '${saved.vehicleNumber} saved'
            : '${saved.vehicleNumber} added to the fleet',
      );
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        // A duplicate number comes back as a conflict with no field named, so
        // it goes above the form; a validation failure names its fields.
        _errors = failure.fieldErrors ?? const {};
        _generalError = failure.hasFieldErrors ? null : failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;

    return ShadSheet(
      title: Text(_isEdit ? 'Edit ${widget.vehicle!.vehicleNumber}' : 'Add a vehicle'),
      description: Text(
        _isEdit
            ? 'The status, the photo and the driver are changed from the '
                  'vehicle’s own actions.'
            : 'Number, type, brand and model are required. The rest can be '
                  'filled in later.',
      ),
      constraints: compact ? null : const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ShadButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving' : (_isEdit ? 'Save changes' : 'Add vehicle')),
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
              LabelledField(
                label: 'Vehicle number',
                error: _errors['vehicleNumber'],
                child: ShadInput(
                  controller: _text['vehicleNumber'],
                  placeholder: const Text('DHAKA METRO GA 11-1234'),
                  autofocus: !_isEdit,
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Type',
                  error: _errors['vehicleType'],
                  child: ShadSelect<VehicleType>(
                    initialValue: _type,
                    placeholder: const Text('Choose a type'),
                    onChanged: (value) => setState(() => _type = value),
                    selectedOptionBuilder: (context, value) =>
                        Text(value.label),
                    options: [
                      for (final type in VehicleType.values)
                        ShadOption<VehicleType>(
                          value: type,
                          child: Text(type.label),
                        ),
                    ],
                  ),
                ),
                right: LabelledField(
                  label: 'Fuel',
                  error: _errors['fuelType'],
                  child: ShadSelect<FuelType>(
                    key: ValueKey(_fuel),
                    initialValue: _fuel,
                    placeholder: const Text('Not recorded'),
                    allowDeselection: true,
                    onChanged: (value) => setState(() => _fuel = value),
                    selectedOptionBuilder: (context, value) =>
                        Text(value.label),
                    options: [
                      for (final fuel in FuelType.values)
                        ShadOption<FuelType>(
                          value: fuel,
                          child: Text(fuel.label),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Brand',
                  error: _errors['brand'],
                  child: ShadInput(
                    controller: _text['brand'],
                    placeholder: const Text('Toyota'),
                  ),
                ),
                right: LabelledField(
                  label: 'Model',
                  error: _errors['model'],
                  child: ShadInput(
                    controller: _text['model'],
                    placeholder: const Text('Hiace'),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Year',
                  error: _errors['manufacturingYear'],
                  child: ShadInput(
                    controller: _text['manufacturingYear'],
                    placeholder: const Text('2019'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                right: LabelledField(
                  label: 'Colour',
                  error: _errors['color'],
                  child: ShadInput(
                    controller: _text['color'],
                    placeholder: const Text('White'),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Seats',
                  error: _errors['seatingCapacity'],
                  child: ShadInput(
                    controller: _text['seatingCapacity'],
                    placeholder: const Text('12'),
                    keyboardType: TextInputType.number,
                  ),
                ),
                right: LabelledField(
                  label: 'Odometer (km)',
                  error: _errors['currentOdometer'],
                  child: ShadInput(
                    controller: _text['currentOdometer'],
                    placeholder: const Text('84000'),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              LabelledField(
                label: _contactLocked
                    ? 'Driver contact (from the assigned driver)'
                    : 'Driver contact (optional)',
                error: _errors['driverName'] ?? _errors['driverPhone'],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ShadInput(
                      controller: _text['driverName'],
                      enabled: !_contactLocked,
                      placeholder: const Text('Name'),
                    ),
                    const SizedBox(height: Gap.sm),
                    ShadInput(
                      controller: _text['driverPhone'],
                      enabled: !_contactLocked,
                      placeholder: const Text('Phone'),
                    ),
                  ],
                ),
              ),
              if (_contactLocked) ...[
                const SizedBox(height: Gap.sm),
                Text(
                  'These follow the assigned driver. Release the driver to '
                  'record a different contact.',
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

/// Two fields side by side, stacked on a phone.
class _TwoUp extends StatelessWidget {
  const _TwoUp({
    required this.compact,
    required this.left,
    required this.right,
  });

  final bool compact;
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(height: Gap.lg), right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: Gap.lg),
        Expanded(child: right),
      ],
    );
  }
}

/// What the server said about the form as a whole.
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
