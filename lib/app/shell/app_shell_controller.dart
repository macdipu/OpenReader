import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/domain/models/document_category.dart';
import '../../features/favorites/presentation/favorites_controller.dart';
import '../../features/browse/presentation/browse_controller.dart';
import '../../features/home/presentation/home_controller.dart';
import '../../features/workspace/presentation/workspace_controller.dart';
import '../../core/presentation/utils/platform_info.dart';
import '../../features/settings/presentation/default_app_dialog.dart';
import '../../features/settings/presentation/settings_controller.dart';
import '../../core/presentation/utils/logger.dart';
import '../../services/platform_integration/desktop_open_files.dart';
import '../../services/platform_integration/incoming_intent_service.dart';
import '../../services/platform_integration/launch_arguments.dart';
import '../../services/utilities/access_recheck.dart';
import '../../services/utilities/shared_copy_store.dart';
import '../../core/presentation/utils/storage_access_flow.dart';
import '../../services/utilities/app_update_service.dart';
import '../../services/utilities/storage_access_service.dart';
import '../../core/presentation/widgets/snackbar/custom_snackbar.dart';

class AppShellController extends GetxController with WidgetsBindingObserver {
  static const homeIndex = 0;
  static const filesIndex = 1;
  static const favoritesIndex = 2;

  /// Settings is a page of the shell on wide windows (sidebar and open tabs stay put); phones push a route.
  static const settingsIndex = 3;

  final RxInt currentIndex = homeIndex.obs;

  static const _sidebarKey = 'shell_sidebar_extended';

  /// The user's choice for the sidebar: true expanded, false the icon rail, null (never chosen)
  /// follows the window width. Remembered between launches.
  final sidebarPref = RxnBool();

  /// Whether the sidebar shows labels, given what the window width alone would pick.
  bool sidebarExtended({required bool auto}) => sidebarPref.value ?? auto;

