import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../config/app_theme.dart';
import '../config/design.dart';
import '../config/destinations.dart';
import '../providers/auth_providers.dart';
import '../providers/navigation_providers.dart';
import '../providers/theme_providers.dart';
import 'app_avatar.dart';

/// The frame the signed-in app lives in.
///
/// One shell, three shapes, chosen by how wide the window is rather than by
/// what kind of device it is - a desktop window dragged narrow gets the phone
/// layout, which is the right answer and the only one that can be relied on.
///
/// * **expanded** - a rail with labels, because there is room and a named
///   destination is faster to hit than a remembered icon.
/// * **medium** - the same rail, icons only, with tooltips.
/// * **compact** - a bottom bar for the three sections people open the app
///   for, and one sheet for the rest, plus a slim top bar carrying the
///   account controls the rail would otherwise hold.
///
/// The body is kept alive across sections in an [IndexedStack]: moving from
/// Vehicles to the Dashboard and back should not re-fetch the list and lose
/// the reader's scroll position.
class AppShell extends ConsumerWidget {
  const AppShell({required this.sectionBuilder, super.key});

  /// Builds a section's screen. Passed in rather than switched on here so the
  /// shell has no opinion about what a section contains, and so a test can
  /// mount the shell without the real screens.
  final Widget Function(AppSection section) sectionBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = Layout.of(context);
    final current = ref.watch(sectionProvider);
    final surfaces = context.surfaces;

    final body = IndexedStack(
      index: AppSection.values.indexOf(current),
      sizing: StackFit.expand,
      children: [
        for (final section in AppSection.values)
          // Each section keeps its own navigation and scroll state while the
          // others are hidden.
          _SectionLayer(
            isVisible: section == current,
            child: sectionBuilder(section),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: surfaces.page,
      body: SafeArea(
        child: layout.hasRail
            ? Row(
                children: [
                  NavRail(expanded: layout == Layout.expanded),
                  Expanded(child: body),
                ],
              )
            : Column(
                children: [
                  const CompactTopBar(),
                  Expanded(child: body),
                  const BottomBar(),
                ],
              ),
      ),
    );
  }
}

/// Keeps a hidden section's subtree built but out of the way of taps and
/// screen readers. An [IndexedStack] alone still exposes its hidden children
/// to assistive technology.
class _SectionLayer extends StatelessWidget {
  const _SectionLayer({required this.isVisible, required this.child});

  final bool isVisible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: !isVisible,
      child: ExcludeFocus(excluding: !isVisible, child: child),
    );
  }
}

/// The side navigation, with labels when there is room for them.
class NavRail extends ConsumerWidget {
  const NavRail({required this.expanded, super.key});

  final bool expanded;

  static const double expandedWidth = 228;
  static const double collapsedWidth = 76;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surfaces = context.surfaces;
    final current = ref.watch(sectionProvider);

    return AnimatedContainer(
      duration: Motion.base,
      curve: Motion.enter,
      width: expanded ? expandedWidth : collapsedWidth,
      decoration: BoxDecoration(
        color: surfaces.card,
        border: Border(right: BorderSide(color: surfaces.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.lg, Gap.md, Gap.lg),
            child: BrandMark(showWords: expanded),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              children: [
                for (final section in AppSection.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: Gap.xs),
                    child: NavItem(
                      section: section,
                      selected: section == current,
                      showLabel: expanded,
                      onTap: () =>
                          ref.read(sectionProvider.notifier).go(section),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Gap.sm),
            child: AccountStrip(expanded: expanded),
          ),
        ],
      ),
    );
  }
}

/// One destination.
///
/// A selected destination is filled with ink, not tinted with a colour: in
/// this app colour means state, and "where I am" is not a state of the fleet.
/// The fill is also the strongest contrast available, which is what a
/// you-are-here marker should be.
class NavItem extends StatefulWidget {
  const NavItem({
    required this.section,
    required this.selected,
    required this.showLabel,
    required this.onTap,
    super.key,
  });

  final AppSection section;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  State<NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final selected = widget.selected;

    final foreground = selected
        ? surfaces.inkInverse
        : (_hovered ? surfaces.ink : surfaces.inkMuted);

