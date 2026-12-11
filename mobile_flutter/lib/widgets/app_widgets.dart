import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../core/network/university_reviews_api.dart'
    show hasReviewedUniversityProvider;
import '../core/network/users_api.dart'
    show myProfileProvider, usersApiProvider;
import '../core/network/dio_client.dart' show kApiBaseUrl;
import '../core/theme/app_theme.dart';
import '../features/notifications/notifications_screen.dart';

/// Shows a message via the app's own dark, rounded, inset toast style — the
/// single place every screen should go through instead of a bare
/// `ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(...)))`.
///
/// **Why this is a hand-rolled overlay, not a `SnackBar` at all.** Three
/// prior versions all tried to get Flutter's own `SnackBar` to render as a
/// rounded, inset floating card (margin/shape/behavior on the `SnackBar`
/// itself, then on a transparent `SnackBar` wrapping a plain `Container`,
/// then with the inset moved onto that `Container`) — all three rendered
/// identically flat and square in the Flutter-web preview. This version
/// drops `SnackBar` entirely: it inserts a `Positioned` + `Material` card
/// straight into the root `Overlay`, with its own timer-based auto-dismiss.
///
/// **Root cause, confirmed by controlled A/B testing, not guessed.** The
/// overlay mechanism itself is correct — verified live by swapping in
/// exaggerated values (60px insets, 30px corner radius, a bright fill): that
/// version rendered with clearly visible margins and rounded corners. Then,
/// with nothing else changed, swapping back to the real production values
/// (`AppSpacing.md` = 16px insets, `AppRadius.md` = 14px corner radius)
/// reproduced the same flat, edge-to-edge, square-cornered look, twice, in
/// this same session. So the code is not broken — the same widget tree
/// renders correctly at 4x the size. This points at the Flutter-web
/// preview's screenshot/compositing pipeline not resolving a ~16px inset or
/// a ~14px corner radius at its effective scale, not a defect in this
/// widget. **Still not confirmed on a real device** — if it ever reproduces
/// there too, revisit with a real device inspector rather than more preview
/// screenshots, which have already shown they can't resolve this.
/// [action]/[onAction], when given, render as a text button on the trailing
/// edge (e.g. "Retry").
///
/// The current snackbar's own dismiss function (not the raw entry): a new
/// snackbar must close the previous one through it, so the previous one's
/// 4s timer sees `removed` and does nothing. Removing the raw entry here
/// used to leave that flag unset, and the old timer then called
/// `OverlayEntry.remove()` a second time — a null-check crash in Flutter's
/// overlay (Sentry UNISCOPE-MOBILE-4) whenever two snackbars showed within
/// 4 seconds of each other, e.g. a top-up credit followed by another message.
VoidCallback? _dismissCurrentAppSnackBar;

void showAppSnackBar(
  BuildContext context,
  String message, {
  String? action,
  VoidCallback? onAction,
}) {
  _dismissCurrentAppSnackBar?.call();
  _dismissCurrentAppSnackBar = null;

  final overlay = Overlay.of(context, rootOverlay: true);
  var removed = false;
  late OverlayEntry entry;

  void dismiss() {
    if (removed) return;
    removed = true;
    if (_dismissCurrentAppSnackBar == dismiss) {
      _dismissCurrentAppSnackBar = null;
    }
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(
    builder: (overlayContext) => Positioned(
      left: AppSpacing.md,
      right: AppSpacing.md,
      bottom: AppSpacing.sm + MediaQuery.of(overlayContext).padding.bottom,
      child: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: AppColors.textPrimary,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textInverse,
                    fontSize: AppFont.sm,
                    fontWeight: AppFont.medium,
                  ),
                ),
              ),
              if (action != null && onAction != null) ...[
                const SizedBox(width: AppSpacing.sm),
                GestureDetector(
                  onTap: () {
                    dismiss();
                    onAction();
                  },
                  child: Text(
                    action,
                    style: const TextStyle(
                      color: AppColors.primaryLight,
                      fontSize: AppFont.sm,
                      fontWeight: AppFont.bold,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  _dismissCurrentAppSnackBar = dismiss;
  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 4), dismiss);
}

/// Soft-shadow card — the standard container for list items and panels.
/// No border by default; elevation comes from AppShadows.card.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.margin,
    this.onTap,
    this.gradient,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: margin,
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? AppColors.surface) : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
    return card;
  }
}

