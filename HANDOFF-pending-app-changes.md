# Uniscope app: pending changes handoff (2026-12-11)

Branch: `handoff/pending-app-changes`, cut from `origin/staging` at `34a01cd`.
It holds everything the other sessions had built but not committed: three
sets of work that were sitting uncommitted in three separate working folders.
Pull this branch, run the app, and carry on from the "To do" list at the end.

Nothing here has been seen on a phone yet. Nothing is merged into staging.

## How to pick it up

```powershell
git fetch origin
git checkout handoff/pending-app-changes
cd mobile_flutter
flutter pub get
flutter test
```

Backend: run `npm install` at the repo root, then in `backend/` set any
`DATABASE_URL` and run `npx prisma generate` (it never connects) before
`npx tsc --noEmit` or `npx jest`.

## What is in this branch (done, written, tested in code)

### A. Home header polish (from the "refer" session)

Files: `home_header.dart`, `home_feed.dart`, `compose_fab.dart`,
`mentor_stories.dart`, `mentor_landing_screen.dart`, `mentor_list_screen.dart`,
`university_list_screen.dart`, `refer_home_card.dart`, `app_widgets.dart`,
`assets/logo/uniscope_wordmark.png`.

- "Uniscope" at the top centre of Home is the lettering from the photo
  (`assets/logo/uniscope_wordmark.png`, widget `UniscopeWordmark`). A later
  round of feedback was applied (graduation cap over the left arm of the U,
  plain "o" on the baseline, full-length "p"). The image was last updated
  after that feedback, but nobody has checked it on a phone.
- The "Calls" toggle chip is removed from the Home header and added to the
  Discover and Mentors app bars (mentor accounts only), copying the Sessions one.
- Pen icon: no circle any more, plain outlined pen, 44px tap area.
- Bell and pen are the same size (`kHomeHeaderIconSize = 26`).
- "Stories" and "All mentors" headings are a little smaller.
- One-time walkthrough of posts and stories on Home (`home_walkthrough.dart`,
  mounted from `home_feed.dart`, shown once per user). Tests:
  `home_walkthrough_test.dart`, `home_header_test.dart`.

### B. Feed cards, stories and the compose menu (from the "feed/homepage" session, UNI-41)

Files: `scope_post_card.dart`, `mentor_stories.dart`, `compose_fab.dart`,
`scope_comments_sheet.dart`, `story_reply.dart`, `story_reply_card.dart`,
`chat_thread_view.dart`, `chat_api.dart`, `home_screen.dart`, plus backend
chat and community files.

- Every Home feed card is one fixed near-square size (height 1.05 x width) for
  all post types. Text shrinks to fit, the coloured card runs edge to edge, and
  the Home feed margin is 10px. Tests: `feed_card_fixed_test.dart`.
- The pen on Home drops down the post types (Insight, Ask, Tip, Poll) over a
  dimmed screen. The plain pen icon from section A sits on top of this.
- Story replies and reactions in chat. New columns `story_post_id` and
  `story_reaction` on `chat_messages`. Backend: `chat.service.ts`,
  `chat.controller.ts`, `send-message.dto.ts`, `story.constants.ts`.
  Tests: `story_reply_test.dart`, `chat.service.story.spec.ts`, and new cases in
  `chat.controller.spec.ts`.
- Blocked-words list updated on both backend and app (`blocked-words*`,
  `blocked_words_test.dart`).

### C. Composer rework (from the composer subagent)

Files: `scope_composer.dart`, `story_composer.dart`, `rich_text.dart`,
`scope_post.dart`, `ink_picker.dart`, backend `community.service.ts`,
`community.dto.ts`, `rich-marks.ts`, admin `community/types.ts`.

- The text card preview is pinned at the top of the create-post sheet and the
  story composer, so formatting changes show live with the keyboard open.
  Tests: `composer_pinned_preview_test.dart`.
- Bold and rich-text marks handled in the composer, the post card and on the
  server (`rich-marks.ts` plus spec). Tests: `composer_bold_test.dart`,
  `post_bold_look_test.dart`, `rich_text_test.dart`.

### Merge note

Three sets of changes were built from the same staging commit and overlapped in
four files: `compose_fab.dart`, `mentor_stories.dart`, `scope_composer.dart`,
`community.service.ts`. Git merged all except `compose_fab.dart`, which I
resolved by hand: the dropdown menu from B plus the plain pen icon from A.
Worth a look on a phone, because that file is where the two met.

## Checks run on this branch

- `flutter analyze`: 0 errors (42 infos, none new in kind).
- `flutter test`: 288 passed, 0 failed.
- Backend `npx jest src/modules/chat src/modules/community`: 56 passed.
- Backend `tsc --noEmit`: clean except one error that is already on staging
  (`msg91-otp.provider.spec.ts`). I also renamed a test helper property in
  `chat.controller.spec.ts` (`chatService` -> `mocks`) because it broke typing.

Not checked: any of this on a real phone, an APK build, the admin build,
live backend calls.

## Watch out for (read before merging)

1. Database migration `20261210150000_chat_message_story_reply` adds two
   nullable columns. It is additive and safe. But the staging backend now
   points at the production Supabase database, and the backend runs
   `prisma migrate deploy` on every deploy. So merging this branch into
   staging applies the migration to the real database the moment staging
   deploys.
2. The app version is still `1.2.3+47`. Bump it (use `scripts/release_android.sh`)
   before any store upload.
3. PR 154 (the Insights admin page) is still on hold and is not in this branch.

## To do (not built yet)

1. **My posts and Saved posts as two-square-tiles-per-row.** Mockup was shown
   and the user had not yet said go. Each tile is square, long text fades out
   at the bottom, tap opens the full post, type label top left, menu top right,
   counts at the bottom, poll shows top choices. The Home feed stays as it is.
   Needs a new branch from staging.
2. **Highlight button as a toggle** in `scope_composer.dart`. Today it wraps
   already highlighted words again, giving `**should work* better*` and stray
   stars. Make it remove the highlight on highlighted words and highlight only
   the selected words on part of a phrase.
3. **Same fixed card on the other screens.** Only the Home feed uses the new
   near-square card. The composer preview, "My posts", "Saved" and the share
   image still use the old layout. Poll cards with many options leave little
   room for the question, so check one on a phone.
4. Look at everything above on a real phone (Android first), especially:
   the wordmark, the header icons, the pen menu, the fixed cards, story replies,
   the pinned composer preview with the keyboard open.
5. Release steps still open: Play Console `USE_FULL_SCREEN_INTENT` declaration,
   version bump, report/block on feed posts for Apple review, iOS build and
   submission, `ANDROID_DATA_ONLY_PUSH` only after users have the new build.

## Where the original work lives

These folders still hold the uncommitted originals, in case something looks
wrong on the branch:

- `C:\uniscope\wt-photo` (A, session "refer")
- `C:\uniscope\wt-uni41` (B, session "feed/homepage")
- `C:\uniscope\uniscope\.claude\worktrees\agent-ade18a05ec456982d` (C)