    final item = AnimatedContainer(
      duration: Motion.fast,
      curve: Motion.enter,
      height: Measure.tapTarget,
      padding: EdgeInsets.symmetric(horizontal: widget.showLabel ? Gap.md : 0),
      decoration: BoxDecoration(
        color: selected
            ? surfaces.ink
            : (_hovered ? surfaces.hover : const Color(0x00000000)),
        borderRadius: Corner.control,
      ),
      child: Row(
        mainAxisAlignment: widget.showLabel
            ? MainAxisAlignment.start
            : MainAxisAlignment.center,
        children: [
          Icon(widget.section.icon, size: Measure.iconMd, color: foreground),
          if (widget.showLabel) ...[
            const SizedBox(width: Gap.md),
            Expanded(
              child: Text(
                widget.section.title,
                style: context.texts.small.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: widget.section.title,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          // A collapsed rail is icons only, so the name has to be reachable
          // some other way than by guessing.
          child: widget.showLabel
              ? item
              : ShadTooltip(
                  builder: (context) => Text(widget.section.title),
                  child: item,
                ),
        ),
      ),
    );
  }
}

/// The product's mark: a monogram, and the name when there is room.
///
/// Drawn rather than an asset, so it is one file fewer to keep in step and it
/// takes its colours from the theme in both modes.
class BrandMark extends StatelessWidget {
  const BrandMark({required this.showWords, super.key});

  final bool showWords;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final texts = context.texts;

    final monogram = DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.ink,
        borderRadius: Corner.control,
      ),
      child: SizedBox.square(
        dimension: 34,
        child: Center(
          child: Text(
            'S',
            style: texts.h4.copyWith(
              color: surfaces.inkInverse,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );

    if (!showWords) {
      return Semantics(
        label: 'Stark VMS',
        child: Center(child: monogram),
      );
    }

    return Row(
      children: [
        monogram,
        const SizedBox(width: Gap.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Stark VMS',
                style: texts.h4,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text('Fleet', style: texts.muted.copyWith(fontSize: 11)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Who is signed in, the theme switch, and the way out.
class AccountStrip extends ConsumerWidget {
  const AccountStrip({required this.expanded, super.key});

  final bool expanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surfaces = context.surfaces;
    final user = ref.watch(authProvider).user;
    final name = user?.displayName ?? 'Signed in';
    final brightness = ShadTheme.of(context).brightness;

    final themeButton = ShadButton.ghost(
      onPressed: () => ref.read(themeModeProvider.notifier).toggle(brightness),
      // The button offers the *other* theme, so the icon is the one the press
      // leads to rather than the one in use - the same way a light switch is
      // labelled by what it turns on.
      leading: Icon(
        brightness == Brightness.dark ? LucideIcons.sun : LucideIcons.moon,
        size: Measure.iconMd,
      ),
      child: expanded
          ? Text(brightness == Brightness.dark ? 'Light' : 'Dark')
          : null,
    );

    final signOutButton = ShadButton.ghost(
      onPressed: () => ref.read(authProvider.notifier).signOut(),
      leading: const Icon(LucideIcons.logOut, size: Measure.iconMd),
      child: expanded ? const Text('Sign out') : null,
    );

    if (!expanded) {
      return Column(
        children: [
          AppAvatar(name: name, size: 32),
          const SizedBox(height: Gap.xs),
          themeButton,
          signOutButton,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: surfaces.sunken,
            borderRadius: Corner.control,
            border: Border.all(color: surfaces.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Gap.sm),
            child: Row(
              children: [
                AppAvatar(name: name, size: 30),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Text(
                    name,
                    style: context.texts.small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Gap.xs),
        // Stacked, not side by side: two ghost buttons sharing a 228px rail
        // leave each about 70px, which an icon and "Sign out" do not fit into.
        // A row that overflows by a few pixels is the kind of thing that looks
        // fine in English and breaks in Bengali.
        themeButton,
        signOutButton,
      ],
    );
  }
}

/// The phone's top bar: the brand, and the controls the rail would have held.
class CompactTopBar extends ConsumerWidget {
  const CompactTopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surfaces = context.surfaces;
    final brightness = ShadTheme.of(context).brightness;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.card,
        border: Border(bottom: BorderSide(color: surfaces.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.md,
          vertical: Gap.sm,
        ),
        child: Row(
          children: [
            const Expanded(child: BrandMark(showWords: true)),
            ShadButton.ghost(
              onPressed: () =>
                  ref.read(themeModeProvider.notifier).toggle(brightness),
              leading: Icon(
                brightness == Brightness.dark
                    ? LucideIcons.sun
                    : LucideIcons.moon,
                size: Measure.iconMd,
              ),
            ),
            ShadButton.ghost(
              onPressed: () => ref.read(authProvider.notifier).signOut(),
              leading: const Icon(LucideIcons.logOut, size: Measure.iconMd),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone's bottom bar: three sections and a way to the other three.
class BottomBar extends ConsumerWidget {
  const BottomBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surfaces = context.surfaces;
    final current = ref.watch(sectionProvider);
    final overflowActive = !current.isPrimary;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: surfaces.card,
        border: Border(top: BorderSide(color: surfaces.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.sm,
          vertical: Gap.sm,
        ),
        child: Row(
          children: [
            for (final section in AppSection.primary)
              Expanded(
                child: BottomBarItem(
                  label: section.shortTitle,
                  icon: section.icon,
                  selected: section == current,
                  onTap: () => ref.read(sectionProvider.notifier).go(section),
                ),
              ),
            Expanded(
              child: BottomBarItem(
                // When a section behind the overflow is the one on screen, the
                // button says which: "More" while looking at Maintenance would
                // leave the bar claiming nothing is selected.
                label: overflowActive ? current.shortTitle : 'More',
                icon: overflowActive ? current.icon : LucideIcons.ellipsis,
                selected: overflowActive,
                onTap: () => showSectionSheet(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BottomBarItem extends StatelessWidget {
  const BottomBarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    final foreground = selected ? surfaces.ink : surfaces.inkMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: Measure.tapTarget,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // The selected item is marked by a filled pill behind the icon,
              // so the bar reads at a glance without relying on the weight of
              // two words.
              AnimatedContainer(
                duration: Motion.fast,
                curve: Motion.enter,
                padding: const EdgeInsets.symmetric(
                  horizontal: Gap.md,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: selected ? surfaces.hover : const Color(0x00000000),
                  borderRadius: Corner.pill,
                ),
                child: Icon(icon, size: Measure.iconMd, color: foreground),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: context.texts.muted.copyWith(
                  color: foreground,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The overflow: every section, so the sheet is also a way back to the three
/// in the bar.
Future<void> showSectionSheet(BuildContext context, WidgetRef ref) {
  return showShadSheet<void>(
    context: context,
    side: ShadSheetSide.bottom,
    builder: (sheetContext) => ShadSheet(
      title: const Text('Go to'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final section in AppSection.values)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: NavItem(
                section: section,
                selected: section == ref.read(sectionProvider),
                showLabel: true,
                onTap: () {
                  ref.read(sectionProvider.notifier).go(section);
                  Navigator.of(sheetContext).pop();
                },
              ),
            ),
        ],
      ),
    ),
  );
}
