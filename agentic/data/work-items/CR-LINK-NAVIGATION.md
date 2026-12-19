# CR-LINK-NAVIGATION: bookmarks, hyperlinks and contents navigation in every reader

Status: DONE (2026-12-19). Released in Kit 0.5.1 on pub.dev (owner approved the publish); OpenReader moved to `^0.5.1`. Binding verified against ffigen output (identical).
Owner of change: universal_document_viewer (Kit). All link handling lives in the Kit; OpenReader only consumes it.
Kit branch: `fix/link-navigation`, merged to Kit `main` and released as 0.5.1 (tag `v0.5.1`). Base: Kit 0.5.0.

## Request
User, 2026-12-18: "check all document bookmarks, hyperlinks, other things work as expected or not", then "fix all", using multiple agents.

## Audit (2026-12-18, read-only, 3 agents, key findings spot-checked in code)
- PDF: outline and GoTo/named-destination links work; scheme-less URIs, tel:, launch errors, untitled bookmarks, destination offset, triple-click-follows-link, non-ASCII URIs, link cursor broken/missing.
- Word: external links, HYPERLINK fields, footnotes, outline work; block-level bookmarks dropped, case-sensitive names, sub/superscript links untappable, every link forced blue/underlined, recognizer pile-up, paged jump off by a page, silent jump give-up, footnote-from-endnote, unquoted `\l`, outline includes header/footer headings.
- Excel: external and `Sheet!A1` links work; failed internal links silent, defined names/column refs unsupported, case-sensitive sheet names, r:id+location dropped, HYPERLINK() missing. CSV: no URL links.
- PowerPoint: no hyperlinks at all. Markdown: `#anchor`/footnote links dead; outline in Preview switches to Code; `# C#`, setext, raw markup, fence bugs. Plain text: no URL detection.

## Scope decisions
In: every bug/missing link feature above, fixed in the Kit, with tests.
Out (need owner decision): app-side saved page bookmarks (new feature); opening relative file links (`other.md`, GoToR); Excel 3-tap link flow; PowerPoint outline for untitled slides.

## Work packages (parallel agents, one Kit worktree each)
- WP-0 shared helper `lib/src/common/document_links.dart` (normalize + open + failure SnackBar) and `DocumentViewerStrings.linkCouldNotOpen`. DONE, test `test/document_links_test.dart`.
- WP-1 PDF, WP-2 Word, WP-3 Excel/CSV, WP-4 Markdown, WP-5 PowerPoint + plain text. DONE 2026-12-18; merged into Kit `fix/link-navigation` (uncommitted), worktrees removed. Kit CHANGELOG has an "Unreleased" entry listing the additive API.

## Verification (2026-12-18)
- Kit: `flutter analyze` no issues; `flutter test` 556 passed (PDFium engine tests ran, none skipped).
- OpenReader against local Kit (git-ignored `pubspec_overrides.yaml`; it must repeat pubspec.yaml's dependency_overrides because it replaces them): `flutter test` 953 passed; `flutter analyze` 54 issues, identical to the baseline against published 0.5.0 (none new). `pubspec.lock` left at the published resolution.
- Not done: manual check on a device with real files.

## Review round (2026-12-18)
Four independent reviewers (PDF+shared, Word, sheets, Markdown/PPTX/text): no high-severity bugs. 2 medium (sheet selection clamped to data while jump wasn't; Markdown preview outline matching wrong duplicate/nested heading) and ~17 low findings, all fixed with tests by three fixer agents plus the shared-helper fixes (bare host with port; `100@1.25` treated as e-mail).
After fixes: `dart format --set-exit-if-changed .` clean (CI enforces it; 6 files were unformatted, now fixed), `flutter analyze` no issues, `flutter test` 572 passed, changed-line coverage 95% (922/966), `flutter pub publish --dry-run` only warns about the uncommitted tree. OpenReader: 953 tests passed, analyzer 54 pre-existing issues (test files and analysis_options only).
Closed 2026-12-19: regenerated `pdfium_bindings.g.dart` with `dart run tool/pdfium/ffigen.dart` (LLVM installed via winget, ffigen 23, Dart 3.14); the output is identical to the hand-added `FPDFDest_GetLocationInPage` binding released in 0.5.1, so no Kit change.

## Remaining
1. Owner review of the Kit diff; commit on `fix/link-navigation` when the owner asks.
2. Device check of the formats in OpenReader.
3. Kit release (next version, e.g. 0.6.0): needs the owner's explicit approval before `pub publish`.
4. OpenReader: raise the constraint to the published version, `flutter pub get`, test, release.
Follow-ups needing owner decision: saved page bookmarks, relative file links / GoToR, Excel 3-tap link flow, untitled slides in PowerPoint outline, footnote marks in Word outline titles.
