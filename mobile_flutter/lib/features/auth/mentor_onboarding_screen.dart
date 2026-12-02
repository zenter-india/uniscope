import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/network/profile_options_api.dart';
import '../../core/network/universities_api.dart';
import '../../core/network/users_api.dart';
import '../../core/network/verification_api.dart';
import '../../core/referrals/referral_nudges.dart';
import '../../core/theme/app_theme.dart';
import '../../state/auth_controller.dart';
import '../../widgets/app_widgets.dart';
import '../../widgets/primary_button.dart';
import '../profile/avatar_picker_panel.dart';
import '../profile/profile_options.dart';
import 'college_search_field.dart';
import 'onboarding_widgets.dart';

/// Post-signup wizard for MENTOR users — Basic Information → Location →
/// Current Status → College Details → Choose Your Avatar → identity
/// verification. Uniscope mentors span every academic stream now (not just
/// medical — see CLAUDE.md), so this collects a real name up front rather
/// than relying solely on an auto-generated pseudonym, and the old
/// Areas-of-Guidance step is gone: discovery now filters by `stream`
/// (college field of study) instead of a curated topic list.
///
/// Reached via RoleSelectionScreen -> ProfileSetupScreen (display name,
/// shared with aspirants) -> here. Ends by going straight home; there's
/// nothing left to collect.
///
/// The avatar step and the verification step each have their own "Skip for
/// now" — neither is mandatory, and both stay reachable later from Profile
/// (the pencil badge on the avatar, and the Verification screen).
class MentorOnboardingScreen extends ConsumerStatefulWidget {
  const MentorOnboardingScreen({super.key});

  @override
  ConsumerState<MentorOnboardingScreen> createState() =>
      _MentorOnboardingScreenState();
}

class _MentorOnboardingScreenState extends ConsumerState<MentorOnboardingScreen> {
  final _pageController = PageController();
  final _avatarPanelKey = GlobalKey<AvatarPickerPanelState>();
  int _step = 0;
  bool _saving = false;
  bool _verificationSubmitted = false;
  bool _ageConfirmed = false;

  final _fullNameController = TextEditingController();
  String? _gender;

  String? _state;
  final _stateOtherController = TextEditingController();
  String? _city;
  final _cityOtherController = TextEditingController();

  String? _universityId;
  final _collegeNameController = TextEditingController();
  bool _resolvingCollege = false;
  // The picked college's own specializations for this stream+degree (from
  // the curated search) — the Specialization field is scoped to this list,
  // matching the web MentorForm (a mentor picks from *their* college's real
  // programs, not a merged list across every college).
  List<String> _pickedSpecializations = const [];
  String? _stream;
  final _streamOtherController = TextEditingController();
  String? _degree;
  // Free-text degree when "Others" is picked — same as the aspirant wizard's
  // _qualificationOtherController. `_degree` itself stays 'Others' (the
  // curated-degree / specialization logic keys off that chip value); only
  // what's saved as the profile's qualification is the typed text.
  final _degreeOtherController = TextEditingController();
  // The degree came from an admin-approved chip, not typed under "Others":
  // `_degree` is still 'Others' with the name in [_degreeOtherController] (so
  // every downstream rule is unchanged), but the typing box is hidden and
  // nothing is re-submitted for approval.
  bool _degreeFromList = false;
  String? _specialization;
  final _specializationOtherController = TextEditingController();

  String? _currentStatus;
  String? _yearOfStudyLabel;
  final _graduationYearController = TextEditingController();
  bool _yearInfoPrivate = false;
  final Set<String> _languages = {};
  final _languagesOtherController = TextEditingController();
  final Set<String> _preferredTimings = {};

  DocumentType _docType = DocumentType.studentId;
  Uint8List? _imageBytes;

  static const _stepTitles = [
    'Basic Information',
    'Location',
    'College Details',
    'Current Status',
    'Choose Your Avatar',
    'Verify it\'s really you',
  ];
  static const _stepSubtitles = [
    'Core identity details.',
    'Your home state and city — not your college. We\'ll ask about that next.',
    'Your institution and degree.',
    'Are you still studying or graduated? How can aspirants reach you?',
    'Pick a look — you can always change this later from your profile.',
    'Help us confirm your college identity and build trust with aspirants.',
  ];

