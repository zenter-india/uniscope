import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/referrals_api.dart' show referralsProvider;
import '../../core/network/users_api.dart'
    show myProfileProvider, syncOfficialFlag;
import '../../core/referrals/referral_nudges.dart';
import '../../core/sharing/share_impact_nudge.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../home/feed/coach_targets.dart';
import '../promotions/promotion_popup.dart';
import '../referrals/referral_prompt_host.dart';
import '../sessions/call_request_watcher.dart';
import '../sessions/session_list_screen.dart' show sessionsListProvider;

/// Bottom navigation shell — tab set is role-dependent (see app_router.dart),
/// active tab gets a soft pill highlight.
class MainShell extends ConsumerWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
    required this.tabs,
  });

  final StatefulNavigationShell navigationShell;
  final List<TabItem> tabs;

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Total unread messages across every relationship (both roles — the
    // same sessionsListProvider both Sessions-tab row types already read,
    // so this rides free of any extra request), badged on the Sessions
    // tab's icon. Watching this here means the badge stays live even while
    // the user is on a completely different tab.
    final sessions = ref.watch(sessionsListProvider).asData?.value ?? const [];
    final totalUnread = sessions.fold<int>(0, (sum, s) => sum + s.unreadCount);
    // UNI-43/UNI-42: a small dot on the Profile tab (where Refer and earn and
    // Share your impact live) until the user has opened each once. Also keeps the summary
    // loaded for the whole shell, so Home, Wallet and the prompt share it.
    ref.watch(referralsProvider);
    // Keep the saved "official" flag current: an admin may have switched it
    // after this person logged in (the app saves the user at login).
    final updatedUser = syncOfficialFlag(
      ref.watch(authControllerProvider.select((s) => s.user)),
      ref.watch(myProfileProvider).asData?.value,
    );
    if (updatedUser != null) {
      Future.microtask(
        () => ref.read(authControllerProvider.notifier).setUser(updatedUser),
      );
    }
    // The official Uniscope account has no Wallet and no referral prompts (it
    // never earns), but keeps Sessions: it starts chats with users there. It
    // takes no calls.
    final isOfficial = ref.watch(
      authControllerProvider.select((s) => s.user?.isOfficial ?? false),
    );
    // No dot for the official account: the rows it points to are hidden for it.
    final referIsNew =
        !isOfficial &&
        (ref.watch(referralIsNewProvider) ||
            ref.watch(shareImpactIsNewProvider));

    return Scaffold(
      body: navigationShell,
      // A pending/live call's status no longer floats globally over every
      // tab for either role (2026-09-11 product decision — previously
      // mentors got a global ActiveSessionDock here while aspirants already
      // saw it scoped inline inside the relevant chat; now both roles work
      // the same way: SessionChatScreen renders its own scoped
      // ActiveSessionDock for whichever counterpart that chat is with). A
      // mentor still sees every pending request at a glance on the Sessions
      // tab itself (_MentorStudentRow's inline Accept/Reject) — this just
      // removes the redundant cross-app banner.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Polls for an outstanding call and (aspirant side) jumps into
          // /call/:id when the mentor accepts — the stand-in for a real
          // incoming-call push. Renders nothing.
          const CallRequestWatcher(),
          // Shows admin "Promotions" the user hasn't seen yet as a popup when
          // the app opens (UNI-58). Renders nothing.
          const PromotionPopupHost(),
          // UNI-43: "Earn ₹50 for every mentor you invite" prompt, and the
          // "You earned ₹50!" celebration. Renders nothing until it has
          // something helpful to say.
          if (!isOfficial) const ReferralPromptHost(),
          Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              boxShadow: [
                BoxShadow(
                  color: Color(0x0D0F1D17),
                  blurRadius: 20,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      if (!isOfficial || tabs[i].label != 'Wallet') ...[
                        Expanded(
                          child: _TabButton(
                            item: tabs[i],
                            focused: i == navigationShell.currentIndex,
                            onTap: () => _onTap(i),
                            badgeCount: tabs[i].label == 'Sessions'
                                ? totalUnread
                                : 0,
                            showDot: tabs[i].label == 'Profile' && referIsNew,
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TabItem {
  const TabItem(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon;
  final IconData activeIcon;
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.item,
    required this.focused,
    required this.onTap,
    this.badgeCount = 0,
    this.showDot = false,
  });

  final TabItem item;
  final bool focused;
  final VoidCallback onTap;

  /// A plain "something new here" dot (no number). Profile tab only, while
  /// Refer and earn is still unopened.
  final bool showDot;

  /// Total unread count for this tab (Sessions only, today) — 0 shows no
  /// badge. See MainShell.
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final color = focused ? AppColors.primary : AppColors.textMuted;
    return KeyedSubtree(
      key: CoachTargets.tab(item.label),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  // Narrower horizontal padding so six tabs (aspirant: +
                  // Wallet) still breathe on a small phone.
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: focused
                        ? AppColors.primaryLight
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Icon(
                    focused ? item.activeIcon : item.icon,
                    size: 24,
                    color: color,
                  ),
                ),
                if (badgeCount > 0)
                  Positioned(
                    top: -2,
                    right: 4,
                    child: UnreadBadge(count: badgeCount),
                  )
                else if (showDot)
                  Positioned(
                    top: 0,
                    right: 8,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.surface,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: focused ? AppFont.bold : AppFont.medium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
