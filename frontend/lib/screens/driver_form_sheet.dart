import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/driver.dart';
import '../providers/driver_providers.dart';
import '../repositories/api_exception.dart';
import '../widgets/labelled_field.dart';
import '../widgets/notify.dart';

/// Adds a driver, or edits one.
///
/// Three fields are required because the backend requires exactly three -
/// name, phone and licence number - and the rest are optional there too.
///
/// Two things are deliberately left to the server. The email format: the
/// backend validates it and says so on the field, and a second regex here
/// would eventually disagree with that one. And the phone and licence
/// numbers' uniqueness, which only the server can know.
///
/// The status is an ordinary field here, unlike a vehicle's. A vehicle has a
/// transition table and an endpoint that enforces it; a driver has neither, so
/// any state may be set directly - and a licence that has lapsed does not
/// change that. It only stops them being given a vehicle, which the
/// assignment endpoint refuses on its own.
Future<Driver?> showDriverForm(BuildContext context, {Driver? driver}) {
  return showShadSheet<Driver>(
    context: context,
    side: Layout.of(context).isCompact
        ? ShadSheetSide.bottom
        : ShadSheetSide.right,
    builder: (sheetContext) => _DriverForm(driver: driver),
  );
}

class _DriverForm extends ConsumerStatefulWidget {
  const _DriverForm({this.driver});

  final Driver? driver;

  @override
  ConsumerState<_DriverForm> createState() => _DriverFormState();
}

class _DriverFormState extends ConsumerState<_DriverForm> {
  late final Map<String, TextEditingController> _text = {
    for (final field in const [
      'fullName',
      'phone',
      'licenceNumber',
      'nationalId',
      'email',
      'address',
    ])
      field: TextEditingController(text: _initialText(field)),
  };

  late DateTime? _licenceExpiry = widget.driver?.licenceExpiryDate;
  late DateTime? _dateOfBirth = widget.driver?.dateOfBirth;
  late DateTime? _joining = widget.driver?.joiningDate;
  late DriverStatus _status = widget.driver?.status ?? DriverStatus.active;

  Map<String, String> _errors = {};
  String? _generalError;
  bool _saving = false;

  bool get _isEdit => widget.driver?.id != null;

  String _initialText(String field) {
    final driver = widget.driver;
    if (driver == null) {
      return '';
    }
    return switch (field) {
      'fullName' => driver.fullName,
      'phone' => driver.phone,
      'licenceNumber' => driver.licenceNumber,
      'nationalId' => driver.nationalId ?? '',
      'email' => driver.email ?? '',
      'address' => driver.address ?? '',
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
    if (_value('fullName').isEmpty) {
      found['fullName'] = 'A name is required';
    }
    if (_value('phone').isEmpty) {
      found['phone'] = 'A phone number is required';
    }
    if (_value('licenceNumber').isEmpty) {
      found['licenceNumber'] = 'A licence number is required';
    }
    return found;
  }

  Driver _assemble() {
    return Driver(
      fullName: _value('fullName'),
      phone: _value('phone'),
      licenceNumber: _value('licenceNumber'),
      licenceExpiryDate: _licenceExpiry,
      nationalId: _optional('nationalId'),
      dateOfBirth: _dateOfBirth,
      email: _optional('email'),
      address: _optional('address'),
      joiningDate: _joining,
      status: _status,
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

    final notifier = ref.read(driverListProvider.notifier);
    final driver = _assemble();

    try {
      final saved = _isEdit
          ? await notifier.save(widget.driver!.id!, driver)
          : await notifier.create(driver);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
      showDone(
        context,
        _isEdit ? '${saved.fullName} saved' : '${saved.fullName} added',
      );
    } on ApiException catch (failure) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        // A phone or licence already on file comes back as a conflict naming
        // no field, so it goes above the form; a validation failure - a bad
        // email, say - names the field it is about.
        _errors = failure.fieldErrors ?? const {};
        _generalError = failure.hasFieldErrors ? null : failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Layout.of(context).isCompact;

    return ShadSheet(
      title: Text(_isEdit ? 'Edit ${widget.driver!.fullName}' : 'Add a driver'),
      description: Text(
        _isEdit
            ? 'The photo and the vehicle they hold are changed elsewhere.'
            : 'Name, phone and licence number are required. The rest can be '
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
          child: Text(
            _saving ? 'Saving' : (_isEdit ? 'Save changes' : 'Add driver'),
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
              LabelledField(
                label: 'Full name',
                error: _errors['fullName'],
                child: ShadInput(
                  controller: _text['fullName'],
                  placeholder: const Text('Rahim Uddin'),
                  autofocus: !_isEdit,
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Phone',
                  error: _errors['phone'],
                  child: ShadInput(
                    controller: _text['phone'],
                    placeholder: const Text('01710000000'),
                    keyboardType: TextInputType.phone,
                  ),
                ),
                right: LabelledField(
                  label: 'Status',
                  error: _errors['status'],
                  child: ShadSelect<DriverStatus>(
                    initialValue: _status,
                    placeholder: const Text('Choose a status'),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _status = value);
                      }
                    },
                    selectedOptionBuilder: (context, value) =>
                        Text(value.label),
                    options: [
                      for (final status in DriverStatus.values)
                        ShadOption<DriverStatus>(
                          value: status,
                          child: Text(status.label),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Licence number',
                  error: _errors['licenceNumber'],
                  child: ShadInput(
                    controller: _text['licenceNumber'],
                    placeholder: const Text('DL-77-1234'),
                  ),
                ),
                right: LabelledField(
                  label: 'Licence expires',
                  error: _errors['licenceExpiryDate'],
                  child: _DayField(
                    value: _licenceExpiry,
                    placeholder: 'Not recorded',
                    onChanged: (day) => setState(() => _licenceExpiry = day),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'National ID',
                  error: _errors['nationalId'],
                  child: ShadInput(
                    controller: _text['nationalId'],
                    placeholder: const Text('Optional'),
                  ),
                ),
                right: LabelledField(
                  label: 'Email',
                  error: _errors['email'],
                  child: ShadInput(
                    controller: _text['email'],
                    placeholder: const Text('Optional'),
                    keyboardType: TextInputType.emailAddress,
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              _TwoUp(
                compact: compact,
                left: LabelledField(
                  label: 'Date of birth',
                  error: _errors['dateOfBirth'],
                  child: _DayField(
                    value: _dateOfBirth,
                    placeholder: 'Not recorded',
                    onChanged: (day) => setState(() => _dateOfBirth = day),
                  ),
                ),
                right: LabelledField(
                  label: 'Joined',
                  error: _errors['joiningDate'],
                  child: _DayField(
                    value: _joining,
                    placeholder: 'Not recorded',
                    onChanged: (day) => setState(() => _joining = day),
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              LabelledField(
                label: 'Address',
                error: _errors['address'],
                child: ShadInput(
                  controller: _text['address'],
                  placeholder: const Text('Optional'),
                  maxLines: 2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A date, or nothing at all.
///
/// Every date in this API is a day, never an instant, so this never collects a
/// time. It can be cleared, because a licence expiry that was entered by
/// mistake has to be removable - the field is nullable on the backend.
class _DayField extends StatelessWidget {
  const _DayField({
    required this.value,
    required this.onChanged,
    required this.placeholder,
  });

  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    return ShadDatePicker(
      key: ValueKey(value),
      selected: value,
      allowDeselection: true,
      placeholder: Text(placeholder),
      formatDate: Fmt.day,
      onChanged: onChanged,
    );
  }
}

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