  @override
  void dispose() {
    _pageController.dispose();
    _fullNameController.dispose();
    _stateOtherController.dispose();
    _cityOtherController.dispose();
    _collegeNameController.dispose();
    _streamOtherController.dispose();
    _degreeOtherController.dispose();
    _specializationOtherController.dispose();
    _graduationYearController.dispose();
    _languagesOtherController.dispose();
    super.dispose();
  }

  /// Gates the Continue button per step — steps 0-3 collect the mandatory
  /// profile data every mentor needs before they're discoverable at all
  /// (see the "Skip is only offered on avatar/verification" comment below),
  /// so previously an empty Continue tap silently advanced with nothing
  /// saved. Step 4 (avatar) and step 5 (verification, already gated above)
  /// are unaffected.
  bool get _canContinue {
    switch (_step) {
      case 0:
        return _fullNameController.text.trim().isNotEmpty && _gender != null;
      case 1:
        return _state != null &&
            (_state != 'Other' ||
                _stateOtherController.text.trim().isNotEmpty) &&
            _city != null &&
            (_city != 'Other' || _cityOtherController.text.trim().isNotEmpty);
      case 2:
        final streamOk = _stream != null &&
            (_stream != 'Others' || _streamOtherController.text.trim().isNotEmpty);
        final degreeOk = _degree != null &&
            (_degree != 'Others' || _degreeOtherController.text.trim().isNotEmpty);
        final collegeOk = _collegeNameController.text.trim().isNotEmpty;
        final specializationOk = !_needsSpecialization || _specialization != null;
        return degreeOk && streamOk && collegeOk && specializationOk;
      case 3:
        final statusOk = _currentStatus == 'Currently Studying'
            ? _yearOfStudyLabel != null
            : _currentStatus == 'Graduated'
                ? int.tryParse(_graduationYearController.text.trim()) != null
                : false;
        final languagesOk = _languages.isNotEmpty &&
            (!_languages.contains('Others') ||
                _languagesOtherController.text.trim().isNotEmpty);
        return statusOk && languagesOk && _preferredTimings.isNotEmpty;
      default:
        return true;
    }
  }

  /// Backend curated key for the picked stream+degree, or null when the
  /// combination has no per-college dataset — drives both the curated
  /// College picker (district in the label) and the Specialization options.
  String? get _curatedDegree => curatedDegreeKey(_stream, _degree);

  /// `level` for the *general* (non-curated) college search.
  String? get _collegeLevel {
    if (_stream == 'Medical' && _degree == 'MBBS') return 'UG';
    if (_stream == 'Dental' && _degree == 'BDS') return 'UG';
    return null;
  }

  /// Specialization shows for any non-undergraduate degree, in ANY field of
  /// interest — never for MBBS/BDS/plain UG. Previously also required a
  /// real curated/stream-wide data source behind it, which silently hid the
  /// field for streams with no such dataset (Arts & Humanities, Commerce &
  /// Business, Design, a free-typed "Others" stream), matching the same
  /// device report fixed on the aspirant wizard's equivalent getter.
  /// Whether real options exist now only decides *how* the field renders —
  /// see the render site below, which falls back to a plain free-text field
  /// when the list would otherwise be empty.
  bool get _needsSpecialization {
    if (_degree == null ||
        _degree == 'MBBS' ||
        _degree == 'BDS' ||
        _degree == 'UG') {
      return false;
    }
    return true;
  }

  /// Real bug fix (ported from web/components/MentorForm.tsx's own
  /// shouldFetchMedicalStreamWideSpecialization): Doctorate/Others used to
  /// show only the static kMedicalSpecializations list, which despite its
  /// name only ever reflected MD/MS-shaped specialties -- real DNB/
  /// Diploma/DM-MCh specializations were never in it, so the field
  /// effectively showed just "the MD list". Doctorate/Others now merges
  /// that static list with the real, data-driven union across every one
  /// of Medical's curated degrees (streamWideSpecializationsProvider).
  bool get _needsMedicalStreamWideSpecialization =>
      _stream == 'Medical' && (_degree == 'Doctorate' || _degree == 'Others');

