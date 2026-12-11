import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uniscope_mobile/core/theme/app_theme.dart';
import 'package:uniscope_mobile/features/home/feed/compose_fab.dart';
import 'package:uniscope_mobile/features/home/feed/home_header.dart';
import 'package:uniscope_mobile/features/notifications/notifications_screen.dart'
    show unreadCountProvider;
import 'package:uniscope_mobile/widgets/app_widgets.dart';

void main() {
  testWidgets('Home header: plain pen and bell of the same size', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [unreadCountProvider.overrideWith((ref) async => 0)],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: HomeTopBar()),
        ),
      ),
    );

    // The pen is a bare icon now: no circle behind it, and a tap area of at
    // least 44px.
    final pen = find.byType(CreatePostButton);
    expect(
      find.descendant(of: pen, matching: find.byType(DecoratedBox)),
      findsNothing,
    );
    expect(t.getSize(pen).width, greaterThanOrEqualTo(44));
    expect(t.getSize(pen).height, greaterThanOrEqualTo(44));

    // Pen and bell icons are drawn at the same size.
    expect(
      t.getSize(find.byIcon(Icons.edit_outlined)),
      const Size.square(kHomeHeaderIconSize),
    );
    expect(
      t.getSize(find.byIcon(Icons.notifications_outlined)),
      const Size.square(kHomeHeaderIconSize),
    );

    // The mentor's Calls switch is not in the Home header any more.
    expect(find.byType(MentorCallsToggleChip), findsNothing);
  });
}
