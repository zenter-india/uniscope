import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/college_wishlist_api.dart';
import '../../core/network/universities_api.dart';
import '../../core/network/users_api.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../profile/profile_options.dart';
import 'stream_visuals.dart';

// 'All' plus the same academic-field picklist mentors/aspirants use, so
// Discover can narrow a mixed-stream list down to e.g. "just Engineering".
const _streamFilters = ['All', ...kStreamOptions];
// 'All' plus every state the onboarding state picker offers, so Discover can
// narrow to any state — not just the aspirant's own (see the quick "my
// state" toggle pill below for that shortcut).
const _stateFilters = ['All', ...kIndianStates];

// The Degree and Specialization pills cascade the same way the web
// enrollment forms do (see web/components/AspirantForm.tsx):
//
//  Stream ─▶ Degree options are `degreesForStream(stream)`
//  Degree ─▶ Specialization options come from GET /universities/curated for
//           that stream+degree (real per-college data), or, for Medical's
//           degrees with no curated dataset, the flat kMedicalSpecializations
//           list. A stream+degree with neither (e.g. Engineering + Doctorate)
//           hides the Specialization pill rather than offering a dead filter.
//
// Degree also narrows the college list itself: the flat `browse=true`
// catalogue only knows a college's `stream`/`state`/`levels`, so a
// postgrad degree like MD/MS or B.Tech is expressed by intersecting with
// the curated college-id set for that stream+degree.

/// Specialization options for a stream+degree, given the curated colleges
/// already loaded for it (empty/absent while still loading, or when the
/// combination has no curated dataset — the caller falls back to
/// [kMedicalSpecializations] for Medical, or hides the pill).
List<String> _specializationOptionsFor(List<CuratedCollege> curated) {
  final values = <String>{
    for (final c in curated) ...c.specializations,
  }.toList()..sort();
  return ['All', ...values];
}

// Per-stream icon/colour/tint ("duotone thumbnail") moved to
// stream_visuals.dart so the Home "Top colleges for you" rail can render
// the exact same glyphs. `streamVisualFor` / `streamGlyph` / `StreamVisual`
// are imported above.

/// Whether the college list is currently narrowed to the aspirant's own
/// state. Lives outside the screen so Home's `Colleges in <state>` card can
/// switch it on before navigating to the Discover tab. The chip stays
/// visible while it's active, so this never silently filters the list.
///
/// State — not GPS distance — is the right lens here: most government
/// seats are state-quota and tied to domicile, so a college 40km away
/// across a state border is far less relevant than one 400km away in-state.
class CollegeStateFilterNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final collegeStateFilterProvider =
    NotifierProvider<CollegeStateFilterNotifier, bool>(
      CollegeStateFilterNotifier.new,
    );

class UniversityListScreen extends ConsumerStatefulWidget {
  const UniversityListScreen({super.key});

  @override
  ConsumerState<UniversityListScreen> createState() =>
      _UniversityListScreenState();
}

class _UniversityListScreenState extends ConsumerState<UniversityListScreen> {
  String _query = '';
  // 'All', or a degree from `degreesForStream(effectiveStream)`. Reset to
  // 'All' whenever the effective stream changes (see _syncCascade), since a
  // degree name is only meaningful within its stream.
  String _degreeFilter = 'All';
  // 'All', or a specialization from the current stream+degree's option list.
  // Reset to 'All' whenever the stream or degree changes.
  String _specializationFilter = 'All';
  // The effective stream the Degree/Specialization filters were last aligned
  // to — lets _syncCascade notice a stream change (whether from the pill or
  // from the profile-derived default) and clear the now-stale child filters.
  String? _cascadeStream;
  // null until the aspirant explicitly picks a stream from the sheet —
  // until then, the pill defaults to the profile's own stream (whatever
  // was chosen during onboarding), same deferred-until-touched pattern as
  // _explicitStateFilter below. 'All' is itself a valid explicit choice
  // (clears back to unfiltered), so this can't just be a plain String.
  String? _explicitStreamFilter;
  // null until the aspirant explicitly picks a state from the sheet —
  // until then, the pill defers to the ambient collegeStateFilterProvider
  // toggle (Home's "Colleges in <state>" quick action) so the two controls
  // stay merged into one pill instead of fighting each other.
  String? _explicitStateFilter;