  /// The [<] / [>] button and Ctrl+B.
  Future<void> toggleSidebar({required bool auto}) async {
    sidebarPref.value = !sidebarExtended(auto: auto);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sidebarKey, sidebarPref.value!);
  }

  Future<void> _loadSidebarPref() async {
    final prefs = await SharedPreferences.getInstance();
    sidebarPref.value = prefs.getBool(_sidebarKey);
  }

  final IncomingIntentService _incomingIntentService;
  final StorageAccessService _storageAccess;

  AppShellController({
    IncomingIntentService? incomingIntentService,
    StorageAccessService? storageAccess,
  }) : _incomingIntentService =
           incomingIntentService ?? IncomingIntentService(),
       _storageAccess = storageAccess ?? StorageAccessService.instance;

  @override
  void onInit() {
    super.onInit();
    // BRD §7.7 / TASK-009: by the time the shell exists, onboarding/storage
    // access has already been resolved, so it's safe to start listening for
    // an incoming file here.
    unawaited(_loadSidebarPref());
    unawaited(_incomingIntentService.init());
    // Clean up copies of other apps' files (CR-FILE-RELOCATE) after the first frame. A copy under an
    // hour old is never removed, so this cannot take a file that is being opened.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await SharedCopyStore().prune();
      } catch (e) {
        AppLogger.warning('[COPIES] clean-up failed: $e');
      }
    });
    _openLaunchFiles();
    WidgetsBinding.instance.addObserver(this);
    // After the first frame, so the sheet has a navigator to open on.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(AppUpdateService.instance.checkForUpdate()),
    );
    // Wide windows bring back the tabs from the last session (enabled is set by the shell on its first build).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!Get.isRegistered<WorkspaceController>()) return;
      final workspace = Get.find<WorkspaceController>();
      if (workspace.enabled) unawaited(workspace.restore());
    });
  }

  /// Storage access can change while the app is in the background (the
  /// user granted it from system settings after "Grant Access" sent them
  /// there, or revoked it) - nothing else re-checks it (UX-18).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_recheckStorageAccess());
  }

  final _accessRecheck = AccessRecheck();

  /// What the screens show (Home's view of access; true when it is not there yet).
  bool get _shownAccess =>
      !Get.isRegistered<HomeController>() ||
      Get.find<HomeController>().hasAccess.value;

  /// Checks at once and again over the next seconds (a grant can reach the app late), stopping when
  /// the result differs from what was shown before.
  Future<void> _recheckStorageAccess() {
    final before = _shownAccess;
    if (before) {
      // Access was already granted: one check catches a revocation; the delayed ones only wait for
      // a late grant.
      _accessRecheck.cancel();
      return _reloadForAccess();
    }
    var latest = before;
    return _accessRecheck.run(
      check: () async => latest = await _reloadForAccess(),
      changed: () => latest != before,
      isClosed: () => isClosed,
      // The user went to grant access and came back by a route that never finished the request
      // (on some phones the system page's toolbar arrow lands on the app-info page first): the
      // guidance the request flow would have shown comes here instead, once.
      onSettled: () {
        if (StorageAccessAttempt.takeRecent())
          showStorageAccessGuidance(_storageAccess);
      },
    );
  }

  Future<bool> _reloadForAccess() async {
    final access = await _storageAccess.hasAccess();
    if (Get.isRegistered<HomeController>()) {
      final home = Get.find<HomeController>();
      if (home.hasAccess.value != access) unawaited(home.load());
    }
    if (Get.isRegistered<BrowseController>()) {
      final files = Get.find<BrowseController>();
      if (files.hasAccess.value != access) unawaited(files.load());
    }
    return access;
  }

  /// Desktop: a file passed on the command line when the app was launched.
  void _openLaunchFiles() {
    final files = LaunchArguments.take();
    if (files.isNotEmpty) {
      unawaited(_incomingIntentService.handlePath(files.first));
    } else {
      // Not when the app was just launched to read a file.
      unawaited(maybePromptDefaultApp());
    }
    if (PlatformInfo.isMacOS || PlatformInfo.isWindows)
      unawaited(_listenForForwardedFiles());
  }

  /// Files handed to the running app: macOS delivers "Open With" / double-clicked files as Apple
  /// Events (at launch and while running), and on Windows a second launch forwards its files to
  /// this window instead of opening another one. With tabs on, every file opens as a tab;
  /// otherwise only the first, as a screen of its own.
  Future<void> _listenForForwardedFiles() async {
    void open(List<String> paths) {
      if (paths.isEmpty) return;
      final tabs =
          Get.isRegistered<WorkspaceController>() &&
          Get.find<WorkspaceController>().enabled;
      for (final path in tabs ? paths : [paths.first]) {
        unawaited(_incomingIntentService.handlePath(path));
      }
    }

    open(await DesktopOpenFiles.listen(open));
  }

  /// "Open file" - lets desktop users read a document outside the scanned
  /// folders (and phones one outside shared storage).
  Future<void> pickAndOpenFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: DocumentCategory.supportedExtensions,
    );
    final path = result?.files.single.path;
    if (path != null) await _incomingIntentService.handlePath(path);
  }

  /// A file is being dragged over the window (desktop drop target, UX-34).
  final isDraggingFile = false.obs;

  /// Files dropped onto the window (ADR-OPENREADER-desktop-drop): the first
  /// one goes through the same open path as "Open file" and launch arguments,
  /// so format checks and messages are shared.
  Future<void> openDroppedPaths(List<String> paths) async {
    isDraggingFile.value = false;
    if (paths.isEmpty) return;
    await _incomingIntentService.handlePath(paths.first);
    if (paths.length > 1)
      CustomSnackbar.info('Opened the first of ${paths.length} files.');
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _accessRecheck.cancel();
    _incomingIntentService.dispose();
    super.onClose();
  }

  void changeTab(int index) {
    currentIndex.value = index;
    // Settings shows what the readers last saved (night mode, text size, ...).
    if (index == settingsIndex && Get.isRegistered<SettingsController>()) {
      unawaited(Get.find<SettingsController>().reload());
    }
    // Home / Browse / Library replace the open documents on screen; the tabs stay open.
    if (Get.isRegistered<WorkspaceController>())
      Get.find<WorkspaceController>().hide();
    // Belt-and-suspenders reload on tab select: verified on a real device
    // that FavoritesController's own `ever(...favoriteIds...)` reactive
    // subscription (favorites_controller.dart) does not reliably pick up a
    // favorite toggled from a different screen (e.g. Files' context menu)
    // once the Favorites tab has already been visited once this session —
    // the database write succeeds but the tab keeps showing its old list
    // until this. Root cause in the reactive chain itself wasn't isolated
    // further; reloading on every tab-select is small and guaranteed
    // correct regardless of it.
    if (index == favoritesIndex) {
      Get.find<FavoritesController>().load();
    }
    // Same reasoning as above, for Home's Recent Documents/Continue Reading
    // list: Favorites' History tab clears via its own RecentRepository
    // call without notifying Home's separate `recentDocuments` list, which would otherwise show a
    // stale (already-deleted) history until the app restarts.
    if (index == homeIndex) {
      Get.find<HomeController>().load();
    }
  }

  /// Home's "See All": Library tab, History sub-tab (UX-09 - the only
  /// reading-history screen now).
  void openHistory() {
    changeTab(favoritesIndex);
    Get.find<FavoritesController>().showHistory();
  }

  /// Switches to the Browse tab (Home's "Browse files").
  void openBrowse() => changeTab(filesIndex);

  /// Search screen's "Search on device": Browse tab, searching the folder
  /// it's in (or all storage) for [query].
  void searchOnDevice(String query) {
    openBrowse();
    unawaited(Get.find<BrowseController>().searchSubfolders(query));
  }
}
