import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:get/get.dart';
import 'package:printing/printing.dart';
import '../../../core/presentation/widgets/snackbar/custom_snackbar.dart';
import 'package:universal_document_viewer/universal_document_viewer.dart';
import 'package:universal_document_viewer/pdf.dart';

import '../../../core/data/repositories/app_settings_repository_impl.dart';
import '../../../core/data/repositories/recent_repository_impl.dart';
import '../../../core/domain/models/document_model.dart';
import '../../../core/domain/repositories/app_settings_repository.dart';
import '../../../core/domain/repositories/recent_repository.dart';
import '../../../core/presentation/controllers/base_controller.dart';
import '../../../core/presentation/controllers/document_interaction_controller.dart';
import '../../../core/presentation/controllers/reader_fullscreen.dart';
import '../../../core/presentation/controllers/reader_night_mode.dart';
import '../../../core/presentation/controllers/reader_preferences.dart';
import '../../../core/presentation/utils/state_status.dart';
import '../../../core/presentation/widgets/show_dialog/show_dialog.dart';
import 'pdf_password_dialog.dart';
import '../../ocr/data/ocr_result_store.dart';
import '../../ocr/ocr_progress.dart';
import '../../ocr/ocr_recognizers.dart';

/// Drives the PDF reader (BRD 9.10, ODF-011/012, ODF-008 for PDF).
///
/// Owns reading-position persistence itself: `DocumentInteractionController
/// .openDocument()` dispatches here without calling `markOpened()`, since a
/// bare call there would reset an existing position (see that method's own
/// comment). Favorite/Share/Open With are not reimplemented here - delegated
/// to the same shared [DocumentInteractionController] every other screen
/// uses, exactly like `FileInformationController` already does.
class PdfReaderController extends BaseController with ReaderFullscreen, ReaderNightMode {
  final DocumentModel document;
  final RecentRepository _recentRepository;
  final DocumentInteractionController _interactions;
  final AppSettingsRepository _settingsRepository;
  final OcrResultStore _ocrStore;

  PdfReaderController({
    required this.document,
    RecentRepository? recentRepository,
    DocumentInteractionController? interactions,
    AppSettingsRepository? settingsRepository,
    OcrResultStore? ocrStore,
    TextRecognizer? textRecognizer,
  })  : _ocrStore = ocrStore ?? OcrResultStore(),
        _recentRepository = recentRepository ?? RecentRepositoryImpl(),
        _interactions = interactions ?? Get.find<DocumentInteractionController>(),
        _settingsRepository = settingsRepository ?? AppSettingsRepositoryImpl() {
    pdf = PdfController(
      onPositionChanged: _onPositionChanged,
      passwordProvider: providePassword,
      textRecognizer: textRecognizer ?? OcrRecognizers.platform(),
    )..addListener(_mirror);
  }

  /// universal_document_viewer's PDF state: pages, layout, zoom, search, text layer.
  late final PdfController pdf;

  int get initialPageNumber => pdf.initialPageNumber;

  // Mirrors of the kit's state, for Obx widgets and tests.
  /// The document is open (search and thumbnails need it).
  final isReady = false.obs;
  final currentPage = 1.obs;
  final pageCount = 0.obs;
  final viewMode = PdfViewMode.continuous.obs;
  final hasTextLayer = RxnBool();

  /// The zoom on screen (1 is page width), so the zoom buttons can switch off at their limits.
  final zoom = 1.0.obs;

  void _mirror() {
    final ready = pdf.status == DocumentStatus.ready;
    if (ready && !isReady.value) unawaited(_restoreOcr());
    isReady.value = ready;
    currentPage.value = pdf.currentPage;
    pageCount.value = pdf.pageCount;
    viewMode.value = pdf.viewMode;
    hasTextLayer.value = pdf.hasTextLayer;
    zoom.value = pdf.zoom;
  }

  final showThumbnails = false.obs;

  /// Where a read of several pages is, for the banner; null when none runs.
  final ocrBatch = ValueNotifier<OcrBatch?>(null);
  bool _ocrCancelled = false;

  /// Whether the device can read text in pictures, so the menu offers it.
  bool get canExtractText => pdf.canRecognize;

  /// Gives back the pages read in an earlier visit, so a scan is not read again.
  Future<void> _restoreOcr() async {
    if (!pdf.canRecognize) return;
    final kept = await _ocrStore.load(document);
    if (isClosed) return;
    kept.forEach(pdf.restoreOcr);
  }

