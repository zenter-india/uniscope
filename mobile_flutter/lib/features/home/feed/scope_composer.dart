import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/community_api.dart';
import '../../../core/theme/app_theme.dart';
import 'rich_text.dart';
import '../../../widgets/app_widgets.dart';
import 'blocked_words.dart';
import 'contact_info.dart';
import 'fit_feedback.dart';
import 'ink_picker.dart';
import 'keyboard_done.dart';
import 'scope_post.dart';
import 'scope_post_card.dart';

/// Opens the post composer. Saves the post (new, or [editing]) on the server
/// and returns it; null if closed without posting.
Future<ScopePost?> showScopeComposer(
  BuildContext context, {
  required String author,
  PostType initialType = PostType.insight,
  ScopePost? editing,

  /// Replaces the placeholder text (the question of the day, for example).
  String? hint,
}) {
  return showModalBottomSheet<ScopePost>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _Composer(
      author: author,
      initialType: initialType,
      editing: editing,
      hint: hint,
    ),
  );
}

/// Shows `*highlighted*` words live while typing.
class _MarkController extends TextEditingController {
  _MarkController({super.text, required this.theme});
  ScopeTheme theme;

  /// How much the words are scaled down to fit the card (1 = not at all).
  double fit = 1;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return TextSpan(
      style: style,
      children: scopeSpans(
        text,
        style ?? const TextStyle(),
        theme,
        showMarks: true,
        sizeOf: fit == 1 ? null : (l) => sizePx(l) * fit,
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({
    required this.author,
    required this.initialType,
    required this.editing,
    this.hint,
  });

  final String author;
  final PostType initialType;
  final ScopePost? editing;
  final String? hint;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> with TypingWatch {
  late PostType _type = widget.editing?.type ?? widget.initialType;
  late int _theme = widget.editing != null
      ? effectiveTheme(_type, themeOf(widget.editing!.theme))
      : _type.defaultTheme;

  /// The author's own text colour (an index into [kInkChoices]; 0 = the
  /// theme's colour).
  late int _ink = widget.editing != null ? inkOf(widget.editing!.theme) : 0;

  /// Once the author picks a theme (or is editing a post that has one), changing
  /// the post type no longer swaps the theme under them.
  late bool _themePicked = widget.editing != null;
  late TextAlign _align = widget.editing?.align ?? TextAlign.left;
  late int _size = widget.editing?.size ?? kDefaultSizeLevel;
  late PostFont _font = widget.editing == null
      ? PostFont.classic
      : postFontAt(fontOf(widget.editing!.theme));

  /// Whether the whole post is bold, as older posts were (one switch for all
  /// the words). New posts start plain and bold single words instead; an older
  /// post keeps its setting until the author bolds a word (see [_toggleBold]).
  late bool _bold = widget.editing?.bold ?? false;
  late final _MarkController _c = _MarkController(
    text: widget.editing?.text ?? '',
    theme: kScopeThemes[_theme],
  );
  final _focus = FocusNode();

  /// The text box's real height is compared with the room the card gives it
  /// after each layout; if the words still run over (phones lay text out a
  /// touch differently from the estimate), the size is nudged down a little
  /// until they fit, and back up if there is plenty of room (see
  /// [FitFeedback] for why it must not go back up to a size that overflowed).
  final _fieldBox = GlobalKey();
  final _fitFeedback = FitFeedback();
  double _roomNow = 0;
  bool _atMinimumSize = false;

  /// The type chips scroll sideways; start far enough along that the chosen
  /// one (Poll is last) is in view.
  late final _typeScroll = ScrollController(
    initialScrollOffset: _type == PostType.poll ? 200 : 0,
  );
  bool _saving = false;

  /// Poll options (2 to 4) and how long voting stays open.
  late final List<TextEditingController> _opts = [
    for (final o in widget.editing?.poll?.options ?? const <PollOption>[])
      TextEditingController(text: o.text),
  ];
  int _pollDays = kPollDefaultDays;

  bool get _isPoll => _type == PostType.poll;

  /// A story is its own thing: opened from the circles it is the only kind, and
  /// from anywhere else the post kinds do not include it.
  List<PostType> get _types => _type == PostType.story
      ? const [PostType.story]
      : [
          for (final t in PostType.values)
            if (t != PostType.story) t,
        ];

  /// Once anyone has voted the options are fixed, or the results would stop
  /// meaning what they say.
  bool get _optionsLocked => (widget.editing?.poll?.totalVotes ?? 0) > 0;

  void _onTextChanged() => setState(() {
    _serverFlagged = const [];
    _serverContact = false;
    _error = null;
  });

  void _checkFit() {
    if (!mounted) return;
    final box = _fieldBox.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final changed = _fitFeedback.update(
      actual: box.size.height,
      room: _roomNow,
      atMinimum: _atMinimumSize,
    );
    if (changed) setState(() {});
  }

  TextEditingController _addOption([String text = '']) {
    final c = TextEditingController(text: text)..addListener(_onTextChanged);
    _opts.add(c);
    return c;
  }

  List<String> get _filledOptions => [
    for (final c in _opts)
      if (c.text.trim().isNotEmpty) c.text.trim(),
  ];

  /// The post text and, for a poll, each option, checked one at a time.
  List<String> get _allTexts => [
    stripRichMarkers(_c.text),
    if (_isPoll)
      for (final c in _opts) c.text,
  ];

  bool get _optionsValid {
    if (!_isPoll) return true;
    final filled = _filledOptions;
    return filled.length >= kPollMinOptions &&
        filled.length == _opts.length &&
        filled.map((o) => o.toLowerCase()).toSet().length == filled.length;
  }

  /// Words the server rejected on the last try (cleared when the text changes).
  List<String> _serverFlagged = const [];
  bool _serverContact = false;
  String? _error;

  ScopeTheme get _t {
    final c = _ink > 0 && _ink < kInkChoices.length
        ? kInkChoices[_ink].color
        : null;
    final base = kScopeThemes[_theme];
    return c == null ? base : base.withInk(c);
  }

  @override
  void initState() {
    super.initState();
    attach();
    _c.addListener(_onTextChanged);
    for (final c in _opts) {
      c.addListener(_onTextChanged);
    }
    while (_opts.length < kPollMinOptions) {
      _addOption();
    }
  }

  @override
  void dispose() {
    detach();
    _c.dispose();
    for (final c in _opts) {
      c.dispose();
    }
    _focus.dispose();
    _typeScroll.dispose();
    super.dispose();
  }

  List<String> _flagged(BlockedWordsMatcher? matcher) {
    final local = [for (final t in _allTexts) ...?matcher?.find(t)];
    return {...local, if (!_serverContact) ..._serverFlagged}.toList();
  }

  List<String> _contactFlagged() => {
    for (final t in _allTexts) ...findContactInfo(t),
    if (_serverContact) ..._serverFlagged,
  }.toList();

  /// The size bar: the selected words when some are selected, otherwise the
  /// whole text (which also puts every word back to one size).
  void _onLevel(int v) {
    final sel = _c.selection;
    if (sel.isValid && !sel.isCollapsed) {
      final next = applySizeToSelection(_c.value, v, _size);
      if (next.text.length > kMaxSavedChars) {
        showAppSnackBar(context, 'Too many different sizes. Try fewer.');
        return;
      }
      _c.value = next;
    } else {
      setState(() => _size = v);
      _c.value = applyUniformSize(_c.value);
    }
  }

  /// Older posts were bold or plain as a whole, and only Classic showed it.
  bool get _wholePostBold => _bold && _font == PostFont.classic;

  /// B: makes the selected words bold, or plain again when they all already
  /// are, in every font.
  void _toggleBold() {
    final sel = _c.selection;
    if (!sel.isValid || sel.isCollapsed) {
      showAppSnackBar(context, 'Select the words you want to make bold first.');
      return;
    }
    var value = _c.value;
    final legacy = _wholePostBold;
    // The old switch made every word bold, so bolding one more word would show
    // nothing. Write that into the text first; the words can then be changed
    // one by one.
    if (legacy) value = applyBoldToAll(value);
    final next = applyBoldToSelection(
      value,
      !(boldAtSelection(value) ?? false),
    );
    if (next.text.length > kMaxSavedChars) {
      showAppSnackBar(context, 'Too much formatting. Try fewer bold words.');
      return;
    }
    if (legacy) setState(() => _bold = false);
    _c.value = next;
    _focus.requestFocus();
  }

  /// Highlight: highlights the selected words, or takes the highlight off them
  /// when they all have it already (only the selected words change).
  void _highlight() {
    final next = toggleHighlightInSelection(_c.value);
    if (next == null) {
      showAppSnackBar(context, 'Select the words you want to highlight first.');
      return;
    }
    if (visibleLength(next.text) > kMaxPostChars ||
        next.text.length > kMaxSavedChars) {
      return;
    }
    _c.value = next;
    _focus.requestFocus();
  }

  /// The post text field, drawn like the post itself (same fonts and marks).
  Widget _field(ScopeTheme t, [double fit = 1]) {
    final base = scopeTextStyle(t, _size, _bold, type: _type, font: _font);
    return TextField(
      controller: _c
        ..theme = t
        ..fit = fit,
      focusNode: _focus,
      autofocus: true,
      // Tapping a control below puts the keyboard away, so the whole sheet is
      // visible. Tapping the card brings it back.
      onTapOutside: (_) => _focus.unfocus(),
      minLines: 2,
      maxLines: null,
      textAlign: _align,
      // Line height follows the words actually on the line, not
      // the base size, so a scaled-down long text keeps tidy lines.
      strutStyle: StrutStyle(fontSize: 14 * fit, height: 1.3),
      cursorColor: t.ink,
      inputFormatters: [RichInputFormatter(maxVisible: kMaxPostChars)],
      style: fit == 1
          ? base
          : base.copyWith(fontSize: (base.fontSize ?? 23) * fit),
      decoration: InputDecoration(
        isCollapsed: true,
        filled: false,
        fillColor: Colors.transparent,
        contentPadding: EdgeInsets.zero,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        hintText: widget.hint ?? _type.hint,
        hintStyle: TextStyle(
          fontSize: 18,
          height: 1.3,
          fontWeight: FontWeight.w500,
          color: t.ink.withValues(alpha: 0.55),
        ),
      ),
    );
  }

  Future<void> _post() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final api = ref.read(communityApiProvider);
    final text = normalizeRich(_c.text.trim());
    try {
      final e = widget.editing;
      final post = e == null
          ? await api.create(
              type: _type,
              text: text,
              theme: packTheme(_theme, _ink, _font.index),
              align: _align,
              size: _size,
              bold: _bold,
              options: _isPoll ? _filledOptions : null,
              pollDays: _isPoll ? _pollDays : null,
            )
          : await api.update(
              e.id,
              type: _type,
              text: text,
              theme: packTheme(_theme, _ink, _font.index),
              align: _align,
              size: _size,
              bold: _bold,
              options: _isPoll && !_optionsLocked ? _filledOptions : null,
            );
      if (mounted) Navigator.of(context).pop(post);
    } on CommunityException catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _serverFlagged = err.blockedWords;
        _serverContact = err.isContact;
        _error = err.blockedWords.isEmpty ? err.message : null;
      });
    }
  }

  /// Options, "add option" and how long the poll stays open.
  Widget _pollEditor() {
    final locked = _optionsLocked;
    final editing = widget.editing != null;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Options',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          if (locked)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                "Options can't change once people have voted:\n"
                '${[for (final o in widget.editing!.poll!.options) '• ${o.text}'].join('\n')}',
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: AppColors.textPrimary,
                ),
              ),
            )
          else ...[
            for (var i = 0; i < _opts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _opts[i],
                        maxLength: kPollOptionMaxChars,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          isDense: true,
                          counterText: '',
                          hintText: 'Option ${i + 1}',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                        ),
                      ),
                    ),
                    if (_opts.length > kPollMinOptions)
                      IconButton(
                        tooltip: 'Remove option',
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            setState(() => _opts.removeAt(i).dispose()),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            if (_opts.length < kPollMaxOptions)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(_addOption),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add option'),
                ),
              ),
          ],
          if (!editing) ...[
            const SizedBox(height: 8),
            const Text(
              'Voting stays open for',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final d in kPollDays)
                  ChoiceChip(
                    label: Text(d == 1 ? '1 day' : '$d days'),
                    selected: _pollDays == d,
                    onSelected: (_) => setState(() => _pollDays = d),
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.primaryLight,
                    side: BorderSide.none,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _pollDays == d
                          ? Colors.white
                          : AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          const Text(
            'Votes are anonymous. People can change their vote until the poll ends.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.of(context).viewInsets.bottom;
    final left = kMaxPostChars - visibleLength(_c.text);
    final t = _t;
    final matcher = ref.watch(blockedWordsMatcherProvider).value;
    final flagged = _flagged(matcher);
    final contacts = _contactFlagged();
    final ready =
        _c.text.trim().isNotEmpty &&
        _optionsValid &&
        contacts.isEmpty &&
        !_saving;

    // The title and the card stay pinned; every control scrolls underneath,
    // so each change shows on the card while the keyboard is open (the same
    // split as the avatar editor). The card takes up to 60% of what is left,
    // then scrolls inside itself, so the controls always keep a strip of the
    // sheet even on a small phone.
    const pinnedChrome = 82.0; // the title row and the gaps around the card
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: LayoutBuilder(
        builder: (context, box) {
          final cardMax = math.max(0.0, (box.maxHeight - pinnedChrome) * 0.6);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.editing == null ? 'Create post' : 'Edit post',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    // Keeps its space when hidden, so the card never jumps.
                    Visibility(
                      visible: typing,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: const KeyboardDoneButton(),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: cardMax),
                  child: SingleChildScrollView(
                    // A tap anywhere on the card puts the cursor in the text.
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _focus.requestFocus,
                      // The same near-square card as in the feed: its height
                      // follows its width, and the words scroll inside it when
                      // there are more than fit.
                      child: LayoutBuilder(
                        builder: (context, c) {
                          // A poll's options sit under the words, as in the feed.
                          final poll = _isPoll
                              ? ScopePoll(
                                  options: [
                                    for (final (i, o) in [
                                      ..._filledOptions,
                                      if (_filledOptions.length <
                                          kPollMinOptions)
                                        for (
                                          var k = _filledOptions.length;
                                          k < kPollMinOptions;
                                          k++
                                        )
                                          'Option ${k + 1}',
                                    ].indexed)
                                      PollOption(id: '$i', text: o, votes: 0),
                                  ],
                                  totalVotes: 0,
                                  endsAt: DateTime.now(),
                                  closed: false,
                                )
                              : null;
                          final cardH = poll == null
                              ? c.maxWidth * ScopePostCard.cardAspect
                              : pollCardHeight(c.maxWidth, poll, context);
                          return ScopeCanvas(
                            theme: t,
                            type: _type,
                            author: widget.author,
                            fixedHeight: cardH,
                            centerText: _align == TextAlign.center,
                            fitBody: (w, h) {
                              final pollH = poll == null
                                  ? 0.0
                                  : 12.0 + pollHeight(poll, w, context);
                              final textH = math.max(48.0, h - pollH);
                              final base = scopeTextStyle(
                                t,
                                _size,
                                _bold,
                                type: _type,
                                font: _font,
                              );
                              final planned = cardTextFit(
                                text: _c.text,
                                base: base,
                                align: _align,
                                theme: t,
                                maxW: w,
                                maxH: textH,
                                scaler: MediaQuery.textScalerOf(context),
                              );
                              _fitFeedback.observe(
                                settings: (
                                  _type,
                                  _theme,
                                  _size,
                                  _bold,
                                  _font,
                                  _align,
                                  w,
                                  textH,
                                  MediaQuery.textScalerOf(context),
                                ),
                                textLength: _c.text.length,
                              );
                              final fit = planned * _fitFeedback.correction;
                              _roomNow = textH;
                              _atMinimumSize =
                                  fit * (base.fontSize ?? 23) <=
                                  kMinCardTextPx + 0.01;
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => _checkFit(),
                              );
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: textH,
                                    ),
                                    child: SingleChildScrollView(
                                      child: SizedBox(
                                        key: _fieldBox,
                                        width: w,
                                        child: _field(t, fit),
                                      ),
                                    ),
                                  ),
                                  if (poll != null) ...[
                                    const SizedBox(height: 12),
                                    IgnorePointer(
                                      child: PollView(
                                        poll: poll,
                                        theme: t,
                                        compact: true,
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                            trailing: Text(
                              '$left',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: t.ink.withValues(
                                  alpha: left < 20 ? 1 : 0.6,
                                ),
                              ),
                            ),
                            body: _field(t),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  // Dragging the controls puts the keyboard away.
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 40,
                        child: ListView.separated(
                          controller: _typeScroll,
                          scrollDirection: Axis.horizontal,
                          itemCount: _types.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final ty = _types[i];
                            final on = ty == _type;
                            // A poll can't become another kind of post, or the other way round.
                            final e = widget.editing;
                            final locked =
                                e != null &&
                                (ty == PostType.poll) !=
                                    (e.type == PostType.poll);
                            return ChoiceChip(
                              avatar: Icon(
                                ty.icon,
                                size: 16,
                                color: on
                                    ? Colors.white
                                    : AppColors.textSecondary,
                              ),
                              label: Text(ty.label),
                              selected: on,
                              onSelected: locked
                                  ? null
                                  : (_) => setState(() {
                                      _type = ty;
                                      // Scope teal belongs to Ask only.
                                      if (!_themePicked ||
                                          (_theme == 0 && ty != PostType.ask)) {
                                        _theme = ty.defaultTheme;
                                      }
                                    }),
                              showCheckmark: false,
                              selectedColor: AppColors.primary,
                              backgroundColor: AppColors.primaryLight,
                              side: BorderSide.none,
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: on
                                    ? Colors.white
                                    : AppColors.textSecondary,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (_isPoll) _pollEditor(),
                      if (flagged.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        BlockedWordsBanner(words: flagged),
                      ],
                      if (contacts.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        BlockedWordsBanner(words: contacts, contact: true),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFieldTapRegion(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _Tool(
                                icon: Icons.border_color_rounded,
                                label: 'Highlight',
                                on: highlightAtSelection(_c.value) ?? false,
                                onTap: _highlight,
                              ),
                              _Tool(
                                icon: Icons.format_align_left_rounded,
                                on: _align == TextAlign.left,
                                onTap: () =>
                                    setState(() => _align = TextAlign.left),
                              ),
                              _Tool(
                                icon: Icons.format_align_center_rounded,
                                on: _align == TextAlign.center,
                                onTap: () =>
                                    setState(() => _align = TextAlign.center),
                              ),
                              _Tool(
                                icon: Icons.format_bold_rounded,
                                on:
                                    _wholePostBold ||
                                    (boldAtSelection(_c.value) ?? false),
                                onTap: _toggleBold,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Taps here keep the text field's focus and selection, so words
                      // stay selected while the bar is dragged.
                      TextFieldTapRegion(
                        child: RichStyleBar(
                          font: _font,
                          onFont: (f) => setState(() => _font = f),
                          level: sizeAtSelection(_c.value, _size) ?? _size,
                          onLevel: _onLevel,
                          hasSelection:
                              _c.selection.isValid && !_c.selection.isCollapsed,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Theme',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        // The theme names grow with the text size, so does the row.
                        height:
                            74 +
                            (MediaQuery.textScalerOf(context).scale(11) - 11) *
                                1.45,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          // Scope (the signature teal) is Ask's colour; the other kinds
                          // pick from the rest.
                          itemCount: _type == PostType.ask
                              ? kScopeThemes.length
                              : kScopeThemes.length - 1,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (_, n) {
                            final i = _type == PostType.ask ? n : n + 1;
                            final th = kScopeThemes[i];
                            final on = i == _theme;
                            return GestureDetector(
                              onTap: () => setState(() {
                                _theme = i;
                                _themePicked = true;
                              }),
                              child: Column(
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: th.colors,
                                      ),
                                      border: Border.all(
                                        color: on
                                            ? AppColors.textPrimary
                                            : AppColors.border,
                                        width: on ? 2.5 : 1,
                                      ),
                                    ),
                                    child: on
                                        ? Icon(
                                            Icons.check_rounded,
                                            color: th.ink,
                                            size: 22,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    th.name,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: on
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Text colour',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkPicker(
                        value: _ink,
                        onChanged: (i) => setState(() => _ink = i),
                      ),
                      const SizedBox(height: 10),
                      const Row(
                        children: [
                          Icon(
                            Icons.public_rounded,
                            size: 14,
                            color: AppColors.textMuted,
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Everyone on Uniscope can see this post. Keep it kind and helpful.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: ready ? _post : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: const StadiumBorder(),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  widget.editing == null
                                      ? 'Post'
                                      : 'Save changes',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A strict warning naming the foul words (they do not stop the post). With
/// [contact] it asks for phone numbers, links and the like to be removed,
/// which does stop it.
class BlockedWordsBanner extends StatelessWidget {
  const BlockedWordsBanner({
    super.key,
    required this.words,
    this.contact = false,
  });
  final List<String> words;
  final bool contact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF5C2C2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.block_rounded,
                size: 16,
                color: Color(0xFFB42318),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  contact
                      ? "Phone numbers, links, emails and handles aren't allowed here. Remove these to post:"
                      : 'Please keep it respectful. Any usage of foul language will lead to permanent account restriction:',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB42318),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final w in words)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFFF5C2C2)),
                  ),
                  child: Text(
                    w,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB42318),
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({this.icon, this.label, required this.on, required this.onTap});
  final IconData? icon;
  final String? label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? Colors.white : AppColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          height: 40,
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? AppColors.primary : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Icon(icon, size: 19, color: fg),
              if (icon != null && label != null) const SizedBox(width: 6),
              if (label != null)
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
