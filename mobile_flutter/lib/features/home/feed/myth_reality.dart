import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/network/referrals_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../state/auth_controller.dart' show secureStorageProvider;
import '../../../widgets/app_widgets.dart' show showAppSnackBar;
import 'scope_post_card.dart' show LensPainter;

/// One statement for "Myth or Reality?": what is claimed, the answer, and a
/// short honest reason shown after the guess.
class MythStatement {
  const MythStatement(this.text, this.isMyth, this.why);
  final String text;
  final bool isMyth;
  final String why;
}

/// A new one each day, in this order. Add new ones at the END: reordering
/// changes which statement falls on which day.
const kMythStatements = <MythStatement>[
  MythStatement(
    'A government college means a boring campus life.',
    true,
    'Campus life comes from the students, clubs and fests, not from who runs the college. Ask a senior what a normal week is like.',
  ),
  MythStatement(
    'The college with the best rank is the best one for you.',
    true,
    'A rank tells you about marks, not about teachers, hostel or how happy you will be. Visit, ask seniors, then decide.',
  ),
  MythStatement(
    'Seniors tell you more than a brochure does.',
    false,
    'Brochures show the best photos. Seniors tell you about the hostel, the faculty and the workload.',
  ),
  MythStatement(
    'Hostel food is bad everywhere.',
    true,
    'It differs a lot from one mess to the next. Ask a senior from that exact hostel.',
  ),
  MythStatement(
    'You should start thinking about internships only in the final year.',
    true,
    'Skills and projects take time to build. Students who start earlier have much more to show.',
  ),
  MythStatement(
    'You must decide your whole career at 17.',
    true,
    'Most people change direction at least once. Pick a good start, not a final answer.',
  ),
  MythStatement(
    'Visiting a campus before you choose is worth the trip.',
    false,
    'Ten minutes in the hostel and canteen can tell you more than ten pages of reading.',
  ),
  MythStatement(
    'Everyone else understands the lectures better than you.',
    true,
    'Most students feel lost in the first weeks. Very few say it out loud.',
  ),
  MythStatement(
    'Group study is a waste of time.',
    true,
    'Explaining a topic to a friend is one of the best ways to check that you really understood it.',
  ),
  MythStatement(
    'One bad exam ruins the whole year.',
    true,
    'Almost every student has a bad paper. What counts is what you change after it.',
  ),
  MythStatement(
    'Reading reviews from several students gives a truer picture than reading one.',
    false,
    'One person can have a great or terrible time by chance. Many voices show the pattern.',
  ),
  MythStatement(
    'You need to give up sleep to keep up in college.',
    true,
    'Tired minds forget faster. Regular sleep helps memory and keeps you sharp on exam day.',
  ),
  MythStatement(
    'The fees are the only cost to plan for.',
    true,
    'Hostel, books, travel and food add up. Ask seniors for the real monthly cost.',
  ),
  MythStatement(
    'Your seniors were once as confused as you are now.',
    false,
    'Nearly all of them were. That is why they are usually happy to help.',
  ),
  MythStatement(
    'A top student must study all day.',
    true,
    'Good students also sleep, play and take breaks. A steady routine beats all-night cramming.',
  ),
  MythStatement(
    'Choosing the same course as your friends is a good enough reason.',
    true,
    'Friends change and so do interests. Choose for what you want to study every day.',
  ),
  MythStatement(
    'Asking a doubt in class makes you look weak.',
    true,
    'The best students ask early. Chances are someone else had the same doubt.',
  ),
  MythStatement(
    'Reading the syllabus before you join helps you feel ready.',
    false,
    'You will know what is coming and which subjects to give extra time.',
  ),
  MythStatement(
    'Skills like writing or coding are only for engineering students.',
    true,
    'Students of every stream use them, for projects, research and jobs.',
  ),
  MythStatement(
    'A private college always teaches better than a government one.',
    true,
    'Teaching quality depends on the faculty and the batch. Compare the two, not the label.',
  ),
  MythStatement(
    'Teachers notice the students who ask questions.',
    false,
    'Curious students are remembered, and that helps when you need guidance or a reference later.',
  ),
  MythStatement(
    'Living in a hostel leaves no time to study.',
    true,
    'Hostels have study groups and seniors close by. Time depends on your routine.',
  ),
  MythStatement(
    'Talking to a mentor can show you things a website cannot.',
    false,
    'A real person can tell you what a normal day, a bad week and a good teacher look like.',
  ),
  MythStatement(
    'You have to be a topper to enjoy college.',
    true,
    'Most of what people love about college is friends, clubs and growing up, not marks.',
  ),
];

