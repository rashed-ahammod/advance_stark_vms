import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/driver_assignment.dart';
import 'app_avatar.dart';
import 'app_card.dart';
import 'status_chip.dart';

/// One spell of a driver holding a vehicle, as it reads in a list.
///
/// The driver leads, because a spell is a thing a person did. The vehicle is
/// beside it rather than above it: the same history answers "who has had this
/// lorry" and "what has this driver driven", and neither question owns the row.
///
/// The day count is the server's. An open spell is still running, so counting
/// it here would drift by a day with the device's clock and time zone, and two
/// rows on the same page could disagree - the backend measures every row in a
/// response against one moment.
///
/// A spell whose `driverId` is null belonged to a driver who has since been
/// deleted. The name was copied onto the spell when it opened, so the row still
/// reads correctly; what it does not do is offer a way through to a driver who
/// is no longer there.
class AssignmentRow extends StatelessWidget {
  const AssignmentRow({
    required this.spell,
    super.key,
    this.onTap,
    this.selected = false,
    this.showVehicle = true,
    this.showDriver = true,
  });

  final DriverAssignment spell;
  final VoidCallback? onTap;
  final bool selected;

  /// False on a vehicle's own page, where naming the vehicle on every row
  /// would repeat the heading.
  final bool showVehicle;

  /// False on a driver's own page, for the same reason.
  final bool showDriver;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;
    final texts = context.texts;

    final lead = showDriver
        ? _lead(
            context,
            avatar: AppAvatar(name: spell.driverName, size: 42),
            title: spell.driverName,
            subtitle: _window(spell),
          )
        : _lead(
            context,
            avatar: Icon(
              LucideIcons.car,
              size: Measure.iconMd,
              color: surfaces.inkMuted,
            ),
            title: spell.vehicleNumber,
            subtitle: _window(spell),
          );

    final other = Row(
      children: [
        Icon(
          showDriver ? LucideIcons.car : LucideIcons.user,
          size: Measure.iconSm,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            showDriver ? spell.vehicleNumber : spell.driverName,
            style: texts.small.copyWith(
              color: surfaces.inkMuted,
              fontFeatures: AppTheme.numericFeatures,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    // "for 12 days" while it runs, "12 days" once it is over: the tense is the
    // one honest difference between an open spell and a closed one.
    final held = Text(
      spell.active
          ? 'for ${_days(spell.days)}'
          : _days(spell.days),
      style: texts.p.copyWith(
        fontWeight: FontWeight.w600,
        fontFeatures: AppTheme.numericFeatures,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

    final state = spell.active
        ? const StatusChip(
            label: 'Driving now',
            tone: Tone.good,
            // The same icon a driver's own page uses for an open spell.
            icon: LucideIcons.play,
            dense: true,
          )
        : const StatusChip(
            label: 'Handed back',
            tone: Tone.neutral,
            icon: LucideIcons.check,
            dense: true,
          );

    final showOther = showDriver ? showVehicle : showDriver;

    return AppCard(
      onTap: onTap,
      selected: selected,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.lg,
        vertical: Gap.md,
      ),
      semanticLabel:
          '${spell.driverName}, ${spell.vehicleNumber}, ${_window(spell)}, '
          '${spell.active ? 'driving now' : 'handed back'}',
      child: layout.isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                lead,
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    if (showOther) Expanded(child: other) else const Spacer(),
                    const SizedBox(width: Gap.sm),
                    held,
                  ],
                ),
                const SizedBox(height: Gap.xs),
                Align(alignment: Alignment.centerLeft, child: state),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: lead),
                const SizedBox(width: Gap.md),
                if (showOther) ...[
                  Expanded(flex: 3, child: other),
                  const SizedBox(width: Gap.md),
                ],
                SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: held,
                  ),
                ),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 136,
                  child: Align(alignment: Alignment.centerLeft, child: state),
                ),
              ],
            ),
    );
  }

  Widget _lead(
    BuildContext context, {
    required Widget avatar,
    required String title,
    required String subtitle,
  }) {
    final texts = context.texts;

    return Row(
      children: [
        avatar,
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: texts.muted.copyWith(
                  fontFeatures: AppTheme.numericFeatures,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// When the spell ran. An open one has no end, so it is not given one: no
  /// dash trailing into nothing, and no "today" standing in for a date the
  /// server has not recorded.
  static String _window(DriverAssignment spell) {
    if (spell.releasedAt == null) {
      return 'Since ${Fmt.day(spell.assignedAt)}';
    }
    return '${Fmt.day(spell.assignedAt)} - ${Fmt.day(spell.releasedAt)}';
  }

  static String _days(int days) =>
      '${Fmt.count(days)} ${days == 1 ? 'day' : 'days'}';
}
