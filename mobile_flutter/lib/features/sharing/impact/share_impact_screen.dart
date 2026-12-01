import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../core/network/mentors_api.dart';
import '../../../core/network/users_api.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_widgets.dart';
import '../../home/mentor_home_screen.dart' show mentorDashboardStatsProvider;
import '../share_image.dart';
import 'impact_card.dart';

const _kBrandGreen = Color(0xFF1F5A54);

/// Settings-row text: sized so "White typography (for dark photos)" fits one line.
const _rowStyle = TextStyle(
  fontSize: 13,
  fontWeight: AppFont.semibold,
  color: AppColors.textPrimary,
);

/// The four numbers on the card. With "Show earnings" off, the money figure is
/// swapped for the mentor's rating (or sessions if they have none yet) so the
/// card still has four cells.
ImpactCardData buildImpactCardData(
  MentorDashboardStats stats, {
  required String referralCode,
  required bool showEarnings,
}) {
  final first = showEarnings
      ? ImpactStat('Earned', formatRupeesIndian(stats.totalEarningsMinor / 100))
      : stats.rating != null
      ? ImpactStat('Rating', '${stats.rating!.toStringAsFixed(1)} ★')
      : ImpactStat('Sessions', '${stats.totalSessionsCount}');
  return ImpactCardData(
    stats: [
      first,
      ImpactStat('Lives impacted', '${stats.studentsHelpedCount}'),
      ImpactStat('Minutes mentored', '${stats.totalMinutesConsulted}'),
      ImpactStat('Chats', '${stats.chatsCount}'),
    ],
    referralCode: referralCode,
  );
}

/// Saves a finished card image to the phone's gallery. Replaceable in tests.
typedef SaveImageFn = Future<void> Function(Uint8List png);

Future<void> _saveToGallery(Uint8List png) => Gal.putImageBytes(
  png,
  name: 'uniscope-impact-${DateTime.now().millisecondsSinceEpoch}',
);

/// True when a photo is mostly dark, so white text reads best on it (navy
/// otherwise). Looks at a tiny copy of the photo; if it cannot be read,
/// white is assumed.
Future<bool> photoPrefersWhiteText(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24);
    final image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return true;
    final px = data.buffer.asUint8List();
    var sum = 0.0;
    var count = 0;
    for (var i = 0; i + 3 < px.length; i += 4) {
      if (px[i + 3] == 0) continue; // fully see-through: no colour to judge
      sum += (0.299 * px[i] + 0.587 * px[i + 1] + 0.114 * px[i + 2]) / 255;
      count++;
    }
    return count == 0 || sum / count < 0.55;
  } catch (_) {
    return true;
  }
}

/// "Share your impact": a mentor's lifetime numbers on a shareable card, in
/// five looks (Signature, Minimal, Dark, Photo, Transparent), with Save image
/// and Share. On the Transparent look the details sit straight on the mentor's
/// photo and can be moved and resized; the picture can be saved or shared with
/// the photo, or as a see-through PNG of just the details.
class ShareImpactScreen extends ConsumerStatefulWidget {
  const ShareImpactScreen({super.key, this.share, this.save, this.pickPhoto});

  final ShareImageFn? share;
  final SaveImageFn? save;

  /// Picks the background photo's bytes (null = cancelled). Replaceable in tests.
  final Future<Uint8List?> Function()? pickPhoto;

  @override
  ConsumerState<ShareImpactScreen> createState() => _ShareImpactScreenState();
}

class _ShareImpactScreenState extends ConsumerState<ShareImpactScreen> {
  final _boundaryKey = GlobalKey();
  // Just the details of the Transparent look, with nothing behind them.
  final _detailsKey = GlobalKey();
  ImpactStyle _style = ImpactStyle.signature;
  bool _showEarnings = true;
  bool _whiteText = false;
  Uint8List? _photoBytes;
  PhotoAdjust _adjust = const PhotoAdjust();
  DetailsPlacement _placement = const DetailsPlacement();
  // Transparent look: save and share only the details, see-through.
  bool _detailsOnly = false;
  bool _busy = false;

  /// Photo and Transparent both sit on the mentor's own photo.
  bool get _onPhoto =>
      _style == ImpactStyle.photo || _style == ImpactStyle.transparent;