  /// Specialization options — mirrors the web MentorForm:
  ///  * Medical Doctorate/Others: the static/stream-wide Medical list (their
  ///    specialty isn't tied to one MD/MS program).
  ///  * every other curated degree (MD/MS, DNB, Diploma, DM/MCh, MDS,
  ///    B.Tech, …): the **picked college's own** programs for this degree
  ///    (`_pickedSpecializations`), falling back to the degree-wide union
  ///    only when that college has none recorded yet.
  List<String> _specializationOptions() {
    if (_needsMedicalStreamWideSpecialization) {
      final curatedDegrees = kCuratedDegreesForStream['Medical']!;
      final fetched = ref.watch(
        streamWideSpecializationsProvider(
          (stream: 'Medical', curatedDegrees: curatedDegrees),
        ),
      );
      return {...kMedicalSpecializations, ...fetched.value ?? const []}.toList()
        ..sort();
    }
    if (_curatedDegree != null) {
      if (_pickedSpecializations.isNotEmpty) {
        return [..._pickedSpecializations]..sort();
      }
      // Picked college has no mapped programs for this degree — show the
      // degree-wide union so the mentor still has something to pick.
      return _curatedDegreeWideOptions();
    }
    if (needsStreamWideSpecialization(_stream, _degree)) {
      // No curated key for Doctorate/Others itself (e.g. Dental has one
      // only for MDS) — union across every curated degree the stream does
      // have, same mechanism as Medical's stream-wide list above.
      final curatedDegrees = kCuratedDegreesForStream[_stream]!;
      return ref
              .watch(streamWideSpecializationsProvider(
                (stream: _stream!, curatedDegrees: curatedDegrees),
              ))
              .value ??
          const [];
    }
    return const [];
  }

  /// Every specialization known anywhere for the picked stream+curated
  /// degree — always watched (not just when the picked college has no
  /// specializations of its own) so it's ready to widen the Specialization
  /// field's search once the mentor starts typing. Mirrors web
  /// MentorForm.tsx's `allSpecializationsForDegree`: the field defaults to
  /// showing only the picked college's own programs, but a search should
  /// still surface a real specialization their college's curated data just
  /// isn't mapped to yet — otherwise it silently rejects a specialization
  /// that's valid but only recorded against some other college.
  List<String> _curatedDegreeWideOptions() {
    if (_curatedDegree == null) return const [];
    return ref
            .watch(specializationsForDegreeProvider(
              (stream: _stream!, degree: _curatedDegree!),
            ))
            .value ??
        const [];
  }

  String get _resolvedCity => _city == 'Other' ? _cityOtherController.text.trim() : (_city ?? '');

  String? get _resolvedState => _state == 'Other'
      ? (_stateOtherController.text.trim().isEmpty
          ? null
          : _stateOtherController.text.trim())
      : _state;

