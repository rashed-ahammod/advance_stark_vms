import 'package:flutter/widgets.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../models/expiry_status.dart';
import 'status_chip.dart';

/// How long a paper, a licence or a service has - in days, said as a person
/// would.
///
/// The backend sends both the status and the day count, and the day count is
/// what the reader actually acts on: "expiring soon" tells them to look at it,
/// "4 days" tells them whether to do it now. So this badge shows the number and
/// takes its colour from the status the backend derived, never from arithmetic
/// of its own - the warning window is the server's to decide, and it is
/// configurable there.
class CountdownBadge extends StatelessWidget {
  const CountdownBadge({
    required this.status,
    required this.days,
    super.key,
    this.dense = false,
  });

  final DocumentExpiryStatus status;

  /// Days until expiry, negative once it has passed, null when there is no
  /// expiry date at all.
  final int? days;

  final bool dense;

  /// Plain words, not a date arithmetic puzzle for the reader.
  static String phrase(DocumentExpiryStatus status, int? days) {
    if (status == DocumentExpiryStatus.noExpiry || days == null) {
      return 'No expiry';
    }
    if (days == 0) {
      return 'Expires today';
    }
    if (days == 1) {
      return 'Tomorrow';
    }
    if (days == -1) {
      return 'Expired yesterday';
    }
    if (days < 0) {
      return '${-days} days overdue';
    }
    return 'In $days days';
  }

  @override
  Widget build(BuildContext context) {
    return StatusChip(
      label: phrase(status, days),
      tone: status.tone,
      dense: dense,
    );
  }
}

/// The same countdown as a bare line of text, for inside a card where a chip
/// beside the status chip would be two chips saying one thing.
class CountdownText extends StatelessWidget {
  const CountdownText({required this.status, required this.days, super.key});

  final DocumentExpiryStatus status;
  final int? days;

  @override
  Widget build(BuildContext context) {
    final tone = status.tone;
    final colors = context.toneColors(tone);
    final neutral = tone == Tone.neutral || tone == Tone.good;

    return Text(
      CountdownBadge.phrase(status, days),
      style: context.texts.muted.copyWith(
        // A valid paper's countdown is not news, so it stays in muted ink; only
        // a countdown worth acting on takes the tone's colour.
        color: neutral ? context.surfaces.inkMuted : colors.onTint,
        fontWeight: neutral ? FontWeight.w400 : FontWeight.w600,
        fontFeatures: AppTheme.numericFeatures,
      ),
    );
  }
}
