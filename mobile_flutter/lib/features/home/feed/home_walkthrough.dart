import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart';
import '../../calls/call_overlay.dart' show CallOverlayController;
import 'coach_targets.dart';

/// Where the phone remembers that this person has seen the tour. One key per
/// user, so two people sharing a phone each see it once.
String homeWalkthroughKey(String userId) => 'home_walkthrough_seen_$userId';

/// An invisible widget on Home that, the first time a person lands there,
/// starts the guided tour, and never again.
///
/// It is marked as seen the moment it starts, so tapping Skip, closing the app
/// or finishing all count: it is shown once, ever. It waits for a free moment
/// (never over a call, a popup or a page the user has opened), which also lets
/// the Refer and earn prompt, which has the same rule, come after it.
class HomeWalkthroughHost extends ConsumerStatefulWidget {
  const HomeWalkthroughHost({
    super.key,
    this.delay = const Duration(milliseconds: 1500),
    this.targetWait = const Duration(seconds: 3),
  });

  /// How long after Home appears before it may start. Short in tests.
  final Duration delay;

  /// How long a step waits for its button to show up (a post, say, that is
  /// still loading) before that step is skipped. Short in tests.
  final Duration targetWait;

  @override
  ConsumerState<HomeWalkthroughHost> createState() =>
      _HomeWalkthroughHostState();
}