  Future<Uint8List?> _pick() async {
    if (widget.pickPhoto != null) return widget.pickPhoto!();
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2200,
      imageQuality: 90,
    );
    return file?.readAsBytes();
  }

  /// Picks a photo, then shows [then] (or, if not given, keeps Transparent
  /// when that is the current look and switches to Photo otherwise). On the
  /// Transparent look the text colour is chosen to suit the photo (white on a
  /// dark one, navy on a light one); the switch can still be changed by hand.
  Future<void> _choosePhoto({ImpactStyle? then}) async {
    final bytes = await _pick();
    if (bytes == null || !mounted) return;
    final style =
        then ??
        (_style == ImpactStyle.transparent
            ? ImpactStyle.transparent
            : ImpactStyle.photo);
    final white = style == ImpactStyle.transparent
        ? await photoPrefersWhiteText(bytes)
        : _whiteText;
    if (!mounted) return;
    setState(() {
      _photoBytes = bytes;
      _adjust = const PhotoAdjust();
      _whiteText = white;
      _style = style;
    });
  }

  Future<void> _onStyle(ImpactStyle s) async {
    final needsPhoto = s == ImpactStyle.photo || s == ImpactStyle.transparent;
    if (needsPhoto && _photoBytes == null) {
      await _choosePhoto(then: s); // switches once a photo is picked
      return;
    }
    setState(() => _style = s);
  }

  Future<void> _placeDetails(ImpactCardData data) async {
    final bytes = _photoBytes;
    final result = await Navigator.of(context).push<DetailsPlacement>(
      MaterialPageRoute(
        builder: (_) => DetailsPlacePage(
          data: data,
          photo: bytes == null ? null : MemoryImage(bytes),
          photoAdjust: _adjust,
          initial: _placement,
          whiteText: _whiteText,
        ),
      ),
    );
    if (result != null && mounted) setState(() => _placement = result);
  }

  Future<void> _photoOptions(ImpactCardData data) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                _photoBytes == null ? 'Add a photo' : 'Choose another photo',
              ),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            if (_photoBytes != null) ...[
              ListTile(
                leading: const Icon(Icons.open_with_rounded),
                title: const Text('Reposition'),
                onTap: () => Navigator.pop(ctx, 'adjust'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'pick':
        await _choosePhoto();
      case 'adjust':
        final result = await Navigator.of(context).push<PhotoAdjust>(
          MaterialPageRoute(
            builder: (_) => _PhotoAdjustPage(
              data: data,
              photo: MemoryImage(_photoBytes!),
              initial: _adjust,
              whiteText: _whiteText,
              style: _style == ImpactStyle.transparent
                  ? ImpactStyle.transparent
                  : ImpactStyle.photo,
              placement: _placement,
            ),
          ),
        );
        if (result != null && mounted) {
          setState(() {
            _adjust = result;
            if (!_onPhoto) _style = ImpactStyle.photo;
          });
        }
      case 'remove':
        setState(() {
          _photoBytes = null;
          _adjust = const PhotoAdjust();
          _detailsOnly = false;
          if (_onPhoto) {
            _style = ImpactStyle.signature;
          }
        });
    }
  }

  Future<Uint8List> _capture() async {
    // "Details only" draws just the details (see-through everywhere else);
    // otherwise the whole card, photo included.
    final detailsOnly = _style == ImpactStyle.transparent && _detailsOnly;
    final png = await captureShareCardPng(
      detailsOnly ? _detailsKey : _boundaryKey,
    );
    if (png == null) throw StateError('Could not draw the card');
    return png;
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await (widget.save ?? _saveToGallery)(await _capture());
      if (mounted) showAppSnackBar(context, 'Saved to your photos');
    } catch (e, st) {
      Sentry.captureException(e, stackTrace: st);
      if (mounted) {
        showAppSnackBar(context, "Couldn't save the image: ${_short(e)}");
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String code) async {
    // Where the Share button is, so an iPad can anchor its share popover.
    setState(() => _busy = true);
    try {
      final png = await _capture();
      await (widget.share ?? shareCardImageWithSystem)(
        png: png,
        caption:
            'My impact on Uniscope. Join me — use my referral code $code. '
            'https://uniscope.in/download',
        origin: null,
      );
    } catch (e, st) {
      Sentry.captureException(e, stackTrace: st);
      if (mounted) showAppSnackBar(context, "Couldn't share: ${_short(e)}");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _short(Object e) {
    final s = e.toString().replaceAll('\n', ' ');
    return s.length > 140 ? '${s.substring(0, 140)}...' : s;
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(mentorDashboardStatsProvider);
    final profileAsync = ref.watch(myProfileProvider);
    final code = profileAsync.asData?.value.uniqueId ?? '';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.chevron_left_rounded, size: 30),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        titleSpacing: 0,
        title: const Text(
          'Share your impact',
          style: TextStyle(
            color: AppColors.logoNavy,
            fontWeight: AppFont.extraBold,
            fontSize: AppFont.lg,
          ),
        ),
      ),
      body: statsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
        error: (_, __) => EmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'Could not load your numbers',
          message: 'Check your connection and try again.',
          actionLabel: 'Retry',
          onAction: () => ref.invalidate(mentorDashboardStatsProvider),
        ),
        data: (stats) {
          final data = buildImpactCardData(
            stats,
            referralCode: code,
            showEarnings: _showEarnings,
          );
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: (MediaQuery.of(context).size.width * 0.55)
                                .clamp(170, 216),
                          ),
                          child: _EditablePreview(
                            enabled: _style == ImpactStyle.transparent,
                            onTap: () => _placeDetails(data),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x1F0A2438),
                                    blurRadius: 18,
                                    offset: Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                // The boundary is inside the clip, so the saved
                                // image has square corners.
                                child: RepaintBoundary(
                                  key: _boundaryKey,
                                  child: ImpactCard(
                                    data: data,
                                    style: _style,
                                    photo: _photoBytes == null
                                        ? null
                                        : MemoryImage(_photoBytes!),
                                    photoAdjust: _adjust,
                                    whiteText: _whiteText,
                                    detailsPlacement: _placement,
                                    detailsBoundaryKey: _detailsKey,
                                    showCheckerboard: _detailsOnly,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          for (final s in ImpactStyle.values) ...[
                            if (s != ImpactStyle.values.first)
                              const SizedBox(width: 8),
                            Expanded(
                              child: _StyleChip(
                                label: s.label,
                                selected: _style == s,
                                onTap: _busy ? null : () => _onStyle(s),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 16),
                      _Panel(
                        children: [
                          SwitchListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                            title: const Text(
                              'Show earnings',
                              style: _rowStyle,
                            ),
                            value: _showEarnings,
                            activeTrackColor: _kBrandGreen,
                            onChanged: (v) => setState(() => _showEarnings = v),
                          ),
                          const Divider(height: 1),
                          SwitchListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                            title: const Text.rich(
                              style: _rowStyle,
                              TextSpan(
                                text: 'White typography',
                                children: [
                                  TextSpan(
                                    text: ' (for dark photos)',
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontWeight: AppFont.regular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            value: _whiteText,
                            activeTrackColor: _kBrandGreen,
                            onChanged: (v) => setState(() => _whiteText = v),
                          ),
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                            title: const Text.rich(
                              style: _rowStyle,
                              TextSpan(
                                text: 'Background photo',
                                children: [
                                  TextSpan(
                                    text: ' · add or reposition',
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontWeight: AppFont.regular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => _photoOptions(data),
                          ),
                          if (_style == ImpactStyle.transparent) ...[
                            const Divider(height: 1),
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              title: const Text.rich(
                                style: _rowStyle,
                                TextSpan(
                                  text: 'Details',
                                  children: [
                                    TextSpan(
                                      text: ' · drag and resize',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontWeight: AppFont.regular,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => _placeDetails(data),
                            ),
                            const Divider(height: 1),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                10,
                                14,
                                12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Save and share as',
                                    style: _rowStyle,
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    width: double.infinity,
                                    child: SegmentedButton<bool>(
                                      showSelectedIcon: false,
                                      segments: const [
                                        ButtonSegment(
                                          value: false,
                                          label: Text('Photo with details'),
                                        ),
                                        ButtonSegment(
                                          value: true,
                                          label: Text('Details only (PNG)'),
                                        ),
                                      ],
                                      selected: {_detailsOnly},
                                      onSelectionChanged: (s) => setState(
                                        () => _detailsOnly = s.first,
                                      ),
                                      style: SegmentedButton.styleFrom(
                                        selectedBackgroundColor: _kBrandGreen,
                                        selectedForegroundColor: Colors.white,
                                        foregroundColor: AppColors.textPrimary,
                                        textStyle: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: AppFont.semibold,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (_detailsOnly) ...[
                                    const SizedBox(height: 8),
                                    const Text(
                                      'A see-through picture of just the '
                                      'details. Place it over any photo in '
                                      'Instagram, WhatsApp status and more.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      _Panel(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                const Flexible(
                                  flex: 2,
                                  child: Text(
                                    'Your referral code',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    code.isEmpty ? '—' : code,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _kBrandGreen,
                                      fontWeight: AppFont.extraBold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: code.isEmpty
                                      ? null
                                      : () async {
                                          await Clipboard.setData(
                                            ClipboardData(text: code),
                                          );
                                          if (context.mounted) {
                                            showAppSnackBar(
                                              context,
                                              'Referral code copied',
                                            );
                                          }
                                        },
                                  child: const Text(
                                    'Copy',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: AppFont.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : _save,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            foregroundColor: _kBrandGreen,
                            side: const BorderSide(color: _kBrandGreen),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'Manrope',
                              fontWeight: AppFont.bold,
                              fontSize: AppFont.md,
                            ),
                          ),
                          child: const Text('Save image'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : () => _share(code),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            backgroundColor: _kBrandGreen,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'Manrope',
                              fontWeight: AppFont.bold,
                              fontSize: AppFont.md,
                            ),
                          ),
                          child: Text(_busy ? 'Preparing…' : 'Share'),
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

class _StyleChip extends StatelessWidget {
  const _StyleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _kBrandGreen : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? _kBrandGreen : AppColors.border),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: AppFont.semibold,
                  color: selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // A Material (not a coloured box) so the rows' tap ripples show.
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Column(children: children),
    );
  }
}

/// Pinch to zoom, drag to move, then Done.
class _PhotoAdjustPage extends StatefulWidget {
  const _PhotoAdjustPage({
    required this.data,
    required this.photo,
    required this.initial,
    required this.whiteText,
    this.style = ImpactStyle.photo,
    this.placement = const DetailsPlacement(),
  });

  final ImpactCardData data;
  final ImageProvider photo;
  final PhotoAdjust initial;
  final bool whiteText;

  /// Photo or Transparent: the look the photo is positioned under, and (for
  /// Transparent) where the details sit.
  final ImpactStyle style;
  final DetailsPlacement placement;

  @override
  State<_PhotoAdjustPage> createState() => _PhotoAdjustPageState();
}

class _PhotoAdjustPageState extends State<_PhotoAdjustPage> {
  late PhotoAdjust _adjust = widget.initial;
  late PhotoAdjust _start = widget.initial;
  Offset _startFocal = Offset.zero;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Reposition photo'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_adjust),
            child: const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxHeight - 32) * 9 / 16 < box.maxWidth - 32
                ? (box.maxHeight - 32) * 9 / 16
                : box.maxWidth - 32;
            final height = width * 16 / 9;
            return Center(
              child: GestureDetector(
                onScaleStart: (d) {
                  _start = _adjust;
                  _startFocal = d.focalPoint;
                },
                onScaleUpdate: (d) => setState(() {
                  final delta = d.focalPoint - _startFocal;
                  _adjust = PhotoAdjust(
                    scale: (_start.scale * d.scale).clamp(1.0, 4.0),
                    offset:
                        _start.offset +
                        Offset(delta.dx / width, delta.dy / height),
                  );
                }),
                child: SizedBox(
                  width: width,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ImpactCard(
                      data: widget.data,
                      style: widget.style,
                      photo: widget.photo,
                      photoAdjust: _adjust,
                      whiteText: widget.whiteText,
                      detailsPlacement: widget.placement,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Transparent look: drag to move the details over the photo, pinch to make
/// them bigger or smaller, then Done. The photo stays where it is.
class DetailsPlacePage extends StatefulWidget {
  const DetailsPlacePage({
    super.key,
    required this.data,
    required this.photo,
    required this.photoAdjust,
    required this.initial,
    required this.whiteText,
  });

  final ImpactCardData data;
  final ImageProvider? photo;
  final PhotoAdjust photoAdjust;
  final DetailsPlacement initial;
  final bool whiteText;

  @override
  State<DetailsPlacePage> createState() => _DetailsPlacePageState();
}

class _DetailsPlacePageState extends State<DetailsPlacePage> {
  late DetailsPlacement _placement = clampDetailsPlacement(widget.initial);
  late DetailsPlacement _start = _placement;
  Offset _startFocal = Offset.zero;

  // Guide lines shown while the details are snapped to the middle.
  bool _guideX = false;
  bool _guideY = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Move details'),
        actions: [
          TextButton(
            onPressed: () => setState(() {
              _placement = const DetailsPlacement();
            }),
            child: const Text('Reset'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(_placement),
            child: const Text('Done'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final width =
                      (box.maxHeight - 32) * 9 / 16 < box.maxWidth - 32
                      ? (box.maxHeight - 32) * 9 / 16
                      : box.maxWidth - 32;
                  final height = width * 16 / 9;
                  return Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onScaleStart: (d) {
                        _start = _placement;
                        _startFocal = d.focalPoint;
                      },
                      onScaleUpdate: (d) {
                        final delta = d.focalPoint - _startFocal;
                        final snapped = snapDetailsPlacement(
                          DetailsPlacement(
                            scale: _start.scale * d.scale,
                            offset:
                                _start.offset +
                                Offset(delta.dx / width, delta.dy / height),
                          ),
                          from: _start,
                        );
                        // A light tick each time the details lock on to a guide.
                        if ((snapped.centredX && !_guideX) ||
                            (snapped.centredY && !_guideY)) {
                          HapticFeedback.selectionClick();
                        }
                        setState(() {
                          _placement = snapped.placement;
                          _guideX = snapped.centredX;
                          _guideY = snapped.centredY;
                        });
                      },
                      onScaleEnd: (_) => setState(() {
                        _guideX = false;
                        _guideY = false;
                      }),
                      child: SizedBox(
                        width: width,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(
                            children: [
                              ImpactCard(
                                data: widget.data,
                                style: ImpactStyle.transparent,
                                photo: widget.photo,
                                photoAdjust: widget.photoAdjust,
                                whiteText: widget.whiteText,
                                detailsPlacement: _placement,
                              ),
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _GuidePainter(
                                      vertical: _guideX,
                                      horizontal: _guideY,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Drag to move · pinch to resize',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The thin guide lines drawn through the middle of the card while the
/// details are snapped to it.
class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.vertical, required this.horizontal});
  final bool vertical;
  final bool horizontal;

  @override
  void paint(Canvas canvas, Size size) {
    final halo = Paint()
      ..color = const Color(0x66000000)
      ..strokeWidth = 4;
    final line = Paint()
      ..color = const Color(0xFF7CC4BC)
      ..strokeWidth = 1.6;
    if (vertical) {
      final x = size.width / 2;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), halo);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    if (horizontal) {
      final y = size.height / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), halo);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) =>
      old.vertical != vertical || old.horizontal != horizontal;
}

/// Wraps the card preview. On the Transparent look a tap opens Move details,
/// and a small pill says so. The pill sits outside the card's own boundary, so
/// it is never part of a saved or shared picture.
class _EditablePreview extends StatelessWidget {
  const _EditablePreview({
    required this.enabled,
    required this.onTap,
    required this.child,
  });

  final bool enabled;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          child,
          const Positioned(
            bottom: 10,
            child: IgnorePointer(child: _EditHint()),
          ),
        ],
      ),
    );
  }
}

class _EditHint extends StatelessWidget {
  const _EditHint();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.open_with_rounded, size: 14, color: Colors.white),
            SizedBox(width: 6),
            Text(
              'Tap to move & resize',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: AppFont.semibold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
