import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_colors.dart';
import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/formats.dart';
import '../models/vehicle_document.dart';
import 'app_card.dart';
import 'countdown_badge.dart';
import 'status_chip.dart';

/// One paper, as it reads in a list.
///
/// The expiry countdown is the badge, because that is what the list exists to
/// answer. An archived paper keeps its real expiry state - it did lapse - but
/// it is marked archived beside it, so a lapsed paper that was already renewed
/// cannot be mistaken for one that still needs attention.
class DocumentRow extends StatelessWidget {
  const DocumentRow({
    required this.document,
    super.key,
    this.onTap,
    this.onActions,
    this.selected = false,
    this.showVehicle = true,
  });

  final VehicleDocument document;
  final VoidCallback? onTap;
  final VoidCallback? onActions;
  final bool selected;

  /// False on a vehicle's own page, where naming the vehicle on every row
  /// would repeat the heading.
  final bool showVehicle;

  @override
  Widget build(BuildContext context) {
    final layout = Layout.of(context);
    final surfaces = context.surfaces;
    final texts = context.texts;

    final identity = Row(
      children: [
        Icon(
          _icon(document.documentType),
          size: Measure.iconMd,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                document.documentType.label,
                style: texts.p.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                _description(document, showVehicle: showVehicle),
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

    final file = Row(
      children: [
        Icon(
          LucideIcons.paperclip,
          size: Measure.iconSm,
          color: surfaces.inkMuted,
        ),
        const SizedBox(width: Gap.sm),
        Expanded(
          child: Text(
            // The name the paper was uploaded under, and what it weighs. Both
            // are the server's, so a saved copy and this line agree.
            '${document.fileName ?? 'No file name'} · '
            '${Fmt.fileSize(document.fileSize)}',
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

    final expiry = CountdownBadge(
      status: document.expiryStatus,
      days: document.daysUntilExpiry,
      dense: true,
    );

    final archived = document.archived
        ? const StatusChip(
            label: 'Renewed',
            tone: Tone.neutral,
            icon: LucideIcons.archive,
            dense: true,
          )
        : const SizedBox.shrink();

    final actions = onActions == null
        ? const SizedBox.shrink()
        : ShadButton.ghost(
            width: Measure.tapTarget,
            height: Measure.tapTarget,
            padding: EdgeInsets.zero,
            onPressed: onActions,
            child: Icon(
              LucideIcons.ellipsisVertical,
              size: Measure.iconMd,
              color: surfaces.inkMuted,
              semanticLabel:
                  'Actions for the ${document.documentType.label.toLowerCase()} '
                  'of ${document.vehicleNumber}',
            ),
          );

    return AppCard(
      onTap: onTap,
      selected: selected,
      padding: const EdgeInsets.symmetric(
        horizontal: Gap.lg,
        vertical: Gap.md,
      ),
      semanticLabel:
          '${document.documentType.label}, ${document.vehicleNumber}, '
          '${document.expiryStatus.label}'
          '${document.archived ? ', renewed' : ''}',
      child: layout.isCompact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [Expanded(child: identity), actions]),
                const SizedBox(height: Gap.sm),
                file,
                const SizedBox(height: Gap.xs),
                // Wrapped, not a row: a long countdown beside the renewed
                // mark is wider than a phone, and a chip that is clipped
                // says nothing.
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.xs,
                  children: [expiry, if (document.archived) archived],
                ),
              ],
            )
          : Row(
              children: [
                Expanded(flex: 4, child: identity),
                const SizedBox(width: Gap.md),
                Expanded(flex: 3, child: file),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 150,
                  child: Align(alignment: Alignment.centerLeft, child: expiry),
                ),
                const SizedBox(width: Gap.md),
                SizedBox(
                  width: 112,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: archived,
                  ),
                ),
                actions,
              ],
            ),
    );
  }

  /// The vehicle, the paper's own number and when it expires - in the order a
  /// reader scans. Each part is left out when the server did not send it,
  /// rather than printed as a dash in the middle of a sentence.
  static String _description(
    VehicleDocument document, {
    required bool showVehicle,
  }) {
    return [
      if (showVehicle) document.vehicleNumber,
      if (document.documentNumber case final number?
          when number.trim().isNotEmpty)
        number,
      if (document.expiryDate != null) 'to ${Fmt.day(document.expiryDate)}',
    ].join(' · ');
  }

  static IconData _icon(DocumentType type) => switch (type) {
    DocumentType.registration => LucideIcons.fileBadge,
    DocumentType.taxToken => LucideIcons.receipt,
    DocumentType.insurance => LucideIcons.shieldCheck,
    DocumentType.fitnessCertificate => LucideIcons.clipboardCheck,
    DocumentType.routePermit => LucideIcons.route,
    DocumentType.other => LucideIcons.fileText,
  };
}
