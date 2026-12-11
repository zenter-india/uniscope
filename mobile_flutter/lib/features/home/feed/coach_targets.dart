import 'package:flutter/widgets.dart';

/// The real buttons on Home that the first-time tour points at. Each widget
/// wears one of these keys so the tour can find where it is on screen and
/// light it up. Only one of each exists on Home at a time (the react and
/// comment keys are given to the first post only).
class CoachTargets {
  CoachTargets._();

  /// The pen at the top left that starts a post.
  static final pen = GlobalKey(debugLabel: 'coach-pen');

  /// The "Your story" circle with the + on it.
  static final story = GlobalKey(debugLabel: 'coach-story');

  /// The reaction button under the first post.
  static final react = GlobalKey(debugLabel: 'coach-react');

  /// The comment bubble under the first post.
  static final comment = GlobalKey(debugLabel: 'coach-comment');

  static final _tabs = <String, GlobalKey>{};

  /// A button in the bottom bar, by its label ("Discover", "Wallet", ...).
  static GlobalKey tab(String label) =>
      _tabs.putIfAbsent(label, () => GlobalKey(debugLabel: 'coach-tab-$label'));
}
