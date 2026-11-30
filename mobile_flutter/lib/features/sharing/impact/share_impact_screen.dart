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

/// "Share your impact": a mentor's lifetime numbers on a shareable card, in
/// four looks (Signature, Minimal, Dark, Photo), with Save image and Share.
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
  ImpactStyle _style = ImpactStyle.signature;
  bool _showEarnings = true;
  bool _whiteText = false;
  Uint8List? _photoBytes;
  PhotoAdjust _adjust = const PhotoAdjust();
  bool _busy = false;

  Future<Uint8List?> _pick() async {
    if (widget.pickPhoto != null) return widget.pickPhoto!();
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2200,
      imageQuality: 90,
    );
    return file?.readAsBytes();
  }

  Future<void> _choosePhoto() async {
    final bytes = await _pick();
    if (bytes == null || !mounted) return;
    setState(() {
      _photoBytes = bytes;
      _adjust = const PhotoAdjust();
      _style = ImpactStyle.photo;
    });
  }

  Future<void> _onStyle(ImpactStyle s) async {
    if (s == ImpactStyle.photo && _photoBytes == null) {
      await _choosePhoto(); // switches to Photo once one is picked
      return;
    }
    setState(() => _style = s);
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
            ),
          ),
        );
        if (result != null && mounted) {
          setState(() {
            _adjust = result;
            _style = ImpactStyle.photo;
          });
        }
      case 'remove':
        setState(() {
          _photoBytes = null;
          _adjust = const PhotoAdjust();
          if (_style == ImpactStyle.photo) {
            _style = ImpactStyle.signature;
          }
        });
    }
  }

  Future<Uint8List> _capture() async {
    final png = await captureShareCardPng(_boundaryKey);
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
                            title: const Text('Show earnings', style: _rowStyle),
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
  });

  final ImpactCardData data;
  final ImageProvider photo;
  final PhotoAdjust initial;
  final bool whiteText;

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
                      style: ImpactStyle.photo,
                      photo: widget.photo,
                      photoAdjust: _adjust,
                      whiteText: widget.whiteText,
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