/// Today's number, counted in Indian time so a new statement comes at
/// midnight in India.
int mythDayNumber([DateTime? now]) {
  final ist = (now ?? DateTime.now()).toUtc().add(
    const Duration(hours: 5, minutes: 30),
  );
  return ist.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

MythStatement mythForDay(int day) =>
    kMythStatements[day % kMythStatements.length];

/// Days in a row (ending today, or yesterday if today is not played yet) on
/// which the person made a guess.
int mythStreak(Map<int, bool> answers, int today) {
  var day = answers.containsKey(today) ? today : today - 1;
  var n = 0;
  while (answers.containsKey(day)) {
    n++;
    day--;
  }
  return n;
}

/// Where the guesses are kept on the phone.
abstract class MythStore {
  Future<Map<int, bool>> load();
  Future<void> save(Map<int, bool> answers);
}

class _SecureMythStore implements MythStore {
  _SecureMythStore(this._ref);
  final Ref _ref;
  static const _key = 'myth_reality_v1';

  @override
  Future<Map<int, bool>> load() async {
    try {
      final raw = await _ref.read(secureStorageProvider).read(key: _key);
      if (raw == null || raw.isEmpty) return {};
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return {for (final e in json.entries) int.parse(e.key): e.value == 1};
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> save(Map<int, bool> answers) async {
    try {
      // Only the last 60 days are worth keeping.
      final keep = answers.keys.toList()..sort();
      final recent = keep.length > 60 ? keep.sublist(keep.length - 60) : keep;
      await _ref
          .read(secureStorageProvider)
          .write(
            key: _key,
            value: jsonEncode({
              for (final d in recent) '$d': answers[d]! ? 1 : 0,
            }),
          );
    } catch (_) {
      // Not being able to save only loses the streak.
    }
  }
}

final mythStoreProvider = Provider<MythStore>((ref) => _SecureMythStore(ref));

/// What the person guessed on each day (true = they said Myth).
class MythAnswersNotifier extends AsyncNotifier<Map<int, bool>> {
  @override
  Future<Map<int, bool>> build() => ref.read(mythStoreProvider).load();

  Future<void> guess(int day, {required bool saidMyth}) async {
    final next = {...(state.asData?.value ?? const <int, bool>{})};
    next[day] = saidMyth;
    state = AsyncData(next);
    await ref.read(mythStoreProvider).save(next);
  }
}

final mythAnswersProvider =
    AsyncNotifierProvider<MythAnswersNotifier, Map<int, bool>>(
      MythAnswersNotifier.new,
    );

const _cardTop = Color(0xFF2A7F78);
const _cardBottom = Color(0xFF123F3A);

/// The card at the top of Home: one statement a day, guess Myth or Reality,
/// then see the answer and why.
class MythRealityCard extends ConsumerWidget {
  const MythRealityCard({super.key, this.day});

  /// Fixed day, for tests. Normally today.
  final int? day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = day ?? mythDayNumber();
    final statement = mythForDay(today);
    final answers = ref.watch(mythAnswersProvider).asData?.value;
    // Hold the card back for a blink while the saved guesses load, so a
    // returning player never sees the buttons flash.
    if (answers == null) return const SizedBox(height: 210);
    final guess = answers[today];
    final streak = mythStreak(answers, today);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_cardTop, _cardBottom],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x332E6B78),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: CustomPaint(
        painter: LensPainter(Colors.white.withValues(alpha: 0.09)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _Pill(
                    icon: Icons.bolt_rounded,
                    label: 'MYTH OR REALITY',
                  ),
                  const Spacer(),
                  if (streak > 0)
                    _Pill(
                      icon: Icons.local_fire_department_rounded,
                      label: '$streak day${streak == 1 ? '' : 's'}',
                      iconColor: const Color(0xFFFFC46B),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '“${statement.text}”',
                style: const TextStyle(
                  fontSize: 21,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: ScaleTransition(
                    scale: Tween(begin: 0.94, end: 1.0).animate(anim),
                    child: child,
                  ),
                ),
                child: guess == null
                    ? _Buttons(
                        key: const ValueKey('buttons'),
                        onGuess: (saidMyth) => ref
                            .read(mythAnswersProvider.notifier)
                            .guess(today, saidMyth: saidMyth),
                      )
                    : _Result(
                        key: const ValueKey('result'),
                        statement: statement,
                        saidMyth: guess,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, this.iconColor});
  final IconData icon;
  final String label;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: iconColor ?? Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({super.key, required this.onGuess});
  final void Function(bool saidMyth) onGuess;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _GuessButton(
            label: 'Myth',
            icon: Icons.close_rounded,
            fill: const Color(0xFFFFE3D2),
            ink: const Color(0xFF8A3A12),
            onTap: () => onGuess(true),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _GuessButton(
            label: 'Reality',
            icon: Icons.check_rounded,
            fill: Colors.white,
            ink: AppColors.primaryDark,
            onTap: () => onGuess(false),
          ),
        ),
      ],
    );
  }
}

