# CR-ROADMAP-BATCH1: decision-free roadmap items

Status: IN_PROGRESS (started 2026-12-18)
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
