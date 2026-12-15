import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:uniscope_mobile/core/network/sessions_api.dart';
import 'package:uniscope_mobile/core/network/users_api.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/notifications/notifications_screen.dart'
    show unreadCountProvider;
import 'package:uniscope_mobile/features/sessions/chat_party_header.dart';
import 'package:uniscope_mobile/features/sessions/official_new_message_screen.dart';
import 'package:uniscope_mobile/features/sessions/session_list_screen.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';

class _FakeAuth extends AuthController {
  _FakeAuth(this._user);
  final AuthUser _user;

  @override
  AuthState build() => AuthState(user: _user);
}

Session _chat({
  required String aspirantId,
  required String mentorId,
  required String aspirantName,
  required String mentorName,
  bool mentorIsOfficial = false,
}) => Session.fromJson({
  'id': 's-$aspirantId-$mentorId',
  'aspirantId': aspirantId,
  'mentorId': mentorId,
  'aspirantName': aspirantName,
  'mentorName': mentorName,
  'type': 'CHAT',
  'status': 'ACCEPTED',
  'ratePerMinuteMinor': 0,
  'requestedAt': DateTime.now().toIso8601String(),
  // Would normally turn the call icon green; the official chat must hide it.
  'mentorIsAvailable': true,
  'mentorIsOfficial': mentorIsOfficial,
});

/// A fake API: no network, remembers who the official account opened.
class _FakeSessionsApi extends SessionsApi {
  _FakeSessionsApi() : super(Dio());

  final searches = <String>[];
  final opened = <String>[];

  @override
  Future<List<OfficialUser>> searchUsersAsOfficial(String query) async {
    searches.add(query);
    return const [
      OfficialUser(
        id: 'u1',
        displayName: 'Anna Student',
        uniqueId: 'A44260000001',
        role: 'ASPIRANT',
      ),
      OfficialUser(
        id: 'u2',
        displayName: 'Dr. Anil',
        uniqueId: 'M11260000002',
        role: 'MENTOR',
      ),
    ];
  }

  @override
  Future<Session> startChatWithStudent(String aspirantId) async {
    opened.add(aspirantId);
    return _chat(
      aspirantId: aspirantId,
      mentorId: 'official',
      aspirantName: 'Anna Student',
      mentorName: 'Uniscope',
      mentorIsOfficial: true,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final l = FontLoader('Manrope');
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
      l.addFont(rootBundle.load('assets/fonts/Manrope-$w.ttf'));
    }
    await l.load();
  });

  List<Override> sessionsScreenOverrides(
    AuthUser me,
    List<Session> sessions,
  ) => [
    authControllerProvider.overrideWith(() => _FakeAuth(me)),
    sessionsListProvider.overrideWith((ref) async => sessions),
    unreadCountProvider.overrideWith((ref) async => 0),
    // Never resolves: the mentor calls switch simply stays hidden.
    myProfileProvider.overrideWith((ref) => Completer<UserProfile>().future),
  ];

  testWidgets('a student sees the Uniscope chat with no call icon', (t) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      ProviderScope(
        overrides: sessionsScreenOverrides(
          const AuthUser(id: 'stu', role: UserRole.aspirant, displayName: 'Me'),
          [
            _chat(
              aspirantId: 'stu',
              mentorId: 'official',
              aspirantName: 'Me',
              mentorName: 'Uniscope',
              mentorIsOfficial: true,
            ),
            _chat(
              aspirantId: 'stu',
              mentorId: 'men',
              aspirantName: 'Me',
              mentorName: 'Dr. Meera',
            ),
          ],
        ),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SessionListScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text('Uniscope'), findsOneWidget);
    expect(find.text('Dr. Meera'), findsOneWidget);
    // Only the ordinary mentor's row has a call icon; Uniscope's is chat only.
    expect(find.byIcon(Icons.call_outlined), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsNWidgets(2));
    // Only the Uniscope row carries the official badge, not the mentor's.
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);
  });

  testWidgets('the official account lists its chats and can start a new one', (
    t,
  ) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(
      ProviderScope(
        overrides: sessionsScreenOverrides(
          const AuthUser(
            id: 'official',
            role: UserRole.aspirant,
            displayName: 'Uniscope',
            isOfficial: true,
          ),
          [
            _chat(
              aspirantId: 'stu',
              mentorId: 'official',
              aspirantName: 'Asha Student',
              mentorName: 'Uniscope',
              mentorIsOfficial: true,
            ),
          ],
        ),
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const SessionListScreen(),
        ),
      ),
    );
    await t.pumpAndSettle();

    // The student it messaged, listed once; its own name is not a "student".
    expect(find.text('Asha Student'), findsOneWidget);
    expect(find.text('Uniscope'), findsNothing);
    // New message is there; no call icon and no help entry for this account.
    expect(find.byTooltip('New message'), findsOneWidget);
    expect(find.byIcon(Icons.call_outlined), findsNothing);
    expect(find.textContaining('Need help'), findsNothing);
    // The badge marks the official account to others, not on its own list.
    expect(find.byIcon(Icons.verified_rounded), findsNothing);
  });

  testWidgets('the chat header shows the official badge only when asked', (
    t,
  ) async {
    Widget header({required bool official}) => MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        appBar: AppBar(
          title: ChatPartyHeader(name: 'Uniscope', isOfficial: official),
        ),
      ),
    );

    await t.pumpWidget(header(official: true));
    expect(find.text('Uniscope'), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsOneWidget);

    await t.pumpWidget(header(official: false));
    expect(find.text('Uniscope'), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsNothing);
  });

  testWidgets('New message searches by name or ID and opens the chat', (
    t,
  ) async {
    final api = _FakeSessionsApi();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => context.push('/official/new-message'),
              child: const Text('open search'),
            ),
          ),
        ),
        GoRoute(
          path: '/official/new-message',
          builder: (_, __) => const OfficialNewMessageScreen(),
        ),
        GoRoute(
          path: '/chats/room',
          builder: (_, state) {
            final extra = state.extra as Map<String, dynamic>;
            return Scaffold(body: Text('chat room ${extra['sessionId']}'));
          },
        ),
      ],
    );

    await t.pumpWidget(
      ProviderScope(
        overrides: [sessionsApiProvider.overrideWithValue(api)],
        child: MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
      ),
    );
    await t.tap(find.text('open search'));
    await t.pumpAndSettle();

    // Under two letters: no search yet, just the prompt.
    await t.enterText(find.byType(TextField), 'a');
    await t.pump(const Duration(milliseconds: 500));
    expect(api.searches, isEmpty);
    expect(find.text('Message a student or mentor'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'an');
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(api.searches, ['an']);
    expect(find.text('Anna Student'), findsOneWidget);
    expect(find.text('Student · A44260000001'), findsOneWidget);
    expect(find.text('Mentor · M11260000002'), findsOneWidget);

    await t.tap(find.text('Anna Student'));
    await t.pumpAndSettle();

    expect(api.opened, ['u1']);
    expect(find.text('chat room s-u1-official'), findsOneWidget);
  });
}
