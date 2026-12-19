# CR-ROADMAP-BATCH1: decision-free roadmap items

Status: DONE (2026-12-19), merged to `main` and pushed. Kit row-counter fix released in Kit 0.5.1 (published 2026-12-19 with owner approval); app moved to `^0.5.1`.
Request: user, 2026-12-18, "add these to road map" then "start developing", after the gap review in CR-READER-ROADMAP (G1-G8).
Scope rule: only items that need no product decision (no ⚖) and no Kit publish. ⚖ items stay in the roadmap until the owner decides.

## Work packages (parallel agents, one worktree each)
- WP-1 Repo hygiene (G1, G6 packaging): restore CI workflow (analyze + test on push/PR); README facts (analytics/Crashlytics disclosure, newest release); stale work-item statuses (P1 Clear cache, CR-OPENREADER-UX phases, roadmap "Where things stand" Settings line); Linux `.desktop` MimeType adds xlsm/tsv; Inno installer label lists them.
- WP-2 Find and position fixes (A1): Shift+Enter goes to previous match in every reader; spreadsheet row counter counts the first fully visible row; Word continuous shows 100% when the document fits on one screen. Kit changes, if needed, go on Kit branch `fix/reader-a1`.
- WP-3 Library sorting (G4): sort by file type in Browse/Recents; sort Favorites with the same sort options.
- WP-4 File information (G2): created date (where the platform reports it), page/sheet/slide count, author/title from document properties.

## Not in this batch (need owner decisions)
Bookmarks/highlights/notes, print beyond PDF, TTS, LICENSE choice, default-app prompt, phone tabs, separate windows, list/grid toggle and Browse "show all files" design, offline-vs-Firebase, G8 link follow-ups, code signing (credentials).

## Verification
Each WP: `flutter analyze` clean, `flutter test` passing, new tests for new behaviour. Merge to `main` locally after review; no push or release without the owner.

## Outcome (2026-12-19)
- WP-1 `ac30ff9`: CI restored (no stated reason for the 8f1b297 deletion); README privacy/release/CI/tech-stack facts; work-item statuses; xlsm/tsv on Linux and in the installer label. Found, not fixed: `agentic/data/project-context/modules/app.yaml` is invalid YAML at line 47 (pre-existing).
- WP-3 `b6fddc4`: "File type" sort (format A-Z, then name A-Z; BRD names no secondary order), shared `DocumentSortChip`, Favorites sort (default stays most recently favorited). Chosen sort is not persisted in Browse or Favorites (as before); ⚖ whether to remember it.
- WP-4 `3f8c440`: File information shows PDF page count, xlsx sheet count, pptx slide count, docx/xlsx/pptx title and author. Created date omitted (no creation time in Dart's FileStat; unreliable on Android). PDF title/author need a Kit API. `archive` moved to dependencies. Docs still saying these fields are unavailable: TASK-007, P1 TECH-SPEC, TECH-SPEC-P3 UX-24 (superseded by this CR).
- WP-2 `15e8bf8` (app) + Kit `83d2ff6`: Shift+Enter previous match via shared `ReaderSearchField`; sheet row counter counts the first fully visible row (Kit fix; app reads `location`); Word continuous 100% was already fixed in Kit `3af5710` (regression test added).
- Final: app `flutter analyze` clean, 978 tests pass (against local Kit); Kit format/analyze clean, 574 tests pass.
