import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/community_api.dart' show communityBannedProvider;
import '../../core/network/users_api.dart' show myProfileProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../referrals/refer_home_card.dart';
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_sections.dart';

/// Mentor's Home tab: the same layout as the aspirant's — campus header,
/// shortcuts, the community feed (UNI-41) and Refer & Earn — with the
/// mentor's own destinations and the Calls switch in the header.
class MentorLandingScreen extends ConsumerStatefulWidget {
  const MentorLandingScreen({super.key});

  @override
  ConsumerState<MentorLandingScreen> createState() =>
      _MentorLandingScreenState();
}

class _MentorLandingScreenState extends ConsumerState<MentorLandingScreen> {
  final _feedKey = GlobalKey();

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  void _scrollToFeed() {
    final ctx = _feedKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayName = ref.watch(authControllerProvider).user?.displayName;
    final firstName = displayName?.split(' ').first;
    final myAvatarUrl = ref.watch(myProfileProvider).asData?.value.avatarUrl;

    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      body: RefreshIndicator(
        color: kFeedPurple,
        onRefresh: () async {
          ref.invalidate(communityBannedProvider);
          await ref.read(communityFeedProvider.notifier).refresh();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeHero(
                greeting: _greeting,
                firstName: firstName,
                displayName: displayName,
                avatarUrl: myAvatarUrl,
                headline: 'Your mentoring\nspace',
                trailing: const MentorCallsToggleChip(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  22,
                  AppSpacing.md,
                  AppSpacing.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HomeShortcuts(
                      items: [
                        ShortcutItem('Discover', Icons.school_rounded, const Color(0xFFEAE2FF), kFeedPurple, () => context.go('/colleges')),
                        ShortcutItem('Reviews', Icons.star_rounded, const Color(0xFFFFE5D6), const Color(0xFFD9622B), () => context.push('/profile/reviews')),
                        ShortcutItem('Sessions', Icons.event_rounded, const Color(0xFFD8F3E7), const Color(0xFF1F8F66), () => context.go('/chats')),
                        ShortcutItem('Wallet', Icons.account_balance_wallet_rounded, const Color(0xFFDCEBFF), const Color(0xFF2F6FD6), () => context.go('/dashboard')),
                        ShortcutItem('Community', Icons.groups_rounded, const Color(0xFFFFDCEB), const Color(0xFFC93D82), _scrollToFeed),
                      ],
                    ),
                    const SizedBox(height: 26),
                    HomeFeed(
                      anchorKey: _feedKey,
                      displayName: displayName,
                      avatarUrl: myAvatarUrl,
                      colleges: const [],
                      mentors: const [],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    const ReferHomeCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