  /// Reads the text of [pages] (from 0) and keeps it. A page read before, or in a longer read one
  /// that has text of its own, is skipped. Returns the pages that gave text.
  Future<int> extractText(List<int> pages) async {
    if (ocrBatch.value != null || !pdf.canRecognize || pages.isEmpty) return 0;
    _ocrCancelled = false;
    final many = pages.length > 1;
    var done = 0;
    var withText = 0;
    try {
      for (final page in pages) {
        if (_ocrCancelled || isClosed) break;
        if (many) ocrBatch.value = OcrBatch(done: done, total: pages.length, current: page);
        final skip = many ? !await pdf.pageNeedsOcr(page) : pdf.ocrStatusOf(page) == PdfOcrStatus.done;
        if (!skip) {
          final found = await pdf.recognizePage(page);
          if (found) withText++;
          if (pdf.ocrStatusOf(page) == PdfOcrStatus.done && pdf.rotation == 0) {
            await _ocrStore.save(document, page, pdf.ocrLinesOf(page) ?? const []);
          }
        }
        done++;
      }
    } finally {
      ocrBatch.value = null;
    }
    return withText;
  }

  /// Stops [extractText] after the page being read.
  void cancelExtractText() {
    _ocrCancelled = true;
    final batch = ocrBatch.value;
    if (batch != null) pdf.cancelOcr(batch.current);
  }

  /// The page fills the whole window instead of the reading column ([ReaderSafeZone]); set by
  /// [fitWidth], for this reading session only.
  final fillWindow = false.obs;
  final isSearching = false.obs;

  /// Hides the app bar, toolbar and thumbnails (and Android's system bars) so
  /// the page fills the screen (UX-33). A tap on the page brings them back.

  /// Inverted page colours for reading in the dark (UX-33); remembered for
  /// all PDFs.
  Timer? _positionSaveDebounce;

  /// With "Restore last position" off, a position is saved only after the user has moved off the
  /// page the document opened on, so closing an untouched document keeps the stored one.
  bool _restore = true;
  bool _moved = false;
  bool _passwordPreviouslyWrong = false;

  @override
  void onInit() {
    super.onInit();
    _loadInitialPosition().then((_) {
      if (isClosed) return;
      unawaited(_loadDefaultViewMode());
      // The document opens on the restored page; PDFium reads the file.
      unawaited(pdf.loadFile(document.path));
    });
    _preferenceSync = ReaderPreferences.changes.listen(_onPreferenceChanged);
  }

  StreamSubscription<ReaderPreferenceChange>? _preferenceSync;

  /// Settings changed the default PDF mode while this reader is open (live sync): switch this
  /// PDF to it. Nothing happens when it already shows that mode.
  void _onPreferenceChanged(ReaderPreferenceChange change) {
    final value = change.value;
    if (change.preference != ReaderPreference.pdfContinuous || value is! bool) return;
    if ((pdf.viewMode == PdfViewMode.continuous) == value) return;
    pdf.toggleViewMode();
    if (pdf.pageCount < 1) return;
    _positionSaveDebounce?.cancel();
    unawaited(_savePosition());
  }

  @override
  AppSettingsRepository get readerSettings => _settingsRepository;

  @override
  void onFullscreenChanged(bool fullscreen) {
    if (fullscreen) showThumbnails.value = false;
  }

  /// Ctrl/Cmd+F: search needs the app bar, so fullscreen ends first.
  void searchFromShortcut() {
    setFullscreen(false);
    startSearching();
  }

  /// Esc: leave fullscreen, then close search, then the reader.
  void escape() {
    if (isFullscreen.value) {
      setFullscreen(false);
    } else if (isSearching.value) {
      stopSearching();
    } else {
      escapeReader();
    }
  }

  /// Toolbar zoom (UX-33), alongside pinch-to-zoom.
  bool get canZoomIn => zoom.value < pdf.maxZoom - 1e-9;
  bool get canZoomOut => zoom.value > pdf.minZoom + 1e-9;
  void zoomIn() => pdf.zoomIn();
  void zoomOut() => pdf.zoomOut();

  /// Fit width: the page fills the window's width. Pressed again while it already does, it goes back to
  /// the reading column. A narrow window has no column to leave, so there it only resets the zoom.

  /// Cmd/Ctrl+0: back to page width without touching the reading column.
  void resetZoom() => pdf.fitWidth();

  /// The table of contents (the PDF's bookmarks) and going to one of its entries.
  Future<List<OutlineEntry>> outline() => pdf.outline();
  void goToOutline(OutlineEntry entry) => pdf.goToOutlineEntry(entry);
  /// Rotate: turns every page a quarter turn (the file itself is not changed).
  void rotateClockwise() => unawaited(pdf.rotateClockwise());
  void rotateCounterclockwise() => unawaited(pdf.rotateCounterclockwise());

