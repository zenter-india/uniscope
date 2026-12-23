import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:uniscope_mobile/core/network/college_wishlist_api.dart';
import 'package:uniscope_mobile/core/network/payouts_api.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/features/sessions/call_time_windows.dart'
    show dayMonthLabel;
import 'package:uniscope_mobile/core/network/wallet_api.dart';
import 'package:uniscope_mobile/core/network/wishlist_api.dart';
import 'package:uniscope_mobile/features/home/feed/community_feed_controller.dart';
import 'package:uniscope_mobile/features/wallet/wallet_screen.dart'
    show walletBalanceProvider;
import 'package:uniscope_mobile/features/profile/profile_page_parts.dart';
import 'package:uniscope_mobile/state/auth_controller.dart' show UserRole;

class _FakeFeed extends CommunityFeedController {
  _FakeFeed(super.filter);
  @override
  CommunityFeedState build() => const CommunityFeedState();
  @override
  Future<void> refresh() async {}
}

class _NoMentorIds extends SavedMentorIdsNotifier {
  @override
  Future<Set<String>> build() async => <String>{};
}

class _NoCollegeIds extends SavedCollegeIdsNotifier {
  @override
  Future<Set<String>> build() async => <String>{};
}

class _LoadingFeed extends CommunityFeedController {
  _LoadingFeed(super.filter);
  @override
  CommunityFeedState build() => const CommunityFeedState(loading: true);
  @override
  Future<void> refresh() async {}
}

class _FakeUsersApi extends UsersApi {
  _FakeUsersApi({this.fail = false}) : super(Dio());
  final bool fail;
  String? savedBio;

  @override
  Future<UserProfile> updateProfile({
    String? displayName,
    String? bio,
    String? specialty,
    List<String>? languages,
    bool? isMentorAvailable,
    String? gender,
    String? state,
    String? city,
    String? qualification,
    String? specialization,
    String? stream,
    List<String>? goals,
    String? dateOfBirth,
    String? courseInterested,
    String? preferredLanguage,
    String? preferredMentorshipTiming,
    List<String>? availableDays,
    String? realName,
    int? yearOfStudy,
    int? graduationYear,
    bool? yearInfoPrivate,
    String? universityId,
    String? upiId,
  }) async {
    if (fail) throw Exception('network');
    savedBio = bio;
    return const UserProfile(
      id: 'a1',
      role: UserRole.aspirant,
      displayName: 'Asha',
      verificationStatus: 'DRAFT',
      isActive: true,
      createdAt: '',
    );
  }
}

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

ProfileHeader _header({
  required bool mentor,
  bool verified = false,
  String? statusLabel,
  VoidCallback? onStatusTap,
  bool noBio = false,
  bool loading = false,
}) => ProfileHeader(
  loading: loading,
  statusLabel: statusLabel,
  onStatusTap: onStatusTap,
  name: 'Asha',
  avatarUrl: null,
  isMentor: mentor,
  isVerified: verified,
  chips: const [],
  bio: noBio ? null : 'Second year, loves anatomy',
  uniqueId: 'M1126000001',
  menuDot: false,
  onMenu: () {},
  onEditAvatar: () {},
  onEdit: () {},
  secondaryLabel: mentor ? 'Share your impact' : 'Refer and earn',
  onSecondary: () {},
  stats: const [
    ProfileStat('3', 'Calls'),
    ProfileStat('4.8', 'Rating'),
    ProfileStat('12', 'Sparks'),
  ],
  onShare: () {},
);

