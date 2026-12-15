import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/network/chat_api.dart';
import 'package:uniscope_mobile/features/home/feed/scope_post.dart';
import 'package:uniscope_mobile/features/home/feed/story_reply.dart';
import 'package:uniscope_mobile/state/auth_controller.dart';
import 'package:uniscope_mobile/features/home/feed/story_reply_card.dart';

void main() {
  group('who can reply to a story', () {
    bool can(
      UserRole viewer, {
      bool official = false,
      bool mine = false,
      bool authorIsMentor = true,
      bool shares = false,
    }) => canReplyToStory(
      viewerRole: viewer,
      viewerIsOfficial: official,
      storyIsMine: mine,
      authorIsMentor: authorIsMentor,
      sharesSessionWithAuthor: shares,
    );

    test('a student can reply to any mentor', () {
      expect(can(UserRole.aspirant), isTrue);
    });

    test('a mentor can reply to another mentor, intro slide included', () {
      expect(can(UserRole.mentor), isTrue);
    });

    test('a mentor can reply to a student only after a shared session', () {
      expect(can(UserRole.mentor, authorIsMentor: false), isFalse);
      expect(can(UserRole.mentor, authorIsMentor: false, shares: true), isTrue);
    });

    test('never your own story, and never from the official account', () {
      expect(can(UserRole.mentor, mine: true), isFalse);
      expect(can(UserRole.mentor, official: true), isFalse);
      expect(can(UserRole.aspirant, official: true), isFalse);
    });

    test('a student viewing a student has no chat to send to', () {
      expect(can(UserRole.aspirant, authorIsMentor: false), isFalse);
    });
  });

  group('ChatMessage story fields', () {
    Map<String, dynamic> json({Object? story, String? reaction}) => {
      'id': 'm1',
      'channelId': 'c1',
      'senderId': 'u1',
      'text': 'Nice',
      'createdAt': '2026-12-11T10:00:00.000Z',
      'story': story,
      'storyReaction': reaction,
    };

    test('a plain message has no story', () {
      final m = ChatMessage.fromJson(json());
      expect(m.story, isNull);
      expect(m.storyReaction, isNull);
    });

    test('reads a live story and a reaction', () {
      final m = ChatMessage.fromJson(
        json(
          story: {
            'postId': 'p1',
            'available': true,
            'text': 'A day on campus',
            'theme': 3,
          },
          reaction: 'LOVED',
        ),
      );
      expect(m.story!.postId, 'p1');
      expect(m.story!.available, isTrue);
      expect(m.story!.text, 'A day on campus');
      expect(m.storyReaction, 'LOVED');
    });

    test('reads an expired story', () {
      final m = ChatMessage.fromJson(
        json(
          story: {
            'postId': 'p1',
            'available': false,
            'text': null,
            'theme': null,
          },
        ),
      );
      expect(m.story!.available, isFalse);
      expect(m.story!.text, isNull);
    });
  });

  group('StoryReplyCard', () {
    Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );

    testWidgets('shows the story text and who replied', (tester) async {
      await tester.pumpWidget(
        host(
          const StoryReplyCard(
            story: StoryReplyRef(
              postId: 'p1',
              available: true,
              text: 'Hostel life is *great*',
              theme: 4,
            ),
            isMine: false,
          ),
        ),
      );
      expect(find.text('Replied to your story'), findsOneWidget);
      // the highlight stars are not shown
      expect(find.text('Hostel life is great'), findsOneWidget);
    });

    testWidgets('says so when the story is gone', (tester) async {
      await tester.pumpWidget(
        host(
          const StoryReplyCard(
            story: StoryReplyRef(postId: 'p1', available: false),
            isMine: true,
          ),
        ),
      );
      expect(find.text('You replied to their story'), findsOneWidget);
      expect(find.text('Story unavailable'), findsOneWidget);
    });

    testWidgets('a reaction reads as reacted', (tester) async {
      await tester.pumpWidget(
        host(
          const StoryReplyCard(
            story: StoryReplyRef(postId: 'p1', available: false),
            isMine: false,
            reaction: Reaction.loved,
          ),
        ),
      );
      expect(find.text('Reacted to your story'), findsOneWidget);
    });
  });

  group('the chat text of a story reply', () {
    test('keeps the text when the story travels with the message', () {
      expect(
        storyMessageText('Backed', hasPost: true, isReaction: true),
        'Backed',
      );
    });

    test('says a reaction is about a story when there is no story attached', () {
      expect(
        storyMessageText('Backed', hasPost: false, isReaction: true),
        'Reacted to a story: Backed',
      );
    });

    test('says a reply is about a story when there is no story attached', () {
      expect(
        storyMessageText('Nice one', hasPost: false, isReaction: false),
        'Replied to a story: Nice one',
      );
    });
  });
}