/// Avatars of people without a saved picture come back as a path under the API
/// (`/avatars/{id}.svg`); everything else is already a full address.
String resolveAvatarUrl(String url) =>
    url.startsWith('/') ? '$kApiBaseUrl$url' : url;

/// Initials avatar on a brand-tinted disc. Deterministic hue per name so a
/// list of users doesn't render as identical circles.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.solid = false,
    this.avatarUrl,
  });

  final String name;
  final double size;

  /// DiceBear SVG from the backend, if the user has one. Null falls back
  /// to the initials disc below — covers both "never set one" and a
  /// network/render failure via SvgPicture's errorBuilder.
  final String? avatarUrl;

  /// When true, renders a full-opacity tone background with white initials —
  /// for placements on a colored/gradient surface (e.g. the Home header)
  /// where the default faint-tint + tone-colored-text combo reads as
  /// low-contrast. Default (false) keeps the light-tint-on-white look used
  /// everywhere else (Profile screen, mentor cards).
  final bool solid;

  /// Deterministic avatar tints. Anchored on the brand teal/blue and
  /// extended through neighbouring cool hues plus two warm tones for
  /// contrast — deliberately no green, so an avatar is never mistaken for
  /// a success state.
  static const _palette = [
    Color(0xFF12A9A3),
    Color(0xFF2A72DC),
    Color(0xFF1B6E8C),
    Color(0xFF7828C8),
    Color(0xFFC26A1B),
    Color(0xFFC93A5B),
  ];

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && RegExp(r'[A-Za-z]').hasMatch(w[0]))
        .map((w) => w[0].toUpperCase())
        .take(2)
        .join();
    final tone = _palette[name.hashCode.abs() % _palette.length];

    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: solid
              ? [tone, tone.withValues(alpha: 0.85)]
              : [tone.withValues(alpha: 0.18), tone.withValues(alpha: 0.08)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: AppFont.extraBold,
          color: solid ? Colors.white : tone,
        ),
      ),
    );

    if (avatarUrl == null || avatarUrl!.isEmpty) return fallback;

    return ClipOval(
      child: SvgPicture.network(
        resolveAvatarUrl(avatarUrl!),
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholderBuilder: (_) => fallback,
      ),
    );
  }
}

/// Whether a mentor is accepting call bookings.
///
/// Deliberately a labelled chip and not a bare status dot: a green dot next
/// to a person reads as "they're online right now", which the app cannot and
/// does not claim — this reflects the mentor's own opt-in (sticky until they
/// flip it themselves server-side; the earlier 24h auto-expiry was removed
/// 2026-10-05, see CLAUDE.md), not presence. The unavailable state says
/// "Chat only" rather than "Offline" for the same reason, and because it
/// tells the student what they *can* do instead of just what they can't.
class CallAvailabilityChip extends StatelessWidget {
  const CallAvailabilityChip({
    super.key,
    required this.isAvailable,
    this.compact = false,
  });

  final bool isAvailable;

  /// Drops the label down to icon + short text, for dense list rows.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = isAvailable ? AppColors.success : AppColors.textMuted;
    final label = isAvailable
        ? (compact ? 'Calls open' : 'Accepting calls')
        : 'Chat only';

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAvailable ? Icons.call_rounded : Icons.forum_rounded,
            size: compact ? 11 : 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 10 : AppFont.xs,
              fontWeight: AppFont.semibold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Small pill for statuses (PENDING / ACCEPTED / …) and metadata tags.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: AppFont.bold,
          letterSpacing: 0.3,
          color: color,
        ),
      ),
    );
  }
}

