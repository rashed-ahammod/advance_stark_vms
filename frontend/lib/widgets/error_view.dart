import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../repositories/api_exception.dart';

/// A failure, said in the backend's own words where it has any.
///
/// The repositories already turned every `DioException` into an [ApiException]
/// carrying a sentence worth showing, so this widget's job is not to write an
/// error message - it is to not throw that sentence away. "This export would
/// contain 12000 rows" is far more use than "Something went wrong".
///
/// What it adds is the shape of the failure: a network error is worth retrying
/// and says so, a 404 is not, and a validation error belongs beside the field
/// rather than here at all.
class ErrorView extends StatelessWidget {
  const ErrorView({required this.failure, super.key, this.onRetry});

  final ApiException failure;

  /// Shown only when retrying could plausibly help - see [_retryable].
  final VoidCallback? onRetry;

  /// A timeout or a lost connection is worth another try, and so is a 5xx: the
  /// request may never have been answered. A 404 or a 409 will say the same
  /// thing however many times it is asked.
  bool get _retryable =>
      failure.isNetworkError || failure.isServerError || failure.statusCode == null;

  Tone get _tone => failure.isNetworkError ? Tone.warning : Tone.critical;

  IconData get _icon {
    if (failure.isNetworkError) {
      return LucideIcons.wifiOff;
    }
    if (failure.isServerError) {
      return LucideIcons.serverCrash;
    }
    return LucideIcons.circleAlert;
  }

  String get _title {
    if (failure.isNetworkError) {
      return 'Cannot reach the server';
    }
    if (failure.isUnauthorized) {
      return 'Signed out';
    }
    if (failure.isNotFound) {
      return 'Not found';
    }
    if (failure.isServerError) {
      return 'The server could not answer';
    }
    return 'That did not work';
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final surfaces = context.surfaces;
    final colors = context.toneColors(_tone);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Measure.card),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.tint,
                  borderRadius: Corner.card,
                  border: Border.all(color: colors.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Icon(
                    _icon,
                    size: Measure.iconLg,
                    color: colors.onTint,
                  ),
                ),
              ),
              const SizedBox(height: Gap.lg),
              Text(_title, style: texts.h3, textAlign: TextAlign.center),
              const SizedBox(height: Gap.sm),
              // The backend's sentence, verbatim.
              Text(
                failure.message,
                style: texts.muted.copyWith(color: surfaces.inkMuted),
                textAlign: TextAlign.center,
              ),
              if (failure.hasFieldErrors) ...[
                const SizedBox(height: Gap.md),
                _FieldErrors(errors: failure.fieldErrors!),
              ],
              if (onRetry != null && _retryable) ...[
                const SizedBox(height: Gap.lg),
                ShadButton.outline(
                  onPressed: onRetry,
                  leading: const Icon(LucideIcons.refreshCw, size: Measure.iconSm),
                  child: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The per-field messages a 400 carries.
///
/// Shown here only when the failure arrives somewhere with no form to attach
/// them to - a validation error on a visible form belongs under its field,
/// where the person can act on it without looking anywhere else.
class _FieldErrors extends StatelessWidget {
  const _FieldErrors({required this.errors});

  final Map<String, String> errors;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.toneColors(Tone.critical);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in errors.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Text(
              '${entry.key}: ${entry.value}',
              style: texts.muted.copyWith(color: colors.onTint),
            ),
          ),
      ],
    );
  }
}