  /// Bottom sheet used by the State/Stream/Degree/Specialization pills —
  /// single-select, closes itself on tap. Height-capped and internally
  /// scrollable so a long list (all 37 states, a stream's full
  /// specialization catalogue) is fully reachable instead of overflowing
  /// off the bottom of the sheet. [searchable] adds a filter box for the
  /// long lists.
  Future<void> _pickOption({
    required String title,
    required List<String> options,
    required String selected,
    required ValueChanged<String> onSelected,
    bool searchable = false,
  }) {
    return showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        var query = '';
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final visible = query.isEmpty
                ? options
                : options
                      .where(
                        (o) => o.toLowerCase().contains(query.toLowerCase()),
                      )
                      .toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(sheetContext).size.height * 0.75,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          0,
                          AppSpacing.lg,
                          AppSpacing.sm,
                        ),
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: AppFont.lg,
                            fontWeight: AppFont.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      if (searchable)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            0,
                            AppSpacing.lg,
                            AppSpacing.sm,
                          ),
                          child: TextField(
                            decoration: const InputDecoration(
                              isDense: true,
                              prefixIcon: Icon(Icons.search_rounded, size: 20),
                              hintText: 'Search…',
                            ),
                            onChanged: (t) => setSheetState(() => query = t),
                          ),
                        ),
                      Flexible(
                        child: visible.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(AppSpacing.lg),
                                child: Text(
                                  'No matches',
                                  style: TextStyle(color: AppColors.textMuted),
                                ),
                              )
                            : ListView.builder(
                                shrinkWrap: true,
                                itemCount: visible.length,
                                itemBuilder: (_, i) => ListTile(
                                  title: Text(visible[i]),
                                  trailing: visible[i] == selected
                                      ? const Icon(
                                          Icons.check_rounded,
                                          color: AppColors.primary,
                                        )
                                      : null,
                                  onTap: () {
                                    onSelected(visible[i]);
                                    Navigator.of(sheetContext).pop();
                                  },
                                ),
                              ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Clears the Degree/Specialization filters when the effective stream has
  /// changed out from under them (whether via the Stream pill or the
  /// profile-derived default resolving late). Called from build() — a
  /// post-frame setState keeps it out of the current build pass.
  void _syncCascade(String effectiveStream) {
    if (_cascadeStream == effectiveStream) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _cascadeStream = effectiveStream;
        _degreeFilter = 'All';
        _specializationFilter = 'All';
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final universitiesAsync = ref.watch(universitiesListProvider);
    final myProfile = ref.watch(myProfileProvider).asData?.value;
    final myState = myProfile?.state;
    final stateOnly = ref.watch(collegeStateFilterProvider);
    // Explicit sheet pick wins; otherwise fall back to the ambient "my
    // state" toggle (only meaningful once the profile's state is known).
    final explicit = _explicitStateFilter;
    final effectiveState = explicit != null
        ? (explicit == 'All' ? null : explicit)
        : (stateOnly && myState != null && myState.isNotEmpty ? myState : null);

    // Same deferred-default pattern as state: nothing explicitly picked yet
    // defaults to the stream chosen at signup, as long as it's one of the
    // picklist values this filter actually understands — an older/free-text
    // stream value falls back to unfiltered rather than silently matching
    // nothing.
    final myStream = myProfile?.stream;
    final effectiveStream =
        _explicitStreamFilter ??
        (myStream != null && kStreamOptions.contains(myStream)
            ? myStream
            : 'All');
    _syncCascade(effectiveStream);

    final streamPicked = effectiveStream != 'All';
    final degreeOptions = streamPicked
        ? ['All', ...degreesForStream(effectiveStream)]
        : const ['All'];
    // Keep the pill honest if a stale value survived a race with _syncCascade.
    final degreeFilter = degreeOptions.contains(_degreeFilter)
        ? _degreeFilter
        : 'All';

    // The curated dataset backing the Degree/Specialization filters for the
    // current stream+degree, if that combination has one (see
    // curatedDegreeKey). Loaded lazily and cached per stream+degree.
    final curatedKey = curatedDegreeKey(effectiveStream, degreeFilter);
    final curatedAsync = curatedKey == null
        ? null
        : ref.watch(
            curatedCollegesProvider((
              stream: effectiveStream,
              degree: curatedKey,
            )),
          );
    final curatedColleges =
        curatedAsync?.asData?.value ?? const <CuratedCollege>[];
    // college id → its curated specializations, for the specialization filter.
    final curatedById = {for (final c in curatedColleges) c.id: c};

    // Real bug found 2026-09-08 (screenshot: Medical + Doctorate showing
    // raw curated program names like "MD - Bio-Physics" instead of a
    // general specialization list). `kCuratedDegreeMapByStream['Medical']`
    // maps both 'Doctorate' and 'Others' to the 'MD/MS' curated key too —
    // needed so the College picker still searches real MD/MS colleges for
    // them — but per web/components/MentorForm.tsx's own explicit special
    // case ("Others and Doctorate both use the old static
    // MEDICAL_SPECIALIZATIONS picklist (not tied to the MD/MS dataset),
    // always in full regardless of which college is picked, per explicit
    // request"), the *Specialization* list for these two must NOT be the
    // raw curated per-college dataset — it should be the flat, general
    // kMedicalSpecializations list instead, same as every other stream
    // whose Doctorate/Others has no curated data of its own. Only the
    // College filter (`matchesDegree`/`curatedIds` above) keeps using the
    // real MD/MS dataset; this is a specialization-list-only carve-out.
    final isDoctorateOrOthers =
        degreeFilter == 'Doctorate' || degreeFilter == 'Others';
    // Dental/Engineering/Law's Doctorate/Others has no curated key of its
    // own (see kStreamsWithCollegeData) but should still offer a
    // Specialization filter — the stream-wide union across every curated
    // degree the stream does have, mirroring the mentor/aspirant onboarding
    // wizards' needsStreamWideSpecialization.
    final needsGenericStreamWide =
        needsStreamWideSpecialization(effectiveStream, degreeFilter);
    final streamWideAsync = needsGenericStreamWide
        ? ref.watch(
            streamWideSpecializationsProvider((
              stream: effectiveStream,
              curatedDegrees: kCuratedDegreesForStream[effectiveStream]!,
            )),
          )
        : null;

    final List<String> specializationOptions;
    if (curatedKey != null &&
        !(effectiveStream == 'Medical' && isDoctorateOrOthers)) {
      specializationOptions = _specializationOptionsFor(curatedColleges);
    } else if (effectiveStream == 'Medical' &&
        degreeFilter != 'All' &&
        degreeFilter != 'MBBS') {
      specializationOptions = ['All', ...kMedicalSpecializations];
    } else if (needsGenericStreamWide) {
      specializationOptions = [
        'All',
        ...(streamWideAsync?.asData?.value ?? const []),
      ];
    } else {
      specializationOptions = const ['All'];
    }
    final specializationFilter =
        specializationOptions.contains(_specializationFilter)
        ? _specializationFilter
        : 'All';
    final showSpecializationPill =
        streamPicked &&
        degreeFilter != 'All' &&
        specializationOptions.length > 1;
    final curatedLoading =
        (curatedAsync?.isLoading ?? false) || (streamWideAsync?.isLoading ?? false);

    // The mentor's "Calls" switch sits in the app bar of Discover, Mentors and
    // Sessions (not Home). Mentor accounts only; the official account takes no
    // calls, so it never gets one.
    final viewer = ref.watch(authControllerProvider).user;
    final showCallsSwitch =
        viewer?.role == UserRole.mentor && !(viewer?.isOfficial ?? false);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        leading: const AppBarLogo(),
        title: const Text('Colleges'),
        actions: [
          if (showCallsSwitch) ...[
            const MentorCallsToggleChip(),
            const SizedBox(width: AppSpacing.sm),
          ],
          IconButton(
            onPressed: () => context.push('/colleges/saved'),
            // Red matches the per-card save heart (AppColors.error) so the
            // "saved" affordance reads the same colour everywhere it appears.
            icon: const Icon(
              Icons.favorite_rounded,
              color: AppColors.error,
            ),
            tooltip: 'Saved colleges',
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: TextField(
                onChanged: (t) => setState(() => _query = t),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  hintText: 'Search universities...',
                ),
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                children: [
                  // Field of study first — it drives the cascading Degree /
                  // Specialization filters below it.
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: _FilterPill(
                      icon: Icons.menu_book_rounded,
                      label: effectiveStream == 'All'
                          ? 'Field of study'
                          : effectiveStream,
                      active: effectiveStream != 'All',
                      activeColor: streamVisualFor(effectiveStream).color,
                      activeTint: streamVisualFor(effectiveStream).tint,
                      trailing: Icons.keyboard_arrow_down_rounded,
                      onTap: () => _pickOption(
                        title: 'Field of study',
                        options: _streamFilters,
                        selected: effectiveStream,
                        onSelected: (v) => setState(() {
                          _explicitStreamFilter = v;
                          // Child filters are stream-scoped — drop them now
                          // rather than waiting for _syncCascade's next frame.
                          _cascadeStream = v;
                          _degreeFilter = 'All';
                          _specializationFilter = 'All';
                        }),
                      ),
                    ),
                  ),
                  // Degree options cascade from the picked stream, matching
                  // the web enrollment forms (degreesForStream) — no stream,
                  // no Degree pill.
                  if (streamPicked)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: _FilterPill(
                        icon: Icons.school_rounded,
                        label: degreeFilter == 'All' ? 'Degree' : degreeFilter,
                        active: degreeFilter != 'All',
                        trailing: Icons.keyboard_arrow_down_rounded,
                        onTap: () => _pickOption(
                          title: 'Degree',
                          options: degreeOptions,
                          selected: degreeFilter,
                          onSelected: (v) => setState(() {
                            _degreeFilter = v;
                            _specializationFilter = 'All';
                          }),
                        ),
                      ),
                    ),
                  // Specialization cascades from the picked degree — options
                  // come from that stream+degree's curated per-college data
                  // (or Medical's flat list). Hidden when the combination
                  // has no specialization data to offer.
                  if (showSpecializationPill)
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.sm),
                      child: _FilterPill(
                        icon: Icons.workspace_premium_rounded,
                        label: specializationFilter == 'All'
                            ? 'Specialization'
                            : specializationFilter,
                        active: specializationFilter != 'All',
                        trailing: Icons.keyboard_arrow_down_rounded,
                        onTap: () => _pickOption(
                          title: 'Specialization',
                          options: specializationOptions,
                          searchable: true,
                          selected: specializationFilter,
                          onSelected: (v) =>
                              setState(() => _specializationFilter = v),
                        ),
                      ),
                    ),
                  // State last — it's independent of the field-of-study
                  // cascade above it.
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: _FilterPill(
                      icon: Icons.place_rounded,
                      label: effectiveState ?? 'State',
                      active: effectiveState != null,
                      trailing: Icons.keyboard_arrow_down_rounded,
                      onTap: () => _pickOption(
                        title: 'State',
                        options: _stateFilters,
                        searchable: true,
                        selected: effectiveState ?? 'All',
                        onSelected: (v) {
                          // Picking anything here always wins from now on —
                          // clear the ambient toggle so it can't silently
                          // fight the explicit choice on the next rebuild.
                          ref
                              .read(collegeStateFilterProvider.notifier)
                              .set(false);
                          setState(
                            () => _explicitStateFilter = v == 'All' ? 'All' : v,
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primary,
                onRefresh: () => ref.refresh(universitiesListProvider.future),
                child: universitiesAsync.when(
                  loading: () => ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: const [
                      SkeletonCard(),
                      SkeletonCard(),
                      SkeletonCard(),
                    ],
                  ),
                  error: (err, _) => ListView(
                    children: [
                      EmptyState(
                        icon: Icons.wifi_off_rounded,
                        title: 'Could not load colleges',
                        message: 'Check your connection and pull to refresh.',
                        actionLabel: 'Retry',
                        onAction: () =>
                            ref.invalidate(universitiesListProvider),
                      ),
                    ],
                  ),
                  data: (universities) {
                    // A curated Degree filter narrows the list to the
                    // colleges that dataset returns — but only once it's
                    // loaded, so we don't briefly show a wrong (unfiltered)
                    // list. Show skeletons while that request is in flight.
                    if (curatedLoading &&
                        (degreeFilter != 'All' ||
                            specializationFilter != 'All')) {
                      return ListView(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        children: const [
                          SkeletonCard(),
                          SkeletonCard(),
                          SkeletonCard(),
                        ],
                      );
                    }
                    final curatedIds = curatedById.keys.toSet();

                    final filtered = universities.where((u) {
                      final q = _query.toLowerCase();
                      // Widened beyond just the name (2026-09-07 per
                      // feedback) so a district/city term like "basti" also
                      // finds colleges there — there's no dedicated
                      // "district" field on University, only city/state, so
                      // this is the closest real match without a new data
                      // source.
                      //
                      // Real bug found 2026-09-08, live-confirmed with the
                      // exact "Medical + Diploma + bast" case from a
                      // screenshot: for DNB/Diploma-granting hospitals the
                      // base `University.name`/`.city` are generic ("District
                      // Male Hospital", city null) with no district text at
                      // all — the district only shows up in the *curated*
                      // dataset's own richer `label`
                      // ("District Male Hospital, Basti, Uttar Pradesh",
                      // from GET /universities/curated) built for that
                      // specific stream+degree. So once a curated degree is
                      // picked, also match the query against that college's
                      // curated label, not just the flat University fields.
                      final matchesQuery =
                          q.isEmpty ||
                          u.name.toLowerCase().contains(q) ||
                          (u.city ?? '').toLowerCase().contains(q) ||
                          (u.district ?? '').toLowerCase().contains(q) ||
                          u.state.toLowerCase().contains(q) ||
                          (curatedKey != null &&
                              (curatedById[u.id]?.label.toLowerCase().contains(
                                    q,
                                  ) ??
                                  false));
                      final matchesStream =
                          effectiveStream == 'All' ||
                          u.stream == effectiveStream;
                      final matchesState =
                          effectiveState == null ||
                          u.state.toLowerCase() == effectiveState.toLowerCase();

                      final bool matchesDegree;
                      if (degreeFilter == 'All') {
                        matchesDegree = true;
                      } else if (curatedKey != null) {
                        matchesDegree = curatedIds.contains(u.id);
                      } else if (effectiveStream == 'Medical' &&
                          degreeFilter == 'MBBS') {
                        // The degree label is "MBBS" but University.levels
                        // still tags undergrad colleges "UG".
                        matchesDegree = u.levels.contains('UG');
                      } else {
                        // Non-curated non-Medical degree (Doctorate/Others,
                        // generic UG/PG) — the flat catalogue can't tell
                        // these apart, so stream+state is as far as we
                        // narrow. Better than hiding every college.
                        matchesDegree = true;
                      }

                      final bool matchesSpecialization;
                      if (specializationFilter == 'All') {
                        matchesSpecialization = true;
                      } else if (curatedKey != null &&
                          !(effectiveStream == 'Medical' &&
                              isDoctorateOrOthers)) {
                        matchesSpecialization =
                            curatedById[u.id]?.specializations.contains(
                              specializationFilter,
                            ) ??
                            false;
                      } else if (effectiveStream == 'Medical') {
                        // Also covers the Doctorate/Others carve-out above
                        // — specializationFilter there is now one of the
                        // flat kMedicalSpecializations values, which only
                        // ever lives on `University.specializations`, not
                        // the raw curated MD/MS program strings.
                        matchesSpecialization = u.specializations.contains(
                          specializationFilter,
                        );
                      } else {
                        matchesSpecialization = true;
                      }

                      return matchesQuery &&
                          matchesStream &&
                          matchesState &&
                          matchesDegree &&
                          matchesSpecialization;
                    }).toList();

                    // Top-rated colleges float to the top (same stable
                    // partition pattern as the Mentors tab's "call-available
                    // first" sort) — rated colleges first, best rating (then
                    // most reviews) descending, unrated ones after in their
                    // existing alphabetical order. Deliberately not
                    // `.sort()` (List.sort's stability isn't part of its
                    // documented contract).
                    final rated = filtered.where((u) => u.rating != null).toList()
                      ..sort((a, b) {
                        final byRating = b.rating!.compareTo(a.rating!);
                        if (byRating != 0) return byRating;
                        return b.reviewCount.compareTo(a.reviewCount);
                      });
                    final unrated = filtered
                        .where((u) => u.rating == null)
                        .toList();
                    filtered
                      ..clear()
                      ..addAll(rated)
                      ..addAll(unrated);

                    if (filtered.isEmpty) {
                      return ListView(
                        children: [
                          const SizedBox(height: 80),
                          EmptyState(
                            icon: Icons.school_rounded,
                            title: 'No colleges found',
                            message: effectiveState != null
                                ? 'No colleges listed in $effectiveState yet. Clear the state filter to see all colleges.'
                                : 'Try a different search or filter.',
                          ),
                        ],
                      );
                    }

                    return Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.xs,
                            AppSpacing.md,
                            AppSpacing.sm,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text.rich(
                              TextSpan(
                                style: const TextStyle(
                                  fontSize: AppFont.xs,
                                  color: AppColors.textSecondary,
                                ),
                                children: [
                                  TextSpan(
                                    text: '${filtered.length}',
                                    style: const TextStyle(
                                      fontWeight: AppFont.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: filtered.length == 1
                                        ? ' college found'
                                        : ' colleges found',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              0,
                              AppSpacing.md,
                              AppSpacing.xl,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (_, i) => UniversityCard(
                              university: filtered[i],
                              onTap: () => context.push(
                                '/colleges/detail',
                                extra: {
                                  'universitySlug': filtered[i].slug,
                                  'universityName': filtered[i].name,
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UniversityCard extends ConsumerWidget {
  const UniversityCard({
    super.key,
    required this.university,
    required this.onTap,
  });

  final University university;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = streamVisualFor(university.stream);

    return AppCard(
      onTap: onTap,
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Stream-tinted "thumbnail" — a colour + icon per stream
              // (see StreamVisual) instead of one generic grey building
              // icon, so a scanned list reads by field at a glance.
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: visual.tint,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                alignment: Alignment.center,
                child: streamGlyph(visual),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      university.name,
                      style: const TextStyle(
                        fontSize: AppFont.md,
                        fontWeight: AppFont.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (university.stream != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: visual.tint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              university.stream!.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: AppFont.extraBold,
                                letterSpacing: 0.3,
                                color: visual.color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            '·',
                            style: TextStyle(color: AppColors.textMuted),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            university.locationLabel,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: AppFont.xs,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    // Compact rating chip — replaces the old full review
                    // block (ring + category bars + tags + footer button)
                    // that used to render inline here, per approved mockup
                    // (2026-09-17): a scannable list card only needs an
                    // at-a-glance rating, not the whole breakdown. Tapping
                    // the card (unchanged) still opens the college detail
                    // screen, whose Overview tab shows the full summary.
                    // Same star/size/color convention as the Home "top
                    // mentors"/"top colleges" rails (home_screen.dart).
                    if (university.rating != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            '${university.rating!.toStringAsFixed(1)} (${university.reviewCount})',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: AppFont.semibold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _CollegeSaveButton(universityId: university.id),
            ],
          ),
        ],
      ),
    );
  }
}

class _CollegeSaveButton extends ConsumerWidget {
  const _CollegeSaveButton({required this.universityId});
  final String universityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedIdsAsync = ref.watch(savedCollegeIdsProvider);
    final isSaved = savedIdsAsync.value?.contains(universityId) ?? false;

    return IconButton(
      onPressed: () =>
          ref.read(savedCollegeIdsProvider.notifier).toggle(universityId),
      icon: Icon(
        isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        color: isSaved ? AppColors.error : AppColors.textMuted,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}

/// One filter control in the Discover top bar — either a plain toggle
/// (the state pill) or a sheet trigger (Stream / Degree / Specialization,
/// `trailing` set to a chevron). Active state uses the same filled-primary
/// look either way,
/// so a glance at the bar tells you what's currently narrowing the list.
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.trailing,
    this.activeColor = AppColors.primary,
    this.activeTint = AppColors.primaryLight,
  });

  final IconData? icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? trailing;

  /// Colour the pill takes on once it's active — defaults to brand green,
  /// overridden by the Stream pill with that stream's own colour (see
  /// [streamVisualFor]) so picking "Engineering" tints the pill amber, etc.
  final Color activeColor;
  final Color activeTint;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? activeTint : AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.full),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: Border.all(color: active ? activeTint : AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: active ? activeColor : AppColors.primary,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: AppFont.sm,
                  fontWeight: AppFont.semibold,
                  color: active ? activeColor : AppColors.textSecondary,
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 2),
                Icon(
                  trailing,
                  size: 16,
                  color: active ? activeColor : AppColors.textMuted,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