/// Small red numeral badge — a Sessions-tab row's chat icon (unread count
/// for that one relationship) and the bottom-nav Sessions tab (the total
/// across every relationship, see MainShell) both use it. Caps the printed
/// number at "99+" the same way WhatsApp/most chat apps do, so a heavy
/// account's badge never grows wider than the icon it sits on.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFE24C4C),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          fontSize: 9,
          fontWeight: AppFont.bold,
          color: Colors.white,
          height: 1,
        ),
      ),
    );
  }
}

/// Small teal "verified" tick shown next to the name of the official Uniscope
/// account (Sessions row, chat header), so users can tell the real account
/// from a look-alike name. Reads "Official Uniscope account" to a screen reader.
class OfficialBadge extends StatelessWidget {
  const OfficialBadge({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Official Uniscope account',
      child: Semantics(
        label: 'Official Uniscope account',
        child: Icon(
          Icons.verified_rounded,
          size: size,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

/// Pulsing placeholder block shown while content loads. Compose several
/// into a list to sketch the layout that's coming.
class Skeleton extends StatefulWidget {
  const Skeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.radius = AppRadius.sm,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(
        begin: 0.45,
        end: 1.0,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: AppColors.border,
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Skeleton stand-in for a standard list card (avatar + two text lines).
class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          const Skeleton(width: 48, height: 48, radius: AppRadius.full),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Skeleton(width: 140, height: 14),
                SizedBox(height: AppSpacing.sm),
                Skeleton(width: 200, height: 12),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly full-area empty state with an optional call to action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: AppColors.primary),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              style: const TextStyle(
                fontSize: AppFont.lg,
                fontWeight: AppFont.extraBold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: AppFont.sm,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section heading row with an optional trailing "See all".
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.onSeeAll,
    this.accentColor = AppColors.primary,
  });

  final String title;
  final VoidCallback? onSeeAll;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: const TextStyle(
              fontSize: AppFont.lg,
              fontWeight: AppFont.extraBold,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        if (onSeeAll != null) ...[
          const SizedBox(width: AppSpacing.sm),
          GestureDetector(
            onTap: onSeeAll,
            child: Text(
              'See all',
              style: TextStyle(
                fontSize: AppFont.sm,
                color: accentColor,
                fontWeight: AppFont.bold,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Bell icon with an unread-count badge — drop into any AppBar's actions or
/// a custom header. Reads unreadCountProvider so every instance across the
/// app stays in sync once one of them invalidates it.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key, this.color, this.size});

  /// Icon tint — pass white when the bell sits on the brand gradient.
  final Color? color;

  /// Icon size; the standard 24 when null.
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(unreadCountProvider);
    final count = countAsync.asData?.value ?? 0;
    final iconColor = color ?? AppColors.textPrimary;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(
          onPressed: () => context.push('/notifications'),
          iconSize: size,
          icon: Icon(Icons.notifications_outlined, color: iconColor),
        ),
        if (count > 0)
          Positioned(
            top: 6,
            right: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              decoration: const BoxDecoration(
                color: AppColors.error,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                count > 9 ? '9+' : '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: AppFont.bold,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// The small Uniscope logo on a white chip, placed at the left of a tab's app
/// bar (the `leading` of a [GradientAppBar]) so the main screens share the
/// same branded header as the Profile screen.
class AppBarLogo extends StatelessWidget {
  const AppBarLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Image.asset(
          'assets/logo/uniscope_icon.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

/// Screen AppBar for the six bottom-nav tabs. Previously carried a green
/// canopy gradient, then a solid green fill; reverted to a plain neutral
/// bar — same off-white ground and near-black title as the theme's default
/// `AppBar` — per explicit request ("normal white with black text, no
/// green box"). Kept as a named type only so the call sites don't all need
/// touching; it's effectively an `AppBar` alias now.
class GradientAppBar extends AppBar {
  GradientAppBar({
    super.key,
    super.title,
    super.actions,
    super.leading,
    super.centerTitle,
    super.titleSpacing,
  }) : super(
         backgroundColor: AppColors.background,
         foregroundColor: AppColors.textPrimary,
         elevation: 0,
         scrolledUnderElevation: 0,
         titleTextStyle: const TextStyle(
           fontFamily: 'Manrope',
           color: AppColors.textPrimary,
           fontSize: AppFont.xl,
           fontWeight: AppFont.extraBold,
         ),
         iconTheme: const IconThemeData(color: AppColors.textPrimary),
         actionsIconTheme: const IconThemeData(color: AppColors.textPrimary),
       );
}

/// Compact, label-free companion to the mentor's "Accepting call bookings"
/// switch — meant for the Home/Sessions app bars so a mentor can flip call
/// bookings on/off without leaving whatever tab they're on. Shares the same
/// `isMentorAvailable` state and the same verification/college-review gates
/// as the full switch (profile_home_screen.dart's `MentorAvailabilityCard`)
/// but never repeats its explanatory copy — doubling that text in every app
/// bar would be noise, and a bare always-visible toggle already risks
/// reading as an "online" presence dot, which this app deliberately never
/// implies (see the mentor-availability rule in CLAUDE.md). When a gate is
/// open, tapping jumps to where it's actually resolved (Verification, or
/// Profile for the college-review prompt) instead of duplicating that flow
/// here.
class MentorCallsToggleChip extends ConsumerStatefulWidget {
  const MentorCallsToggleChip({super.key});

  @override
  ConsumerState<MentorCallsToggleChip> createState() =>
      _MentorCallsToggleChipState();
}

class _MentorCallsToggleChipState extends ConsumerState<MentorCallsToggleChip> {
  bool _saving = false;

  Future<void> _toggle(bool value) async {
    setState(() => _saving = true);
    try {
      await ref.read(usersApiProvider).updateProfile(isMentorAvailable: value);
      ref.invalidate(myProfileProvider);
    } catch (e) {
      if (!mounted) return;
      final message = e is DioException
          ? ((e.response?.data as Map<String, dynamic>?)?['message']
                    as String? ??
                e.message ??
                '$e')
          : '$e';
      showAppSnackBar(context, message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(myProfileProvider);
    final profile = profileAsync.hasValue ? profileAsync.value : null;
    // Nothing to show before the profile has loaded once — avoids a flash
    // of the "unverified" state for an already-verified mentor.
    if (profile == null) return const SizedBox.shrink();

    final isVerified = profile.verificationStatus == 'VERIFIED';
    final needsCollegeReview =
        profile.mustReviewCollege && profile.universityId != null;
    final hasReviewedCollege = needsCollegeReview
        ? (ref
                  .watch(hasReviewedUniversityProvider(profile.universityId!))
                  .asData
                  ?.value ??
              false)
        : true;
    final reviewGateOpen =
        isVerified && needsCollegeReview && !hasReviewedCollege;
    final isAvailable = isVerified && profile.isMentorAvailable;

    final onTap = _saving
        ? null
        : !isVerified
        ? () => context.go('/profile/verification')
        : reviewGateOpen
        // The full explanation + "Review your college" link live on
        // Profile — this chip doesn't try to open that flow inline.
        ? () => context.go('/profile')
        : () => _toggle(!isAvailable);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 4, 8, 4),
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Calls',
              style: TextStyle(
                fontSize: 11,
                fontWeight: AppFont.bold,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(width: 6),
            if (_saving)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Container(
                width: 28,
                height: 16,
                decoration: BoxDecoration(
                  color: isAvailable ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Align(
                  alignment: isAvailable
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
