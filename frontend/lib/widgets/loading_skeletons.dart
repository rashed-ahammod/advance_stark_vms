import 'package:flutter/widgets.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import 'app_card.dart';

/// Loading, in the shape of what is coming.
///
/// Why not a spinner: a spinner says only "wait", and the screen then jumps
/// into existence. A skeleton in the real layout's shape means the page is
/// already the right size when the data lands, so nothing moves under the
/// reader's eye - and it tells them *what* is loading. The whole app loads this
/// way, which is why the skeletons live here rather than being redrawn per
/// screen.
///
/// The effect is a slow pulse, not a fast shimmer: a dashboard that may hold
/// twenty skeletons at once would otherwise look like it was vibrating.
class LoadingSkeleton extends StatelessWidget {
  const LoadingSkeleton({required this.child, super.key, this.enabled = true});

  /// A real subtree, built with placeholder values; [Skeletonizer] replaces its
  /// text and boxes with bones. Building the real widgets is the point: the
  /// skeleton cannot drift out of step with the layout it stands in for.
  final Widget child;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return Skeletonizer(
      enabled: enabled,
      containersColor: surfaces.track,
      effect: PulseEffect(
        from: surfaces.track,
        to: surfaces.hover,
        duration: const Duration(milliseconds: 1100),
      ),
      child: child,
    );
  }
}

/// A plain bone, for the places where there is no real widget to stand in -
/// a photo that has not arrived, a chart's area.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 12,
    this.radius = Corner.chip,
  });

  final double? width;
  final double height;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return Bone(width: width, height: height, borderRadius: radius);
  }
}

/// The dashboard's waiting state: a row of tiles in the right places.
class StatTileSkeleton extends StatelessWidget {
  const StatTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 86, height: 10),
          SizedBox(height: Gap.md),
          SkeletonBox(width: 56, height: 26, radius: Corner.control),
          SizedBox(height: Gap.sm),
          SkeletonBox(width: 104, height: 10),
        ],
      ),
    );
  }
}

/// A list's waiting state: [rows] lines in a card, with the same height a real
/// row has, so the list does not resize when the rows arrive.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.rows = 6, this.hasLeading = true});

  final int rows;

  /// A vehicle and a driver list both lead with a photo; a document list does
  /// not.
  final bool hasLeading;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    return AppCard(
      padding: EdgeInsets.zero,
      // The skeleton stands in for a list, so it is allowed to be taller than
      // the space under the header - as the list itself is. Without this it is
      // a plain Column in an Expanded, and a page whose header grows by one
      // line turns the placeholder into an overflow.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            for (var i = 0; i < rows; i++)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: i == rows - 1
                          ? const Color(0x00000000)
                          : surfaces.border,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.lg,
                    vertical: Gap.md,
                  ),
                  child: Row(
                    children: [
                      if (hasLeading) ...[
                        const SkeletonBox(
                          width: 36,
                          height: 36,
                          radius: Corner.control,
                        ),
                        const SizedBox(width: Gap.md),
                      ],
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SkeletonBox(width: 148, height: 12),
                            SizedBox(height: Gap.sm),
                            SkeletonBox(width: 96, height: 10),
                          ],
                        ),
                      ),
                      const SkeletonBox(
                        width: 72,
                        height: 22,
                        radius: Corner.chip,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