class _GuessButton extends StatelessWidget {
  const _GuessButton({
    required this.label,
    required this.icon,
    required this.fill,
    required this.ink,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color fill;
  final Color ink;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: ink),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Result extends ConsumerWidget {
  const _Result({super.key, required this.statement, required this.saidMyth});
  final MythStatement statement;
  final bool saidMyth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final right = saidMyth == statement.isMyth;
    final verdict = statement.isMyth ? 'MYTH' : 'REALITY';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: right
                    ? const Color(0xFF7FE0B0)
                    : const Color(0xFFFFC46B),
              ),
              child: Icon(
                right ? Icons.check_rounded : Icons.lightbulb_rounded,
                size: 20,
                color: const Color(0xFF123F3A),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                right
                    ? 'You got it! It is a $verdict.'
                    : 'Not quite. It is a $verdict.',
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          statement.why,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: Colors.white.withValues(alpha: 0.92),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(99),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => _share(context, ref, statement, saidMyth),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.ios_share_rounded,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Challenge a friend',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Spacer(),
            Text(
              'New one tomorrow',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _share(
  BuildContext context,
  WidgetRef ref,
  MythStatement s,
  bool saidMyth,
) async {
  final verdict = s.isMyth ? 'a myth' : 'true';
  var text =
      'Myth or Reality? “${s.text}” It is $verdict. '
      'Can you get today’s on Uniscope?';
  try {
    final summary = await ref
        .read(referralsProvider.future)
        .timeout(const Duration(seconds: 2));
    text += (summary.enabled && (summary.link ?? '').isNotEmpty)
        ? '\n\nJoin me: ${summary.link}'
        : '\n\nGet the app: https://uniscope.in/download';
  } catch (_) {
    text += '\n\nGet the app: https://uniscope.in/download';
  }
  try {
    final res = await SharePlus.instance.share(ShareParams(text: text));
    if (res.status != ShareResultStatus.unavailable) return;
  } catch (_) {
    // fall through to copying
  }
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    showAppSnackBar(context, 'Copied. Paste it to a friend.');
  }
}

/// Mentors: one line saying how many questions are waiting for an answer.
class WaitingForMentorStrip extends StatelessWidget {
  const WaitingForMentorStrip({
    super.key,
    required this.count,
    required this.onTap,
  });
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFAEEDA),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 20,
              color: Color(0xFF854F0B),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                count == 1
                    ? '1 student is waiting for your answer'
                    : '$count students are waiting for your answer',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF412402),
                ),
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 18,
              color: Color(0xFF854F0B),
            ),
          ],
        ),
      ),
    );
  }
}
