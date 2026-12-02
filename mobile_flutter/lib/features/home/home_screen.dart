import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/community_api.dart' show communityBannedProvider;
import '../../core/network/mentors_api.dart';
import '../../core/network/users_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../mentors/mentor_list_screen.dart';
import '../profile/profile_options.dart' show kStreamOptions;
import '../referrals/refer_home_card.dart';
import 'feed/community_feed_controller.dart';
import 'feed/home_feed.dart';
import 'feed/home_sections.dart';

/// Ranks a mentor list for the feed's stories — call-available mentors first
/// (same rule as the Mentors tab), then by rating within each group. An
/// unrated mentor sorts last, not to a 0.0 average (which would wrongly
/// outrank a mentor with a genuinely low real rating), then review count
/// breaks ties between mentors of the same rating.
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

/// The aspirant's Home: campus header, then the community feed
/// (UNI-41) and the Refer & Earn card.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }


  @override
  Widget build(BuildContext context) {
    final displayName = ref.watch(authControllerProvider).user?.displayName;
    final firstName = displayName?.split(' ').first;
    final mentorsAsync = ref.watch(mentorsListProvider(kNoMentorFilters));
    final myProfile = ref.watch(myProfileProvider).asData?.value;

    // Stories favour mentors from the stream chosen at signup, as long as it's
    // a value the filters understand.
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

    return Scaffold(
      backgroundColor: const Color(0xFFFBFAFF),
      body: RefreshIndicator(
        color: kFeedPurple,
        onRefresh: () async {
          ref.invalidate(mentorsListProvider(kNoMentorFilters));
          if (personalizedMentorFilters != null) {
            ref.invalidate(mentorsListProvider(personalizedMentorFilters));
          }
          ref.invalidate(communityBannedProvider);
          await ref.read(communityFeedProvider(FeedFilter.all).notifier).refresh();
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
                    HomeFeed(
                      displayName: displayName,
                      avatarUrl: myProfile?.avatarUrl,
                      colleges: const [],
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