  void _goTo(int step) {
    setState(() => _step = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _next() {
    if (_step == 2) {
      // College Details — resolve the typed/picked college to a real row,
      // then move on to Current Status. The profile isn't saved until the
      // end of Current Status (it collects year-of-study / languages /
      // availability that also need to go in the same updateProfile call).
      _resolveCollege();
      return;
    }
    if (_step == 3) {
      _saveProfile();
      return;
    }
    if (_step == 4) {
      _continueFromAvatar();
      return;
    }
    if (_step == 5) {
      _submitVerification();
      return;
    }
    _goTo(_step + 1);
  }

  /// Step back one page — every field's value lives in this State, so
  /// going back to fix something doesn't lose the rest of the wizard.
  void _back() {
    if (_step == 0 || _saving || _resolvingCollege) return;
    _goTo(_step - 1);
  }

  /// Leaving the College Details step (index 2) — if the typed college name
  /// wasn't picked from the search suggestions, resolve it (find-or-create)
  /// to a real University row now (verification later needs one). Then
  /// advance to Current Status; the profile save happens at the end of that
  /// step. See UniversitiesApi.findOrCreate.
  Future<void> _resolveCollege() async {
    if (_universityId == null) {
      setState(() => _resolvingCollege = true);
      try {
        final university = await ref.read(universitiesApiProvider).findOrCreate(
              name: _collegeNameController.text.trim(),
              state: _resolvedState ?? '',
              city: _resolvedCity,
              stream: _stream == 'Others' ? _streamOtherController.text.trim() : _stream,
            );
        if (!mounted) return;
        setState(() {
          _universityId = university.id;
          _resolvingCollege = false;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() => _resolvingCollege = false);
        showAppSnackBar(context, 'Could not save your college: $e');
        return;
      }
    }
    _goTo(3);
  }

  /// Best-effort persist of whatever the user picked — non-fatal, since
  /// the avatar step is optional and a failed save here shouldn't block
  /// the wizard (they can always redo it later from Profile).
  Future<void> _continueFromAvatar() async {
    final config = _avatarPanelKey.currentState?.currentConfig;
    if (config != null) {
      try {
        await ref.read(usersApiProvider).updateAvatarConfig(config);
      } catch (_) {
        // Ignored — see doc comment above.
      }
    }
    _goTo(5);
  }

  /// Skips the avatar step without saving anything — the random avatar
  /// assigned at signup stays as-is. Just advances; doesn't end the wizard.
  void _skipAvatar() => _goTo(5);

  void _skip() {
    if (!mounted) return;
    ref.read(authControllerProvider.notifier).clearNeedsOnboarding();
    ref.read(referralJustOnboardedProvider.notifier).mark();
    context.go('/home');
  }

  int? _yearOfStudyValue() {
    if (_yearOfStudyLabel == null) return null;
    final index = kYearsOfStudy.indexOf(_yearOfStudyLabel!);
    return index == -1 ? null : index + 1;
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    try {
      final resolvedStream = _stream == 'Others' &&
              _streamOtherController.text.trim().isNotEmpty
          ? _streamOtherController.text.trim()
          : _stream;
      final resolvedDegree = _degree == 'Others' &&
              _degreeOtherController.text.trim().isNotEmpty
          ? _degreeOtherController.text.trim()
          : _degree;
      await ref.read(usersApiProvider).updateProfile(
            realName: _fullNameController.text.trim().isEmpty
                ? null
                : _fullNameController.text.trim(),
            gender: _gender,
            state: _resolvedState,
            city: _resolvedCity.isEmpty ? null : _resolvedCity,
            qualification: resolvedDegree,
            specialization: _needsSpecialization ? _specialization : null,
            stream: resolvedStream,
            yearOfStudy: _currentStatus == 'Currently Studying'
                ? _yearOfStudyValue()
                : null,
            graduationYear: _currentStatus == 'Graduated'
                ? int.tryParse(_graduationYearController.text.trim())
                : null,
            yearInfoPrivate: _yearInfoPrivate,
            languages: _languages
                .map((l) => l == 'Others' ? _languagesOtherController.text.trim() : l)
                .where((l) => l.isNotEmpty)
                .toList(),
            availableDays: _preferredTimings.toList(),
          );
      _queueCustomDegree();
      _queueSpecializationSuggestion();
      if (!mounted) return;
      setState(() => _saving = false);
      _goTo(4);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnackBar(context, 'Could not save: $e');
    }
  }

  /// Admin-approved custom degrees for the chosen stream (empty for the
  /// free-typed "Others" stream, offline, or an older backend).
  List<String> _approvedDegrees({bool watch = false}) {
    final stream = _stream;
    if (stream == null || !kCustomDegreeStreams.contains(stream)) {
      return const [];
    }
    final provider = approvedDegreesProvider(stream);
    return (watch ? ref.watch(provider) : ref.read(provider)).asData?.value ??
        const [];
  }

  /// The mentor's specialization for THEIR college, when the college's own
  /// list doesn't have it: sent to an admin, and once approved it is added to
  /// that college's list (and a college they typed is published), so the next
  /// person who picks the college sees it. A new college has no list yet, so
  /// whatever its first mentor picks or types is suggested. Skipped for
  /// Doctorate/Others in Medical, whose list is not the college's own.
  /// Fire-and-forget: never blocks or fails onboarding.
  void _queueSpecializationSuggestion() {
    if (!_needsSpecialization || _needsMedicalStreamWideSpecialization) return;
    if (!shouldSuggestCollegeSpecialization(
      specialization: _specialization,
      universityId: _universityId,
      degreeKey: _curatedDegree,
      collegeList: _pickedSpecializations,
    )) {
      return;
    }
    unawaited(
      ref
          .read(profileOptionsApiProvider)
          .submitSpecialization(
            universityId: _universityId!,
            degree: _curatedDegree!,
            name: _specialization!,
          )
          .catchError((Object _) {}),
    );
  }

  /// A degree typed under "Others" that isn't a known/approved one yet goes to
  /// an admin; once approved it shows up as a chip for everyone next time. If
  /// the mentor typed a stream of their own, it is sent under "Others" with
  /// that stream name, and the admin picks the real stream.
  /// Fire-and-forget: never blocks or fails onboarding.
  void _queueCustomDegree() {
    if (_degree != 'Others' || _degreeFromList) return;
    final stream = _stream;
    if (stream == null) return;
    final text = _degreeOtherController.text;
    if (!isNewCustomDegree(
      stream: stream,
      text: text,
      base: degreesForStream(stream),
      approved: _approvedDegrees(),
    )) {
      return;
    }
    final typedStream = stream == 'Others'
        ? _streamOtherController.text.trim()
        : null;
    unawaited(
      ref
          .read(profileOptionsApiProvider)
          .submitDegree(stream: stream, name: text, requestedStream: typedStream)
          .catchError((Object _) {}),
    );
  }

  // The card said "Take picture to upload" but only ever opened the
  // gallery — ImageSource.camera was never wired up, so there was no way
  // to actually take a picture ("camera is not opening", per report).
  // Now offers both explicitly.
  Future<void> _pickImage() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      imageQuality: 70,
      maxWidth: 1600,
    );
    // Read via XFile.readAsBytes (works on web, iOS, Android) rather than
    // wrapping in dart:io's File — that stub throws "Unsupported operation:
    // _Namespace" the moment anything tries to read it on Flutter web.
    if (picked != null) {
      final bytes = await picked.readAsBytes();
      setState(() => _imageBytes = bytes);
    }
  }

  // Age-confirmation gate before the wizard's final submission — matches
  // the aspirant wizard's own _finish(), which asks at its last step
  // rather than partway through (previously asked right after Current
  // Status, one step too early since Avatar/Verify still followed it).
  Future<void> _submitVerification() async {
    if (_universityId == null || _imageBytes == null) return;
    if (!_ageConfirmed) {
      if (!await showAgeConfirmationDialog(context)) return;
      if (!mounted) return;
      _ageConfirmed = true;
    }
    setState(() => _saving = true);
    try {
      final base64Image = base64Encode(_imageBytes!);
      await ref.read(verificationApiProvider).submit(
            universityId: _universityId!,
            documentType: _docType,
            documentBase64: base64Image,
          );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _verificationSubmitted = true;
      });
    } on AlreadySubmittedException {
      // A request is already on file (a retry / double-tap after the first
      // attempt landed, or one created earlier — e.g. from the website
      // enrollment form). Same outcome the user wanted: show the
      // "Verification Submitted" screen, not an error.
      if (!mounted) return;
      setState(() {
        _saving = false;
        _verificationSubmitted = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final text = e.toString();
      showAppSnackBar(
        context,
        'Could not submit: ${text.startsWith('Exception: ') ? text.substring('Exception: '.length) : text}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_verificationSubmitted) {
      return _SubmittedScreen(onContinue: () {
        ref.read(authControllerProvider.notifier).clearNeedsOnboarding();
        ref.read(referralJustOnboardedProvider.notifier).mark();
        context.go('/home');
      });
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text('Step ${_step + 1} of ${_stepTitles.length}'),
        automaticallyImplyLeading: false,
        // Back arrow from step 2 on — return to an earlier step to fix
        // something without restarting the wizard.
        leading: _step > 0
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: (_saving || _resolvingCollege) ? null : _back,
              )
            : null,
      ),
      body: PopScope(
        // Android system-back / edge swipe steps back through the wizard
        // instead of dropping out of onboarding entirely.
        canPop: _step == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: SafeArea(
        child: Column(
          children: [
            OnboardingProgressBar(step: _step, total: _stepTitles.length),
            Expanded(
              child: PageView(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  OnboardingStepScaffold(
                    title: _stepTitles[0],
                    subtitle: _stepSubtitles[0],
                    children: [
                      const OnboardingFieldLabel('Full Name'),
                      TextFormField(
                        controller: _fullNameController,
                        onChanged: (_) => setState(() {}),
                        decoration:
                            const InputDecoration(hintText: 'Enter your full name'),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      const Text(
                        'Real name stays private. Aspirants only see your display name.',
                        style: TextStyle(fontSize: AppFont.xs, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const OnboardingFieldLabel('Gender'),
                      OnboardingSingleChipGroup(
                        options: kGenders,
                        selected: _gender,
                        onSelect: (v) => setState(() => _gender = v),
                      ),
                    ],
                  ),
                  OnboardingStepScaffold(
                    title: _stepTitles[1],
                    subtitle: _stepSubtitles[1],
                    children: [
                      const OnboardingFieldLabel('State'),
                      OnboardingDropdown(
                        value: _state,
                        hint: 'Select your state',
                        options: kIndianStates,
                        // The district list depends entirely on which state
                        // this is, so a city picked under the old state
                        // almost never makes sense under the new one.
                        onChanged: (v) => setState(() {
                          _state = v;
                          _city = null;
                          _cityOtherController.clear();
                          if (v != 'Other') _stateOtherController.clear();
                        }),
                      ),
                      if (_state == 'Other') ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _stateOtherController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              hintText: 'Enter your state'),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      const OnboardingFieldLabel('City'),
                      OnboardingDropdown(
                        value: _city,
                        hint: _state == null ? 'Select a state first' : 'Select your city',
                        enabled: _state != null,
                        options: [...?kStateDistricts[_state], 'Other'],
                        onChanged: (v) => setState(() => _city = v),
                      ),
                      if (_city == 'Other') ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _cityOtherController,
                          onChanged: (_) => setState(() {}),
                          decoration:
                              const InputDecoration(hintText: 'Enter your city'),
                        ),
                      ],
                    ],
                  ),
                  OnboardingStepScaffold(
                    title: _stepTitles[2],
                    subtitle: _stepSubtitles[2],
                    // Field order: Stream -> Degree -> College -> Specialization
                    // (Degree options and the College/Specialization data are
                    // all stream-specific, so Stream has to be answered first;
                    // each field appears once the one before it is answered).
                    children: [
                      const OnboardingFieldLabel('Stream / Field'),
                      OnboardingSingleChipGroup(
                        options: kStreamOptions,
                        selected: _stream,
                        // Switching streams invalidates whichever college
                        // was picked/typed for the previous one, and the
                        // previously chosen degree/specialization may no
                        // longer be a valid option for the new stream.
                        onSelect: (v) => setState(() {
                          _stream = v;
                          _universityId = null;
                          _collegeNameController.clear();
                          _pickedSpecializations = const [];
                          _degree = null;
                          _degreeOtherController.clear();
                          _degreeFromList = false;
                          _specialization = null;
                          _specializationOtherController.clear();
                        }),
                      ),
                      if (_stream == 'Others') ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _streamOtherController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                              hintText: 'Tell us your field of study'),
                        ),
                      ],
                      if (_stream != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        const OnboardingFieldLabel('Degree'),
                        OnboardingSingleChipGroup(
                          // Degrees earlier users typed under "Others" and an
                          // admin approved appear here, just before "Others".
                          options: degreeChipOptions(
                            degreesForStream(_stream),
                            _approvedDegrees(watch: true),
                          ),
                          selected: _degreeFromList
                              ? _degreeOtherController.text
                              : _degree,
                          // The curated college dataset is degree-specific
                          // (MD/MS vs Diploma vs DM/MCh), so a college picked
                          // under the old degree may not exist under the new
                          // one — clear it, same as the web MentorForm.
                          onSelect: (v) => setState(() {
                            final base = degreesForStream(_stream);
                            final custom = approvedDegreeMatching(
                              v,
                              base,
                              _approvedDegrees(),
                            );
                            if (custom != null) {
                              // An approved custom degree: same as typing it
                              // under "Others".
                              _degree = 'Others';
                              _degreeOtherController.text = custom;
                              _degreeFromList = true;
                            } else {
                              // Leaving a list pick (or any non-Others chip)
                              // clears the text; re-tapping "Others" while
                              // typing keeps what was typed.
                              if (v != 'Others' || _degreeFromList) {
                                _degreeOtherController.clear();
                              }
                              _degree = v;
                              _degreeFromList = false;
                            }
                            _universityId = null;
                            _collegeNameController.clear();
                            _pickedSpecializations = const [];
                            _specialization = null;
                            _specializationOtherController.clear();
                          }),
                        ),
                        // "Others" needs somewhere to say what — same as the
                        // Field-of-study "Others" box above and the aspirant
                        // wizard's own "Enter your qualification" field.
                        if (_degree == 'Others' && !_degreeFromList) ...[
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            controller: _degreeOtherController,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                                hintText: 'Enter your degree'),
                          ),
                        ],
                      ],
                      if (_degree != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        const OnboardingFieldLabel('College'),
                        CollegeSearchField(
                          key: ValueKey('${_stream}_$_degree'),
                          initialText: _collegeNameController.text,
                          initialUniversityId: _universityId,
                          stream: _stream == 'Others'
                              ? _streamOtherController.text.trim()
                              : _stream,
                          curatedDegree: _curatedDegree,
                          level: _collegeLevel,
                          onPick: (universityId, text, specs) => setState(() {
                            _universityId = universityId;
                            _collegeNameController.text = text;
                            _pickedSpecializations = specs;
                            _specialization = null;
                          _specializationOtherController.clear();
                          }),
                        ),
                      ],
                      // Specialization appears once a college has been
                      // entered (picked → its own programs scope the
                      // options; free-typed → the degree-wide union) —
                      // matches the web MentorForm's "Select a college first".
                      if (_needsSpecialization &&
                          _collegeNameController.text.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        const OnboardingFieldLabel('Specialization'),
                        Builder(
                          builder: (context) {
                            final options = _specializationOptions();
                            // No curated/stream-wide data at all for this
                            // field of interest (e.g. Arts & Humanities,
                            // Commerce & Business, Design, a free-typed
                            // "Others" stream) — a plain free-text field
                            // beats hiding Specialization entirely, per
                            // device report.
                            if (options.isEmpty) {
                              return TextFormField(
                                controller: _specializationOtherController,
                                onChanged: (v) => setState(
                                  () => _specialization =
                                      v.trim().isEmpty ? null : v.trim(),
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Enter your specialization',
                                ),
                              );
                            }
                            return OnboardingSearchableField(
                              value: _specialization,
                              hint: 'Select specialization',
                              bypassExample: kSpecializationBypassExample,
                              options: options,
                              // Only meaningful for the "picked college's
                              // own list" case above — search widens
                              // beyond it. The stream-wide branches
                              // already show the full union by default,
                              // so there's nothing to widen.
                              widenedOptions: _curatedDegree != null
                                  ? _curatedDegreeWideOptions()
                                  : null,
                              onChanged: (v) =>
                                  setState(() => _specialization = v),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                  OnboardingStepScaffold(
                    title: _stepTitles[3],
                    subtitle: _stepSubtitles[3],
                    children: [
                      OnboardingSingleChipGroup(
                        options: kCurrentStatuses,
                        selected: _currentStatus,
                        onSelect: (v) => setState(() => _currentStatus = v),
                      ),
                      if (_currentStatus == 'Currently Studying') ...[
                        const SizedBox(height: AppSpacing.md),
                        const OnboardingFieldLabel('Year of Study'),
                        OnboardingSingleChipGroup(
                          options: kYearsOfStudy,
                          selected: _yearOfStudyLabel,
                          onSelect: (v) => setState(() => _yearOfStudyLabel = v),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OnboardingToggle(
                          value: _yearInfoPrivate,
                          onChanged: (v) => setState(() => _yearInfoPrivate = v),
                          label: 'Keep my year of study private',
                          hint:
                              'When on, this stays anonymous and isn\'t shown publicly on your profile.',
                        ),
                      ],
                      if (_currentStatus == 'Graduated') ...[
                        const SizedBox(height: AppSpacing.md),
                        const OnboardingFieldLabel('Year of Graduation'),
                        TextFormField(
                          controller: _graduationYearController,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: 'e.g. 2023'),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OnboardingToggle(
                          value: _yearInfoPrivate,
                          onChanged: (v) => setState(() => _yearInfoPrivate = v),
                          label: 'Keep my graduation year private',
                          hint:
                              'When on, this stays anonymous and isn\'t shown publicly on your profile.',
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      const OnboardingFieldLabel('Preferred Languages'),
                      OnboardingChipGroup(
                        options: kLanguageOptions,
                        selected: _languages,
                        onToggle: (option, value) => setState(() {
                          if (value) {
                            _languages.add(option);
                          } else {
                            _languages.remove(option);
                          }
                        }),
                      ),
                      if (_languages.contains('Others')) ...[
                        const SizedBox(height: AppSpacing.sm),
                        TextFormField(
                          controller: _languagesOtherController,
                          onChanged: (_) => setState(() {}),
                          decoration:
                              const InputDecoration(hintText: 'Enter language'),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      const OnboardingFieldLabel(
                        'Preferred Timing (choose up to 2)',
                      ),
                      OnboardingChipGroup(
                        options: kTimeSlots,
                        selected: _preferredTimings,
                        // Capped at 2 — a mentor picking a wide spread of
                        // half-hour slots read as noise to aspirants rather
                        // than a real commitment; two keeps it a genuine,
                        // scannable promise.
                        maxSelections: 2,
                        onToggle: (option, value) => setState(() {
                          if (value) {
                            _preferredTimings.add(option);
                          } else {
                            _preferredTimings.remove(option);
                          }
                        }),
                      ),
                    ],
                  ),
                  OnboardingStepScaffold(
                    title: _stepTitles[4],
                    subtitle: _stepSubtitles[4],
                    expandedChild: StickyPreviewAvatarPicker(
                        panelKey: _avatarPanelKey,
                        initialGenderText: _gender,
                        startFromFirstOption: true),
                  ),
                  OnboardingStepScaffold(
                    title: _stepTitles[5],
                    subtitle: _stepSubtitles[5],
                    children: [
                      const OnboardingFieldLabel('Document type'),
                      DropdownButtonFormField<DocumentType>(
                        initialValue: _docType,
                        isExpanded: true,
                        items: DocumentType.values
                            .map((d) => DropdownMenuItem(value: d, child: Text(d.label)))
                            .toList(),
                        onChanged: (d) => setState(() => _docType = d ?? _docType),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const OnboardingFieldLabel('College ID'),
                      const Text(
                        'We\'ll need a clear photo of your valid college ID.',
                        style: TextStyle(
                          fontSize: AppFont.xs,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      InkWell(
                        onTap: _pickImage,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: Container(
                          height: 160,
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            border: Border.all(color: AppColors.border),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: _imageBytes == null
                              ? const Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_photo_alternate_rounded,
                                          size: 32, color: AppColors.textMuted),
                                      SizedBox(height: AppSpacing.xs),
                                      Text('Take picture to upload',
                                          style: TextStyle(
                                              fontSize: AppFont.xs,
                                              color: AppColors.textSecondary)),
                                      Text('JPEG, PNG, formats upto 25 MB.',
                                          style: TextStyle(
                                              fontSize: AppFont.xs,
                                              color: AppColors.textMuted)),
                                    ],
                                  ),
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(AppRadius.md),
                                  child: Image.memory(_imageBytes!, fit: BoxFit.cover,
                                      width: double.infinity),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl, 0, AppSpacing.xl, AppSpacing.xl),
              child: Column(
                children: [
                  PrimaryButton(
                    label: _step == 5 ? 'Submit for Verification' : 'Continue',
                    loading: _saving || _resolvingCollege,
                    enabled: _step == 5
                        ? (_universityId != null && _imageBytes != null)
                        : _canContinue,
                    onPressed: _next,
                  ),
                  // Skip is only offered on the avatar and identity-
                  // verification steps — steps 0-3 collect the basic
                  // profile data every mentor needs before they can be
                  // discovered at all, so skipping those isn't meaningful
                  // the way skipping avatar/verification (both still
                  // reachable later from Profile) is.
                  if (_step == 4) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: _saving ? null : _skipAvatar,
                      child: const Text(
                        'Skip for now',
                        style: TextStyle(fontSize: AppFont.sm, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                  if (_step == 5) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton(
                      onPressed: _saving ? null : _skip,
                      child: const Text(
                        'Skip for now',
                        style: TextStyle(fontSize: AppFont.sm, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _SubmittedScreen extends StatelessWidget {
  const _SubmittedScreen({required this.onContinue});
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 88,
                height: 88,
                decoration: const BoxDecoration(
                  color: AppColors.primaryLight,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(Icons.verified_rounded,
                    size: 44, color: AppColors.primary),
              ),
              const SizedBox(height: AppSpacing.xl),
              const Text(
                'Verification Submitted!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFont.xxl,
                  fontWeight: AppFont.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Your college ID has been submitted for review. We\'ll notify you once your mentor profile has been verified.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppFont.sm,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              PrimaryButton(label: 'Go to Home', onPressed: onContinue),
            ],
          ),
        ),
      ),
    );
  }
}
