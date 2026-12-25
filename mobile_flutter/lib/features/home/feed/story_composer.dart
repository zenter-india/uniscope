import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import 'ink_picker.dart';
import 'keyboard_done.dart';
import 'rich_text.dart';
import 'scope_post.dart';
import 'story_moment.dart';

/// Opens the story maker. Saves the story and returns it; null if closed.
Future<ScopePost?> showStoryComposer(
  BuildContext context, {
  required bool mentor,
}) {
  return Navigator.of(context, rootNavigator: true).push<ScopePost>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _StoryComposer(mentor: mentor),
    ),
  );
}

/// Story colours: a bold few from the post themes (indexes into kScopeThemes):
/// Scope, Midnight, Black, White, Sunrise, Ocean.
const _storyThemes = [0, 1, 7, 8, 2, 6];

/// The story line, typed straight onto the story card: the size characters
/// are hidden and every word shows at the size and colour the card draws it,
/// so what you type is what people will see. The card sets [theme] and
/// [sizeOf] each time it builds.
class StoryLineController extends TextEditingController {
  ScopeTheme? theme;
  double Function(int level)? sizeOf;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => TextSpan(
    style: style,
    children: scopeSpans(
      text,
      style ?? const TextStyle(),
      theme ?? kScopeThemes.first,
      showMarks: true,
      sizeOf: sizeOf,
    ),
  );
}

/// Everything is optional: just your own words, or just a mood, or a moment
/// with a rating. Tapping a choice again takes it back.
class _StoryComposer extends ConsumerStatefulWidget {
  const _StoryComposer({required this.mentor});
  final bool mentor;

  @override
  ConsumerState<_StoryComposer> createState() => _StoryComposerState();
}

