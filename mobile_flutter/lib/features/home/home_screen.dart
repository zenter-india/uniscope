import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/college_wishlist_api.dart'
    show savedCollegeIdsProvider;
import '../../core/network/mentors_api.dart';
import '../../core/network/universities_api.dart';
import '../../core/network/users_api.dart';
import '../../core/network/wishlist_api.dart' show savedMentorIdsProvider;
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../mentors/mentor_list_screen.dart';
import '../profile/profile_options.dart' show kStreamOptions;
import '../referrals/refer_home_card.dart';
import '../sessions/session_list_screen.dart' show sessionsListProvider;
import '../wallet/wallet_screen.dart' show walletBalanceProvider;
import '../../core/network/community_api.dart' show communityBannedProvider;
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_sections.dart';

/// Ranks a mentor list for the feed's stories and posts — call-available
/// mentors first (same rule as the Mentors tab), then by rating within each
/// group. An unrated mentor sorts last, not to a 0.0 average (which would
/// wrongly outrank a mentor with a genuinely low real rating), then review
/// count breaks ties between mentors of the same rating.
List<Mentor> _topMentors(List<Mentor> mentors, {int take = 8}) {
  int byRating(Mentor a, Mentor b) {
    final ratingA = a.rating ?? -1;
    final ratingB = b.rating ?? -1;
    if (ratingA != ratingB) return ratingB.compareTo(ratingA);
    return b.reviewCount.compareTo(a.reviewCount);
  }

  final available = mentors.where((m) => m.isAvailable).toList()
    ..sort(byRating);
  final rest = mentors.where((m) => !m.isAvailable).toList()..sort(byRating);
  return [...available, ...rest].take(take).toList();
}

/// Fallback for "Recommended colleges" when the real ranked list is empty —
/// e.g. nothing in the aspirant's stream has been reviewed yet. Alphabetical,
/// since the plain catalogue has no ranking signal of its own.
List<University> _collegesForYouFallback(
  List<University> universities, {
  int take = 8,
}) {
  final sorted = [...universities]..sort((a, b) => a.name.compareTo(b.name));
  return sorted.take(take).toList();
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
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
    final universitiesAsync = ref.watch(universitiesListProvider);
    final mentorsAsync = ref.watch(mentorsListProvider(kNoMentorFilters));
    final sessions = ref.watch(sessionsListProvider).asData?.value ?? const [];
    final myProfile = ref.watch(myProfileProvider).asData?.value;
    final rankedCollegesAsync = ref.watch(topCollegesForMentorProvider);
    final savedColleges = ref.watch(savedCollegeIdsProvider).value?.length ?? 0;
    final savedMentors = ref.watch(savedMentorIdsProvider).value?.length ?? 0;
    final wallet = ref.watch(walletBalanceProvider).asData?.value;

    // Personalize by the stream chosen at signup, as long as it's a value the
    // filters understand.
    final myStream = myProfile?.stream;
    final effectiveStream =
        (myStream != null && kStreamOptions.contains(myStream))
        ? myStream
        : null;
    final personalizedMentorFilters = effectiveStream == null
        ? null
        : (
            stream: effectiveStream,
            qualification: null,
            specialization: null,
            language: null,
          );
    final streamMentorsAsync = personalizedMentorFilters == null
        ? null
        : ref.watch(mentorsListProvider(personalizedMentorFilters));
    final streamMentors = streamMentorsAsync?.asData?.value ?? const [];
    final topMentors = _topMentors(
      streamMentors.isNotEmpty
          ? streamMentors
          : mentorsAsync.asData?.value ?? const [],
    );

    final allColleges = universitiesAsync.asData?.value ?? const [];
    final streamColleges = effectiveStream == null
        ? const <University>[]
        : allColleges.where((u) => u.stream == effectiveStream).toList();
    final rankedColleges = rankedCollegesAsync.asData?.value ?? const [];
    final collegesForYou = rankedColleges.isNotEmpty
        ? rankedColleges.take(8).toList()
        : _collegesForYouFallback(
            streamColleges.isNotEmpty ? streamColleges : allColleges,
          );

    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      body: RefreshIndicator(
        color: kFeedPurple,
        onRefresh: () async {
          ref.invalidate(universitiesListProvider);
          ref.invalidate(mentorsListProvider(kNoMentorFilters));
          ref.invalidate(topCollegesForMentorProvider);
          ref.invalidate(sessionsListProvider);
          ref.invalidate(walletBalanceProvider);
          ref.invalidate(communityBannedProvider);
          await ref.read(communityFeedProvider.notifier).refresh();
          if (personalizedMentorFilters != null) {
            ref.invalidate(mentorsListProvider(personalizedMentorFilters));
          }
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
                avatarUrl: myProfile?.avatarUrl,
                headline: 'Find the campus\nthat fits you',
                onSearch: () => context.go('/colleges'),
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
                        ShortcutItem('Colleges', Icons.school_rounded, const Color(0xFFEAE2FF), kFeedPurple, () => context.go('/colleges')),
                        ShortcutItem('Mentors', Icons.person_rounded, const Color(0xFFFFE5D6), const Color(0xFFD9622B), () => context.go('/mentors')),
                        ShortcutItem('Sessions', Icons.event_rounded, const Color(0xFFD8F3E7), const Color(0xFF1F8F66), () => context.go('/chats')),
                        ShortcutItem('Wallet', Icons.account_balance_wallet_rounded, const Color(0xFFDCEBFF), const Color(0xFF2F6FD6), () => context.go('/wallet')),
                        ShortcutItem('Community', Icons.groups_rounded, const Color(0xFFFFDCEB), const Color(0xFFC93D82), _scrollToFeed),
                      ],
                    ),
                    const SizedBox(height: 26),
                    HomeStats(
                      title: 'Your overview',
                      stats: [
                        StatItem(Icons.bookmark_rounded, const Color(0xFFEAE2FF), kFeedPurple, '$savedColleges', 'Saved colleges'),
                        StatItem(Icons.person_rounded, const Color(0xFFFFE5D6), const Color(0xFFD9622B), '$savedMentors', 'Mentors followed'),
                        StatItem(Icons.timer_rounded, const Color(0xFFD8F3E7), const Color(0xFF1F8F66), '${wallet?.availableUniminutes ?? 0}', 'Uniminutes left'),
                      ],
                    ),
                    const SizedBox(height: 26),
                    UpcomingSessionCard(sessions: sessions, isMentor: false),
                    const SizedBox(height: 26),
                    RecommendedColleges(colleges: collegesForYou),
                    const SizedBox(height: 26),
                    HomeFeed(
                      anchorKey: _feedKey,
                      displayName: displayName,
                      avatarUrl: myProfile?.avatarUrl,
                      colleges: collegesForYou,
                      mentors: topMentors,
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
