# UNI-41 feature archive

Branch `archive/uni-41-all-features` keeps everything built for the Home
community feed (UNI-41), including features that were later removed from the
screens. The full pre-removal state is also tagged `uni-41/before-polish`
(commit `6269bb0`).

## In this branch (current look)
- Post and story fonts (Classic, Modern, Neon, Typewriter, Strong) and a size
  bar with per-word sizes (`mobile_flutter/lib/features/home/feed/rich_text.dart`).
- Neat card layout (centred short text, even scale-down for long text).
- Small reaction picker, new Uniscope wordmark, single Refer & Earn card.
- Story composer, avatar options, profile hero.

## Removed from the screens (how to get each back)
Restore any file's old version with
`git show uni-41/before-polish:<path> > <path>` (or `git checkout
uni-41/before-polish -- <path>`), then re-wire it.

| Feature | Where it lives in `uni-41/before-polish` | Status here |
|---|---|---|
| Profile "Scope" checklist card (steps ring) | `mobile_flutter/lib/features/profile/profile_home_screen.dart` (`scopeSteps`, `ProfileScopeCard`) | Widget `ProfileScopeCard` / `ScopeStep` still in `profile_scope_card.dart`; the Profile screen no longer shows it |
| "For you today" question suggestion strip on Home | `mobile_flutter/lib/features/home/feed/home_feed.dart` | Removed from the screen; backend `daily-questions.ts` still exists |
| Bottom Refer card on Home (aspirant and mentor) | `home_screen.dart`, `mentor_landing_screen.dart` | Removed; one Refer & Earn card now sits at the top |
| Lens compose button, compose menu and compose bar | `mobile_flutter/lib/features/home/feed/compose_fab.dart` (`LensFab`, `showComposeMenu`, `ComposeBar`) | Removed in favour of the pencil in the header |
| S / M / L post size buttons | `scope_composer.dart`, `scope_post.dart` (`PostSize`) | Replaced by the size bar |
| Large reaction picker | `scope_post_card.dart` | Replaced by the small picker |

## Also saved here: Myth or Reality card and the redesigned Profile page
These were built for UNI-41 but taken out of the app before release (the
original Profile page was kept). They only ever existed in the working tree,
never in git history, so they are stored in this branch.

**Ready to use, compiled and tested (not wired into any screen):**
- `mobile_flutter/lib/features/home/feed/myth_reality.dart` - the "Myth or
  Reality?" card for the top of Home: one statement a day (India time), guess
  Myth or Reality, see the answer and a short reason, streak of days kept on
  the phone. `MythRealityCard` is the widget.
- `mobile_flutter/test/myth_reality_test.dart` - its 8 tests (pass).
- `mobile_flutter/lib/features/profile/profile_page_parts.dart` - the
  redesigned Profile page pieces: `ProfileHeader`, `NextStepCard`, `MoneyCard`,
  `UpcomingCallCard`, `ProfileTabs` (My posts / Saved), the menu sheet and the
  legal row.

**Snapshots of changed screens (not compiled, for reference):**
`docs/uni-41-deferred/files/...` holds the versions of `home_feed.dart`,
`home_cards.dart`, `mentor_stories.dart`, `profile_home_screen.dart` and
`home_feed_features_test.dart` that used the features above, and
`docs/uni-41-deferred/patches/changes-vs-HEAD-6269bb0.patch` is their diff
against `uni-41/before-polish`. These predate the font / size / story-card work,
so merge by hand rather than copying over the current files.

**To use later:** add `const MythRealityCard()` at the top of `HomeFeed`
(`home_feed.dart`), and swap `profile_home_screen.dart` to build its page from
`profile_page_parts.dart` (see the snapshot for the wiring).