class _StoryComposerState extends ConsumerState<_StoryComposer>
    with TypingWatch {
  late final List<StoryPrompt> _prompts = storyPromptsFor(
    mentor: widget.mentor,
  );
  StoryPrompt? _prompt;
  String _emoji = '';
  bool _emojiPicked = false;
  int _stars = 0;
  int _theme = _storyThemes.first;

  /// The text colour (an index into [kInkChoices]; 0 = the colour's own).
  int _ink = 0;
  final _line = StoryLineController();
  final _lineFocus = FocusNode();
  PostFont _font = PostFont.classic;

  /// The size of the whole line (see [sizePx]); single words can differ.
  int _level = kDefaultSizeLevel;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    attach();
  }

  @override
  void dispose() {
    detach();
    _line.dispose();
    _lineFocus.dispose();
    super.dispose();
  }

  void _togglePrompt(StoryPrompt p) => setState(() {
    _error = null;
    if (_prompt == p) {
      _prompt = null;
      _stars = 0;
      if (!_emojiPicked) _emoji = '';
      return;
    }
    _prompt = p;
    if (!p.rated) _stars = 0;
    if (!_emojiPicked) _emoji = p.emoji;
  });

  void _toggleEmoji(String m) => setState(() {
    _emojiPicked = true;
    _emoji = _emoji == m ? '' : m;
  });

  /// Tap a star to rate; tap the same star again to take the rating back.
  void _tapStar(int i) => setState(() => _stars = _stars == i ? 0 : i);

  StoryMoment get _moment => StoryMoment(
    prompt: _prompt?.label ?? '',
    emoji: _emoji,
    stars: (_prompt?.rated ?? false) ? _stars : 0,
    line: normalizeRich(_line.text.trim()),
  );

  /// The size bar: the selected words when some are selected, otherwise the
  /// whole line (which also puts every word back to one size).
  void _onLevel(int v) {
    final sel = _line.selection;
    if (sel.isValid && !sel.isCollapsed) {
      final next = applySizeToSelection(_line.value, v, _level);
      if (next.text.length > kMaxSavedChars) {
        showAppSnackBar(context, 'Too many different sizes. Try fewer.');
        return;
      }
      _line.value = next;
    } else {
      _level = v;
      _line.value = applyUniformSize(_line.value);
    }
    setState(() {});
  }

  bool get _hasContent {
    final m = _moment;
    return m.line.isNotEmpty ||
        m.prompt.isNotEmpty ||
        m.emoji.isNotEmpty ||
        m.stars > 0;
  }

  Future<void> _share() async {
    if (!_hasContent || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final post = await ref
          .read(communityApiProvider)
          .create(
            type: PostType.story,
            text: _moment.encode(),
            theme: packTheme(_theme, _ink, _font.index),
            align: TextAlign.left,
            size: _level,
            bold: false,
          );
      if (mounted) Navigator.of(context).pop(post);
    } on CommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.blockedWords.isEmpty
            ? e.message
            : 'Please remove: ${e.blockedWords.join(', ')}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = kScopeThemes[_theme];
    final inkColor = kInkChoices[_ink].color;
    final theme = inkColor == null ? base : base.withInk(inkColor);
    final rated = _prompt?.rated ?? false;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('New story'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        actions: [if (typing) const KeyboardDoneButton()],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // The card stays pinned at the top; the text box and every control
            // scroll underneath it, so each change shows on the card while
            // the keyboard is open (the same split as the avatar editor). The
            // card keeps its shape and gives up height on a small screen or
            // when the keyboard is open, at most 240 wide as before.
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final room = box.maxHeight;
                  final cardH = math.min(
                    (room * 0.5).clamp(110.0, 333.0),
                    math.max(0.0, room - 12),
                  );
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: SizedBox(
                          height: cardH,
                          // Tap anywhere on the card to write on it.
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _lineFocus.requestFocus,
                            child: AspectRatio(
                              aspectRatio: 9 / 12.5,
                              child: StoryMomentCard(
                                moment: _moment,
                                colors: theme.colors,
                                ink: theme.ink,
                                font: _font,
                                level: _level,
                                placeholder: 'What is on your mind?',
                                editor: _line,
                                editorFocus: _lineFocus,
                                editorFormatters: [
                                  RichInputFormatter(maxVisible: kStoryLineMax),
                                ],
                                onEdited: (_) => setState(() => _error = null),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          children: [
                            Row(
                              children: [
                                const Expanded(child: _Label('Font and size')),
                                if (_line.text.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      '${visibleLength(_line.text)}/$kStoryLineMax',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            TextFieldTapRegion(
                              child: RichStyleBar(
                                font: _font,
                                onFont: (f) => setState(() => _font = f),
                                level:
                                    sizeAtSelection(_line.value, _level) ??
                                    _level,
                                onLevel: _onLevel,
                                hasSelection:
                                    _line.selection.isValid &&
                                    !_line.selection.isCollapsed,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const _Label('Add a moment (optional)'),
                            SizedBox(
                              height: 40,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _prompts.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (_, i) {
                                  final p = _prompts[i];
                                  return _Pill(
                                    label: '${p.emoji}  ${p.label}',
                                    on: p == _prompt,
                                    onTap: () => _togglePrompt(p),
                                  );
                                },
                              ),
                            ),
                            if (rated) ...[
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  const Expanded(
                                    child: _Label('Rate it (optional)'),
                                  ),
                                  if (_stars > 0)
                                    TextButton(
                                      onPressed: () =>
                                          setState(() => _stars = 0),
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      child: const Text('Clear'),
                                    ),
                                ],
                              ),
                              Row(
                                children: [
                                  for (var i = 1; i <= 5; i++)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: i == _stars
                                          ? 'Tap again to clear'
                                          : '$i star${i == 1 ? '' : 's'}',
                                      onPressed: () => _tapStar(i),
                                      icon: Icon(
                                        i <= _stars
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        size: 34,
                                        color: i <= _stars
                                            ? const Color(0xFFF2A900)
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),
                            const _Label('Mood (optional)'),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final m in {
                                  ?_prompt?.emoji,
                                  ...kStoryMoods,
                                })
                                  GestureDetector(
                                    onTap: () => _toggleEmoji(m),
                                    child: Container(
                                      width: 46,
                                      height: 46,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: m == _emoji
                                            ? AppColors.primaryLight
                                            : Colors.white,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: m == _emoji
                                              ? AppColors.primary
                                              : AppColors.border,
                                          width: m == _emoji ? 2 : 1,
                                        ),
                                      ),
                                      child: Text(
                                        m,
                                        style: const TextStyle(fontSize: 22),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            const _Label('Colour'),
                            Row(
                              children: [
                                for (final t in _storyThemes)
                                  GestureDetector(
                                    onTap: () => setState(() => _theme = t),
                                    child: Container(
                                      width: 38,
                                      height: 38,
                                      margin: const EdgeInsets.only(right: 10),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: kScopeThemes[t].colors,
                                        ),
                                        border: Border.all(
                                          color: t == _theme
                                              ? AppColors.textPrimary
                                              : AppColors.border,
                                          width: t == _theme ? 2.5 : 1,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            const _Label('Text colour'),
                            InkPicker(
                              value: _ink,
                              onChanged: (i) => setState(() => _ink = i),
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: const TextStyle(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: _hasContent && !_saving ? _share : null,
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _hasContent
                                  ? 'Add to your story'
                                  : 'Write something to share',
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Disappears after 24 hours',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: AppColors.textSecondary,
      ),
    ),
  );
}

/// A tap-to-select, tap-again-to-deselect pill.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.primaryLight,
        borderRadius: BorderRadius.circular(40),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: on ? Colors.white : AppColors.textSecondary,
            ),
          ),
          if (on) ...[
            const SizedBox(width: 6),
            const Icon(Icons.close_rounded, size: 15, color: Colors.white),
          ],
        ],
      ),
    ),
  );
}

/// The look of a story: the prompt on top (if any), a big mood emoji (if any),
/// the stars (if any) and the person's own words. Used by the maker (a live
/// preview) and by the story viewer, so what you make is what people see.
class StoryMomentCard extends StatelessWidget {
  const StoryMomentCard({
    super.key,
    required this.moment,
    required this.colors,
    required this.ink,
    this.placeholder,
    this.big = false,
    this.font = PostFont.classic,
    this.level = kDefaultSizeLevel,
    this.editor,
    this.editorFocus,
    this.editorFormatters,
    this.onEdited,
  });

  final StoryMoment moment;
  final List<Color> colors;
  final Color ink;

  /// Shown in place of an empty line (the maker's preview).
  final String? placeholder;

  /// Full-screen size (the viewer) instead of the preview card.
  final bool big;

  /// The card font and the size of the whole line.
  final PostFont font;
  final int level;

  /// The maker types straight onto the card: when set, the line is a text
  /// field (showing [placeholder] while empty) instead of plain text.
  final StoryLineController? editor;
  final FocusNode? editorFocus;
  final List<TextInputFormatter>? editorFormatters;
  final ValueChanged<String>? onEdited;

  @override
  Widget build(BuildContext context) {
    final scale = big ? 1.5 : 1.0;
    final hasLine = moment.line.isNotEmpty;
    final hasPrompt = moment.prompt.isNotEmpty;
    final hasEmoji = moment.emoji.isNotEmpty;
    // Only words: let them be big, the way a status reads.
    final onlyWords = hasLine && !hasPrompt && !hasEmoji && moment.stars == 0;
    final line = hasLine ? moment.line : (placeholder ?? '');
    final lineBase = (onlyWords ? 26 : 20) * scale;
    Widget contentFor(double fit) => Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (hasPrompt) ...[
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: 14 * scale,
              vertical: 7 * scale,
            ),
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(40),
            ),
            child: Text(
              moment.prompt,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w800,
                fontSize: 13 * scale,
              ),
            ),
          ),
          SizedBox(height: 18 * scale),
        ],
        if (hasEmoji)
          Text(moment.emoji, style: TextStyle(fontSize: 64 * scale)),
        if (moment.stars > 0) ...[
          SizedBox(height: 10 * scale),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 1; i <= 5; i++)
                Icon(
                  i <= moment.stars
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  size: 28 * scale,
                  color: i <= moment.stars
                      ? const Color(0xFFF2A900)
                      : ink.withValues(alpha: 0.4),
                ),
            ],
          ),
        ],
        if (editor != null || line.isNotEmpty) ...[
          SizedBox(height: (hasEmoji || moment.stars > 0 ? 18 : 0) * scale),
          Builder(
            builder: (context) {
              final lineStyle = TextStyle(
                color: hasLine ? ink : ink.withValues(alpha: 0.5),
                fontFamily: font.family,
                fontSize:
                    lineBase * fit * sizePx(level) / sizePx(kDefaultSizeLevel),
                height: 1.25,
                fontWeight: font.weight ?? FontWeight.w700,
              );
              final cardTheme = ScopeTheme(
                'story',
                colors,
                ink,
                ink.withValues(alpha: 0.2),
                ink,
              );
              double sizeOf(int l) =>
                  lineBase * fit * sizePx(l) / sizePx(kDefaultSizeLevel);
              final ed = editor;
              if (ed != null) {
                ed
                  ..theme = cardTheme
                  ..sizeOf = sizeOf;
                return TextField(
                  controller: ed,
                  focusNode: editorFocus,
                  inputFormatters: editorFormatters,
                  onChanged: onEdited,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  textAlign: TextAlign.center,
                  cursorColor: ink,
                  style: lineStyle.copyWith(color: ink),
                  // No box of its own: the app's text field theme gives every
                  // state a border, so each one is switched off here.
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    hintText: placeholder,
                    hintStyle: lineStyle.copyWith(
                      color: ink.withValues(alpha: 0.5),
                    ),
                  ),
                );
              }
              return Text.rich(
                TextSpan(
                  children: scopeSpans(
                    line,
                    lineStyle,
                    cardTheme,
                    sizeOf: sizeOf,
                  ),
                ),
                textAlign: TextAlign.center,
              );
            },
          ),
        ],
      ],
    );
    // Nothing is cut off: when the words (or a big size) are more than the card
    // can hold, the letters scale down together (never the layout width, so
    // words are not broken) until they fit.
    final body = LayoutBuilder(
      builder: (context, c) {
        final maxH = c.hasBoundedHeight
            ? c.maxHeight
            : MediaQuery.sizeOf(context).height * 0.6;
        // Most of the card is for the words when it is only words, less when
        // there is a moment above them.
        final fit = textFitFactor(
          line,
          lineBase * sizePx(level) / sizePx(kDefaultSizeLevel),
          (l) => lineBase * sizePx(l) / sizePx(kDefaultSizeLevel),
          (onlyWords ? 1.5 : 0.7) * c.maxWidth * maxH,
        );
        return Align(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: c.maxWidth, child: contentFor(fit)),
            ),
          ),
        );
      },
    );
    if (big) return body;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        child: body,
      ),
    );
  }
}