void main() {
  group('ProfileHeader', () {
    testWidgets('shows name, bio, stats and the two main buttons (mentor)', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(child: _header(mentor: true, verified: true)),
        ),
      );
      expect(find.text('Asha'), findsOneWidget);
      expect(find.text('Second year, loves anatomy'), findsOneWidget);
      expect(find.text('Calls'), findsOneWidget);
      expect(find.text('Rating'), findsOneWidget);
      expect(find.text('Sparks'), findsOneWidget);
      expect(find.text('Share your impact'), findsOneWidget);
    });

    testWidgets('shows the aspirant button label', (tester) async {
      await tester.pumpWidget(
        _wrap(SingleChildScrollView(child: _header(mentor: false))),
      );
      expect(find.text('Refer and earn'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the photo shows a camera badge and tapping it edits', (
      tester,
    ) async {
      var edited = false;
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: ProfileHeader(
              name: 'Asha',
              avatarUrl: null,
              isMentor: false,
              isVerified: false,
              chips: const [],
              bio: 'Hi',
              uniqueId: null,
              menuDot: false,
              onMenu: () {},
              onEditAvatar: () => edited = true,
              onEdit: () {},
              secondaryLabel: 'Refer and earn',
              onSecondary: () {},
              stats: const [ProfileStat('1', 'Posts')],
              onShare: () {},
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.photo_camera_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.photo_camera_rounded));
      expect(edited, isTrue);
    });

    testWidgets('does not overflow on a narrow phone with big text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(1.6),
            ),
            child: Scaffold(
              body: SingleChildScrollView(child: _header(mentor: true)),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('empty stat', () {
    testWidgets('no rating yet: a grey star, and tapping explains why', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          Row(
            children: [
              Expanded(
                child: ProfileHeader(
                  name: 'Asha',
                  avatarUrl: null,
                  isMentor: true,
                  isVerified: false,
                  chips: const [],
                  bio: 'Hi',
                  uniqueId: null,
                  menuDot: false,
                  onMenu: () {},
                  onEditAvatar: () {},
                  onEdit: () {},
                  secondaryLabel: 'Share your impact',
                  onSecondary: () {},
                  stats: const [
                    ProfileStat('3', 'Calls'),
                    ProfileStat(
                      '',
                      'Rating',
                      emptyHint:
                          'Ratings appear after your first reviewed call.',
                    ),
                  ],
                  onShare: () {},
                ),
              ),
            ],
          ),
        ),
      );
      expect(find.byIcon(Icons.star_outline_rounded), findsOneWidget);
      expect(find.text('Rating'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.star_outline_rounded));
      await tester.pump();
      expect(
        find.text('Ratings appear after your first reviewed call.'),
        findsOneWidget,
      );
      // Let the snackbar's own timer run out before the test ends.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('verification pill', () {
    testWidgets('an unverified mentor sees their status and can tap it', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: _header(
              mentor: true,
              statusLabel: 'Pending review',
              onStatusTap: () => tapped = true,
            ),
          ),
        ),
      );
      expect(find.text('Pending review'), findsOneWidget);
      await tester.tap(find.text('Pending review'));
      expect(tapped, isTrue);
    });

    testWidgets('a verified mentor gets the tick, not the pill', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: _header(
              mentor: true,
              verified: true,
              statusLabel: 'Unverified',
            ),
          ),
        ),
      );
      expect(find.text('Unverified'), findsNothing);
      expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
    });

    testWidgets('an aspirant never sees a verification pill', (tester) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: _header(mentor: false, statusLabel: 'Unverified'),
          ),
        ),
      );
      expect(find.text('Unverified'), findsNothing);
    });
  });

  group('MoneyCard', () {
    Future<void> pumpMoney(
      WidgetTester tester,
      int balanceMinor, {
      PayoutEligibility eligibility = const PayoutEligibility(),
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletBalanceProvider.overrideWith(
              (ref) async => Wallet(id: 'w', balanceMinor: balanceMinor),
            ),
            payoutEligibilityProvider.overrideWith((ref) async => eligibility),
          ],
          child: _wrap(const MoneyCard(isMentor: true)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('mentor with nothing to withdraw: button is off, hint shown', (
      tester,
    ) async {
      await pumpMoney(tester, 0);
      expect(find.text('Earned from calls'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('student with no Uniminutes is told how to book a call', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletBalanceProvider.overrideWith(
              (ref) async => Wallet(id: 'w', balanceMinor: 0),
            ),
          ],
          child: _wrap(const MoneyCard(isMentor: false)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add some to book a call'), findsOneWidget);
    });

    testWidgets('mentor who withdrew recently sees when the next one opens', (
      tester,
    ) async {
      final next = DateTime.now().add(const Duration(days: 4));
      await pumpMoney(
        tester,
        68000,
        eligibility: PayoutEligibility(nextEligibleAt: next),
      );
      expect(
        find.text('Next withdrawal ${dayMonthLabel(next)}'),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('mentor with a withdrawal being processed is told so', (
      tester,
    ) async {
      await pumpMoney(
        tester,
        68000,
        eligibility: PayoutEligibility(
          nextEligibleAt: DateTime.now().add(const Duration(days: 4)),
          hasOpenRequest: true,
        ),
      );
      expect(find.text('Withdrawal in progress'), findsOneWidget);
      expect(find.textContaining('Next withdrawal'), findsNothing);
    });

    testWidgets('mentor with earnings: button is on', (tester) async {
      await pumpMoney(tester, 68000);
      expect(find.text('₹680'), findsOneWidget);
      expect(find.text('Earned from calls'), findsNothing);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNotNull);
    });
  });

  group('dayMonthLabel', () {
    test('says today, tomorrow, then the date', () {
      final now = DateTime.now();
      expect(dayMonthLabel(now), 'today');
      expect(dayMonthLabel(now.add(const Duration(days: 1))), 'tomorrow');
      final later = DateTime(now.year + 1, 12, 28);
      expect(dayMonthLabel(later), 'on 28 Dec');
    });
  });

  group('MoneyCard while loading', () {
    testWidgets('holds its place, then shows nothing if the wallet fails', (
      tester,
    ) async {
      final never = Completer<Wallet>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            walletBalanceProvider.overrideWith((ref) => never.future),
          ],
          child: _wrap(const MoneyCard(isMentor: true)),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('money-placeholder')), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            walletBalanceProvider.overrideWith(
              (ref) async => throw Exception('offline'),
            ),
          ],
          child: _wrap(const MoneyCard(isMentor: true)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('money-placeholder')), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });
  });

  group('PublicProfileCard', () {
    Widget card({
      bool loaded = true,
      double? rating,
      int count = 0,
      VoidCallback? onReviews,
      VoidCallback? onPreview,
    }) => _wrap(
      PublicProfileCard(
        loaded: loaded,
        rating: rating,
        reviewCount: count,
        onReviews: onReviews ?? () {},
        onPreview: onPreview ?? () {},
      ),
    );

    testWidgets('with reviews: shows the average and opens the reviews', (
      tester,
    ) async {
      var opened = false;
      await tester.pumpWidget(
        card(rating: 4.8, count: 12, onReviews: () => opened = true),
      );
      expect(find.text('4.8 \u00b7 12 reviews'), findsOneWidget);
      await tester.tap(find.text('4.8 \u00b7 12 reviews'));
      expect(opened, isTrue);
    });

    testWidgets('one review reads "1 review"', (tester) async {
      await tester.pumpWidget(card(rating: 5, count: 1));
      expect(find.text('5.0 \u00b7 1 review'), findsOneWidget);
    });

    testWidgets('no reviews yet: says so, and the preview still works', (
      tester,
    ) async {
      var reviewsTapped = false;
      var previewed = false;
      await tester.pumpWidget(
        card(
          onReviews: () => reviewsTapped = true,
          onPreview: () => previewed = true,
        ),
      );
      expect(find.text('No reviews yet'), findsOneWidget);
      await tester.tap(find.text('No reviews yet'));
      expect(reviewsTapped, isFalse);
      await tester.tap(find.text('How students see you'));
      expect(previewed, isTrue);
    });

    testWidgets('holds its place while the numbers load', (tester) async {
      await tester.pumpWidget(card(loaded: false));
      expect(
        find.byKey(const Key('public-profile-placeholder')),
        findsOneWidget,
      );
      expect(find.text('How students see you'), findsNothing);
    });
  });

  group('empty tabs', () {
    Future<void> pumpTabs(WidgetTester tester, {required bool mentor}) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            communityFeedProvider(
              FeedFilter.mine,
            ).overrideWith(() => _FakeFeed(FeedFilter.mine)),
            communityFeedProvider(
              FeedFilter.saved,
            ).overrideWith(() => _FakeFeed(FeedFilter.saved)),
            savedMentorIdsProvider.overrideWith(_NoMentorIds.new),
            savedCollegeIdsProvider.overrideWith(_NoCollegeIds.new),
          ],
          child: _wrap(
            SingleChildScrollView(child: ProfileTabs(isMentor: mentor)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('my posts: a friendly line and a button', (tester) async {
      await pumpTabs(tester, mentor: false);
      expect(find.text('No posts yet'), findsOneWidget);
      expect(find.text('Share your first post'), findsOneWidget);
    });

    testWidgets(
      'saved posts: just a line, no button; no mentor/college chips',
      (tester) async {
        await pumpTabs(tester, mentor: false);
        await tester.tap(find.text('Saved'));
        await tester.pumpAndSettle();
        expect(find.text('No saved posts yet'), findsOneWidget);
        expect(find.byType(FilledButton), findsNothing);
        // Saved mentors and colleges live behind the hearts in the other tabs.
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.textContaining('Mentors'), findsNothing);
        expect(find.textContaining('Colleges'), findsNothing);
      },
    );
  });

  group('NextStepCard', () {
    testWidgets('shows the first undone step and the progress', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          NextStepCard(
            steps: [
              const ScopeStep(label: 'Pick your stream', hint: '', done: true),
              ScopeStep(
                label: 'Save a college',
                hint: '',
                done: false,
                onTap: () => tapped = true,
              ),
              const ScopeStep(label: 'Save a mentor', hint: '', done: false),
            ],
          ),
        ),
      );
      expect(find.text('Next: Save a college'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      await tester.tap(find.text('Next: Save a college'));
      expect(tapped, isTrue);
    });

    testWidgets('shows nothing when every step is done', (tester) async {
      await tester.pumpWidget(
        _wrap(
          NextStepCard(
            steps: const [
              ScopeStep(label: 'Pick your stream', hint: '', done: true),
            ],
          ),
        ),
      );
      expect(find.textContaining('Next:'), findsNothing);
    });
  });

  group('while the profile is still loading', () {
    testWidgets('the header shows a grey bar, not "Add a bio"', (tester) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: _header(mentor: false, noBio: true, loading: true),
          ),
        ),
      );
      expect(find.byKey(const Key('bio-placeholder')), findsOneWidget);
      expect(find.text('Add a bio'), findsNothing);
    });

    testWidgets('once loaded, a person with no bio still gets "Add a bio"', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(child: _header(mentor: false, noBio: true)),
        ),
      );
      expect(find.byKey(const Key('bio-placeholder')), findsNothing);
      expect(find.text('Add a bio'), findsOneWidget);
    });

    testWidgets('the Next card shows a grey card, not a step', (tester) async {
      await tester.pumpWidget(
        _wrap(
          NextStepCard(
            loading: true,
            steps: const [
              ScopeStep(label: 'Pick your stream', hint: '', done: false),
            ],
          ),
        ),
      );
      expect(find.byKey(const Key('next-step-placeholder')), findsOneWidget);
      expect(find.textContaining('Next:'), findsNothing);
    });
  });

  group('NextStepCard ring and reason', () {
    testWidgets('shows a progress ring and the reason under the step', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          NextStepCard(
            steps: const [
              ScopeStep(label: 'Pick your stream', hint: '', done: true),
              ScopeStep(
                label: 'Save a college',
                hint: 'Tap the heart on a college you like.',
                done: false,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('next-step-ring')), findsOneWidget);
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('Tap the heart on a college you like.'), findsOneWidget);
    });
  });

  group('tappable numbers', () {
    testWidgets('a number with a shortcut runs it when tapped', (tester) async {
      var opened = '';
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: ProfileHeader(
              name: 'Asha',
              avatarUrl: null,
              isMentor: false,
              isVerified: false,
              chips: const [],
              bio: 'Hi',
              uniqueId: null,
              menuDot: false,
              onMenu: () {},
              onEditAvatar: () {},
              onEdit: () {},
              secondaryLabel: 'Refer and earn',
              onSecondary: () {},
              onShare: () {},
              stats: [
                ProfileStat('2', 'Posts', onTap: () => opened = 'posts'),
                ProfileStat('9', 'Saved', onTap: () => opened = 'saved'),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Saved'));
      expect(opened, 'saved');
      await tester.tap(find.text('Posts'));
      expect(opened, 'posts');
    });

    testWidgets('tapping the bio opens the quick editor, not Edit profile', (
      tester,
    ) async {
      var fullEdit = false;
      var quick = false;
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: ProfileHeader(
              name: 'Asha',
              avatarUrl: null,
              isMentor: false,
              isVerified: false,
              chips: const [],
              bio: 'Second year',
              uniqueId: null,
              menuDot: false,
              onMenu: () {},
              onEditAvatar: () {},
              onEdit: () => fullEdit = true,
              onEditBio: () => quick = true,
              secondaryLabel: 'Refer and earn',
              onSecondary: () {},
              onShare: () {},
              stats: const [],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Second year'));
      expect(quick, isTrue);
      expect(fullEdit, isFalse);
    });
  });

  group('chips', () {
    testWidgets('a very long chip is cut with dots, never overflows', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: ProfileHeader(
              name: 'Asha',
              avatarUrl: null,
              isMentor: true,
              isVerified: true,
              chips: const [
                ProfileChip(
                  'Medical \u00b7 MD \u00b7 Obstetrics and Gynaecology with a very long extra name',
                  Color(0xFFEEEDFE),
                  Color(0xFF3C3489),
                ),
                ProfileChip(
                  'Target: MBBS',
                  Color(0xFFE6F1FB),
                  Color(0xFF0C447C),
                  Icons.flag_outlined,
                ),
              ],
              bio: 'Hi',
              uniqueId: null,
              menuDot: false,
              onMenu: () {},
              onEditAvatar: () {},
              onEdit: () {},
              secondaryLabel: 'Share your impact',
              onSecondary: () {},
              onShare: () {},
              stats: const [],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Target: MBBS'), findsOneWidget);
    });
  });

  group('quick bio editor', () {
    Future<_FakeUsersApi> openSheet(
      WidgetTester tester, {
      bool fail = false,
    }) async {
      final api = _FakeUsersApi(fail: fail);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [usersApiProvider.overrideWithValue(api)],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showBioSheet(context, current: 'Old bio'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('starts with the current bio and saves the new one', (
      tester,
    ) async {
      final api = await openSheet(tester);
      expect(find.text('Old bio'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('bio-field')),
        '  Loves anatomy  ',
      );
      await tester.tap(find.byKey(const ValueKey('bio-save')));
      await tester.pumpAndSettle();
      expect(api.savedBio, 'Loves anatomy');
      // The sheet closes after a save.
      expect(find.byKey(const ValueKey('bio-field')), findsNothing);
    });

    testWidgets('a failed save keeps the sheet open and says so', (
      tester,
    ) async {
      await openSheet(tester, fail: true);
      await tester.tap(find.byKey(const ValueKey('bio-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('bio-field')), findsOneWidget);
      expect(
        find.text('Could not save your bio. Please try again.'),
        findsOneWidget,
      );
    });
  });

  group('pinned tab bar and loading tiles', () {
    testWidgets('loading posts show grey tiles, not a spinner', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            communityFeedProvider(
              FeedFilter.mine,
            ).overrideWith(() => _LoadingFeed(FeedFilter.mine)),
            communityFeedProvider(
              FeedFilter.saved,
            ).overrideWith(() => _FakeFeed(FeedFilter.saved)),
            savedMentorIdsProvider.overrideWith(_NoMentorIds.new),
            savedCollegeIdsProvider.overrideWith(_NoCollegeIds.new),
          ],
          child: _wrap(
            SingleChildScrollView(child: ProfileTabs(isMentor: false)),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('post-grid-placeholder')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('the tab bar stays at the top while the page scrolls', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            communityFeedProvider(
              FeedFilter.mine,
            ).overrideWith(() => _FakeFeed(FeedFilter.mine)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(child: SizedBox(height: 600)),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: ProfileTabsBarDelegate(
                      extent: 57,
                      child: ProfileTabsBar(tab: 0, onChanged: (_) {}),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 2000)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(find.byKey(const ValueKey('pinned-tabs')));
      expect(top.dy, lessThan(2));
      expect(find.textContaining('My posts'), findsOneWidget);
    });
  });
}