class _HomeWalkthroughHostState extends ConsumerState<HomeWalkthroughHost> {
  Timer? _timer;
  bool _busy = false;
  bool _done = false;
  bool? _seen;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _tryShow);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _retry() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), _tryShow);
  }

  Future<void> _tryShow() async {
    if (_done || _busy || !mounted) return;
    final id = ref.read(authControllerProvider).user?.id;
    if (id == null) return _retry();
    _busy = true;
    try {
      final storage = ref.read(secureStorageProvider);
      final key = homeWalkthroughKey(id);
      if (_seen == null) {
        try {
          _seen = await storage.read(key: key) == '1';
        } catch (_) {
          // Storage unavailable: better to skip it than to show it every time.
          _seen = true;
        }
      }
      if (!mounted) return;
      if (_seen == true) {
        _done = true;
        return;
      }
      // Wait for a free moment: not over a call, a dialog or a pushed page.
      if (CallOverlayController.instance.isActive || !_homeIsIdle(context)) {
        return _retry();
      }
      _done = true;
      // Remember it before showing, so it really is only once.
      await storage.write(key: key, value: '1').catchError((_) {});
      if (!mounted) return;
      startHomeTour(context, targetWait: widget.targetWait);
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// True when Home is the screen the person is looking at: nothing has been
/// pushed over it (a page, a menu, a sheet or a dialog).
bool _homeIsIdle(BuildContext home) {
  if (!home.mounted) return false;
  final route = ModalRoute.of(home);
  if (route != null && !route.isCurrent) return false;
  return !Navigator.of(home, rootNavigator: true).canPop();
}

/// One stop on the tour: a real button on Home, and what to do with it.
class _TourStep {
  const _TourStep(this.target, this.title, this.body, {this.scrollTo = false});

  final GlobalKey target;
  final String title;
  final String body;

  /// Scroll the feed so the button is on screen before pointing at it.
  final bool scrollTo;
}

List<_TourStep> _tourSteps() => [
  _TourStep(
    CoachTargets.pen,
    'Write a post',
    'Tap the pen to share an Insight, a Question, a Tip or a Poll.',
  ),
  _TourStep(
    CoachTargets.story,
    'Add a story',
    'Tap your circle to share a campus moment. It lasts 24 hours.',
  ),
  _TourStep(
    CoachTargets.react,
    'React to a post',
    'Tap to like it. Press and hold to pick from 8 reactions.',
    scrollTo: true,
  ),
  _TourStep(
    CoachTargets.comment,
    'Join the conversation',
    'Tap the bubble to comment, or to answer a question.',
    scrollTo: true,
  ),
];

/// Starts the guided tour over Home: the screen goes dim, one real button is
/// lit up with an arrow and what to do, and the person actually taps it. When
/// what they opened is closed again, the next button is lit.
///
/// Also what a "Show me around again" entry would call.
void startHomeTour(
  BuildContext home, {
  Duration targetWait = const Duration(seconds: 3),
}) {
  final overlay = Overlay.maybeOf(home, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TourOverlay(
      home: home,
      steps: _tourSteps(),
      targetWait: targetWait,
      onDone: ({required bool finished}) {
        entry.remove();
        if (finished && home.mounted) {
          ScaffoldMessenger.maybeOf(home)?.showSnackBar(
            const SnackBar(content: Text("You're all set. Enjoy Uniscope!")),
          );
        }
      },
    ),
  );
  overlay.insert(entry);
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({
    required this.home,
    required this.steps,
    required this.targetWait,
    required this.onDone,
  });

  final BuildContext home;
  final List<_TourStep> steps;
  final Duration targetWait;
  final void Function({required bool finished}) onDone;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();
  Timer? _measure;
  int _index = 0;
  Rect? _hole;
  bool _hidden = true;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _goTo(0);
  }

  @override
  void dispose() {
    _closed = true;
    _measure?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _finish({required bool finished}) {
    if (_closed) return;
    _closed = true;
    _measure?.cancel();
    widget.onDone(finished: finished);
  }

  /// Waits (up to [targetWait]) for a step's button to exist.
  Future<bool> _waitForTarget(GlobalKey key) async {
    const tick = Duration(milliseconds: 150);
    var waited = Duration.zero;
    while (true) {
      final box = key.currentContext?.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) return true;
      if (_closed || waited >= widget.targetWait) return false;
      await Future<void>.delayed(tick);
      waited += tick;
    }
  }

  Future<void> _goTo(int start) async {
    var i = start;
    // A step whose button isn't there (no posts yet, a story already added)
    // is skipped, not left hanging.
    while (i < widget.steps.length &&
        !await _waitForTarget(widget.steps[i].target)) {
      if (_closed) return;
      i++;
    }
    if (_closed) return;
    if (i >= widget.steps.length) return _finish(finished: start > 0);
    final step = widget.steps[i];
    final ctx = step.target.currentContext;
    if (step.scrollTo && ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
    if (_closed || !mounted) return;
    setState(() {
      _index = i;
      _hole = _measureHole(step);
      _hidden = false;
    });
    _measure?.cancel();
    // The feed can shift while it loads; keep the spotlight on the button.
    _measure = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || _hidden) return;
      final hole = _measureHole(widget.steps[_index]);
      if (hole != null && hole != _hole) setState(() => _hole = hole);
    });
  }

  Rect? _measureHole(_TourStep step) {
    final box = step.target.currentContext?.findRenderObject();
    final me = context.findRenderObject();
    if (box is! RenderBox || !box.attached || me is! RenderBox) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: me);
    return (topLeft & box.size).inflate(6);
  }

  /// The person tapped the lit button (and the button itself got the tap too).
  /// Step aside while what it opened is on screen, then light the next one.
  Future<void> _onTappedTarget() async {
    if (_hidden || _closed) return;
    _measure?.cancel();
    setState(() => _hidden = true);
    // Give a menu or page time to open (or a reaction time to register).
    await Future<void>.delayed(const Duration(milliseconds: 700));
    while (!_closed && widget.home.mounted && !_homeIsIdle(widget.home)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (_closed) return;
    if (!widget.home.mounted) return _finish(finished: false);
    if (_index + 1 >= widget.steps.length) return _finish(finished: true);
    await _goTo(_index + 1);
  }

  @override
  Widget build(BuildContext context) {
    final hole = _hole;
    if (_hidden || hole == null) return const SizedBox.shrink();
    final step = widget.steps[_index];
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final radius = math.min(hole.shortestSide / 2, 20.0);
        // Tapping anywhere dark does nothing: the person is meant to try the
        // lit button. Four blocks around the hole, so the hole stays open and
        // the tap goes through to the real button underneath.
        Widget block(Rect r) => Positioned.fromRect(
          rect: r,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            child: SizedBox.expand(),
          ),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) => CustomPaint(
                    painter: _ScrimPainter(hole, radius, _pulse.value),
                  ),
                ),
              ),
            ),
            block(Rect.fromLTRB(0, 0, size.width, hole.top)),
            block(Rect.fromLTRB(0, hole.bottom, size.width, size.height)),
            block(Rect.fromLTRB(0, hole.top, hole.left, hole.bottom)),
            block(Rect.fromLTRB(hole.right, hole.top, size.width, hole.bottom)),
            // Sees the tap on the lit button without taking it from the button.
            Positioned.fromRect(
              rect: hole,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerUp: (_) => _onTappedTarget(),
                child: const SizedBox.expand(),
              ),
            ),
            _TourCard(
              hole: hole,
              screen: size,
              title: step.title,
              body: step.body,
              step: _index,
              total: widget.steps.length,
              onSkip: () => _finish(finished: false),
            ),
          ],
        );
      },
    );
  }
}