  /// PageUp / PageDown / Home / End.
  void previousPage() => unawaited(jumpToPage((currentPage.value - 1).clamp(1, _lastPage)));
  void nextPage() => unawaited(jumpToPage((currentPage.value + 1).clamp(1, _lastPage)));
  void firstPage() => unawaited(jumpToPage(1));
  void lastPage() => unawaited(jumpToPage(_lastPage));
  int get _lastPage => pageCount.value < 1 ? 1 : pageCount.value;

  void fitWidth() {
    final alreadyFilling = fillWindow.value && pdf.zoom <= 1.01;
    fillWindow.value = !alreadyFilling;
    pdf.fitWidth();
  }

  /// Applies the default reading mode - the one last picked in the
  /// toolbar - only to a PDF with no remembered mode of its own (UX-19).
  Future<void> _loadDefaultViewMode() async {
    if (pdf.viewModeSettled) return;
    final continuous = await _settingsRepository.getDefaultContinuousScroll();
    pdf.applyDefaultViewMode(continuous ? PdfViewMode.continuous : PdfViewMode.horizontal);
  }

  Future<void> _loadInitialPosition() async {
    status.value = StateStatus.loading;
    _restore = await _settingsRepository.getRestoreReadingPosition();
    if (_restore) {
      final result = await _recentRepository.getPosition(document.id);
      result.fold((_) {}, pdf.restore);
    }
    status.value = StateStatus.success;
  }

  /// A page change saves 2 s later ([toggleViewMode] saves at once).
  void _onPositionChanged(ReadingPosition position) {
    if (!_moved && position['page_number'] != initialPageNumber) _moved = true;
    _positionSaveDebounce?.cancel();
    _positionSaveDebounce = Timer(const Duration(seconds: 2), _savePosition);
  }

  /// `page_count` feeds Home's reading-progress bar (UX-13); `view_mode`
  /// makes the mode per-document (UX-19).
  Future<void> _savePosition() async {
    if (!_restore && !_moved) return;
    await _recentRepository.markOpened(document.id, readingPosition: pdf.position);
  }

  Future<void> jumpToPage(int page) => pdf.jumpToPage(page);

  /// Switches this PDF's mode and makes it the default for PDFs opened
  /// later (the toolbar replaced Settings' default reading mode).
  void toggleViewMode() {
    pdf.toggleViewMode();
    final continuous = pdf.viewMode == PdfViewMode.continuous;
    unawaited(_settingsRepository.setDefaultContinuousScroll(continuous));
    ReaderPreferences.publish(ReaderPreference.pdfContinuous, continuous);
    if (pdf.pageCount < 1) return;
    _positionSaveDebounce?.cancel();
    unawaited(_savePosition());
  }

  void toggleThumbnails() => showThumbnails.value = !showThumbnails.value;

  void startSearching() => isSearching.value = true;

  void stopSearching() {
    isSearching.value = false;
    pdf.clearSearch();
  }

  void onSearchQueryChanged(String query) => pdf.search(query);
  void goToNextMatch() => pdf.nextMatch();
  void goToPrevMatch() => pdf.previousMatch();

  bool get isFavorite => _interactions.isFavorite(document.id);

  Future<void> toggleFavorite() => _interactions.toggleFavorite(document.id);

  Future<void> share() => _interactions.shareDocument(document);

  Future<void> openWith() => _interactions.openWithExternalApp(document);

  /// The system print dialog for the PDF file itself (Ctrl/Cmd+P and the "Print" menu item).
  Future<void> printDocument() async {
    if (!isReady.value) return;
    try {
      await Printing.layoutPdf(name: document.displayName, onLayout: (_) => File(document.path).readAsBytes());
    } on Object {
      CustomSnackbar.error('Could not print this file.', title: document.displayName);
    }
  }

  /// [PdfPasswordProvider]: the kit asks once per attempt (after trying no
  /// password) until this returns null or the password works. A cancelled
  /// dialog leaves the reader instead of showing an error for a choice the
  /// user already made.
  Future<String?> providePassword() async {
    final entered = await showAppDialog<String>(
      child: PdfPasswordDialog(showIncorrectHint: _passwordPreviouslyWrong),
    );
    _passwordPreviouslyWrong = true;
    if (entered == null) {
      exitReader();
    }
    return entered;
  }

  @override
  void onClose() {
    unawaited(_preferenceSync?.cancel());
    _positionSaveDebounce?.cancel();
    _interactions.readerClosedAfter(pdf.pageCount > 0 ? _savePosition() : null, documentId: document.id);
    _ocrCancelled = true;
    pdf.dispose();
    ocrBatch.dispose();
    super.onClose();
  }
}
