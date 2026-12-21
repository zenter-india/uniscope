import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/features/profile/profile_page_parts.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

ProfileHeader _header({required bool mentor, bool verified = false}) =>
    ProfileHeader(
      name: 'Asha',
      avatarUrl: null,
      isMentor: mentor,
      isVerified: verified,
      chips: const [],
      bio: 'Second year, loves anatomy',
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
}