/// The dim layer with a rounded window cut out of it, and a soft ring that
/// pulses around the window to draw the eye.
class _ScrimPainter extends CustomPainter {
  _ScrimPainter(this.hole, this.radius, this.t);

  final Rect hole;
  final double radius;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final window = RRect.fromRectAndRadius(hole, Radius.circular(radius));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(window);
    canvas.drawPath(path, Paint()..color = const Color(0xB8101820));
    final ring = window.inflate(2 + 10 * t);
    canvas.drawRRect(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: 0.85 * (1 - t)),
    );
    canvas.drawRRect(
      window,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) =>
      old.hole != hole || old.radius != radius || old.t != t;
}

/// The instruction card with an arrow pointing at the lit button. It sits
/// below the button, or above it when the button is low on the screen.
class _TourCard extends StatelessWidget {
  const _TourCard({
    required this.hole,
    required this.screen,
    required this.title,
    required this.body,
    required this.step,
    required this.total,
    required this.onSkip,
  });

  final Rect hole;
  final Size screen;
  final String title;
  final String body;
  final int step;
  final int total;
  final VoidCallback onSkip;

  static const _side = 16.0;
  static const _arrowW = 22.0;
  static const _arrowH = 11.0;

  @override
  Widget build(BuildContext context) {
    final below = hole.center.dy < screen.height * 0.55;
    final arrowLeft = (hole.center.dx - _side - _arrowW / 2).clamp(
      14.0,
      screen.width - 2 * _side - _arrowW - 14,
    );
    final arrow = Padding(
      padding: EdgeInsets.only(left: arrowLeft),
      child: CustomPaint(
        size: const Size(_arrowW, _arrowH),
        painter: _ArrowPainter(pointsUp: below),
      ),
    );
    final card = Material(
      color: Colors.white,
      elevation: 6,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                for (var i = 0; i < total; i++)
                  Container(
                    margin: const EdgeInsets.only(right: 5),
                    width: i == step ? 16 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == step ? AppColors.primary : AppColors.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                const Spacer(),
                TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: AppColors.textSecondary,
                  ),
                  child: const Text('Skip tour'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: [
                      Icon(
                        Icons.touch_app_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Try it: tap the lit button',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Positioned(
      left: _side,
      right: _side,
      top: below ? hole.bottom + 6 : null,
      bottom: below ? null : screen.height - hole.top + 6,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: below ? [arrow, card] : [card, arrow],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter({required this.pointsUp});

  final bool pointsUp;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (pointsUp) {
      path
        ..moveTo(0, size.height)
        ..lineTo(size.width / 2, 0)
        ..lineTo(size.width, size.height);
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width / 2, size.height)
        ..lineTo(size.width, 0);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.pointsUp != pointsUp;
}
