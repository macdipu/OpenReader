import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/presentation/theme/theme_extensions.dart';
import '../../core/presentation/utils/screen_utils.dart';
import '../../res/routes/app_routes.dart';
import '../../features/favorites/presentation/favorites_view.dart';
import '../../features/browse/presentation/browse_controller.dart';
import '../../features/browse/presentation/browse_view.dart';
import '../../features/home/presentation/home_view.dart';
import 'app_shell_controller.dart';
import '../../core/presentation/widgets/fold_aware_sub_screen.dart';
import '../../features/workspace/presentation/workspace_controller.dart';
import '../../features/workspace/presentation/workspace_view.dart';
import '../../features/settings/presentation/settings_view.dart';
import 'desktop_sidebar.dart';

import 'package:desktop_drop/desktop_drop.dart';

import '../../core/presentation/utils/platform_info.dart';
import '../../core/presentation/widgets/app_shortcuts.dart';

/// Adaptive shell: Home / Files / Favorites (BRD 9.3). Phones get the bottom
/// navigation bar; wider windows (tablets, desktop) get a side navigation rail
/// with Open file / Settings actions, and the page content is capped
/// to a readable width. Settings is a pushed route (AppRoutes.settings), not a
/// tab - on phones it is reached via the gear icon in Home's app bar.
///
/// Bottom bar follows DESIGN_SPEC.md "BottomNavBar": 80dp, hairline top
/// border, active destination gets a pill-shaped highlight behind icon+label.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<AppShellController>();
    final wide = context.usesSideNav;
    final workspace = Get.find<WorkspaceController>()..enabled = wide;

    final pages = Obx(
      () => IndexedStack(
        index: controller.currentIndex.value,
        children: const [
          HomeView(),
          BrowseView(),
          FavoritesView(),
          SettingsView(embedded: true),
        ],
      ),
    );

    final scaffold = Scaffold(
      body: wide
          ? Row(
              children: [
                // Full screen in a tab hides the sidebar as well.
                Obx(() {
                  final hide =
                      workspace.chromeHidden.value &&
                      workspace.visible.value &&
                      workspace.tabs.isNotEmpty;
                  if (hide) return const SizedBox.shrink();
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DesktopSidebar(
                        controller: controller,
                        extended: controller.sidebarExtended(
                          auto: context.isExpandedScreen,
                        ),
                        onToggle: () => controller.toggleSidebar(
                          auto: context.isExpandedScreen,
                        ),
                      ),
                      VerticalDivider(width: 1, color: context.outlineVariant),
                    ],
                  );
                }),
                // A hinge or fold splits the window: keep the pages on one side of it.
                Expanded(
                  child: FoldAwareSubScreen(
                    child: Obx(() {
                      // Open documents (tabs, side by side) replace the pages while they are shown;
                      // both stay mounted so neither loses its state.
                      final showWorkspace =
                          workspace.visible.value && workspace.tabs.isNotEmpty;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Offstage(
                            offstage: showWorkspace,
                            child: TickerMode(
                              enabled: !showWorkspace,
                              // Home is a workspace (list pane and inspector) that fills the window;
                              // the other pages keep a readable width.
                              child: ContentConstraint(
                                maxWidth:
                                    controller.currentIndex.value ==
                                        AppShellController.homeIndex
                                    ? double.infinity
                                    : ScreenUtils.maxContentWidth,
                                child: pages,
                              ),
                            ),
                          ),
                          if (workspace.tabs.isNotEmpty)
                            Offstage(
                              offstage: !showWorkspace,
                              child: TickerMode(
                                enabled: showWorkspace,
                                child: const WorkspaceView(),
                              ),
                            ),
                        ],
                      );
                    }),
                  ),
                ),
              ],
            )
          : pages,
      bottomNavigationBar: wide
          ? null
          : Obx(
              () => _AppNavBar(
                currentIndex: controller.currentIndex.value,
                onTap: controller.changeTab,
              ),
            ),
    );

    // Tab shortcuts only act while open documents are on screen. They live here, above both the
    // pages and the workspace, so they work whichever widget last held keyboard focus.
    void whenWorkspaceShown(void Function() action) {
      if (wide && workspace.visible.value && workspace.tabs.isNotEmpty)
        action();
    }

    final shell = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
            whenWorkspaceShown(() {
              final id = workspace.activeId;
              if (id != null) workspace.close(id);
            }),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
          if (wide)
            unawaited(controller.toggleSidebar(auto: context.isExpandedScreen));
        },
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
          if (wide)
            unawaited(controller.toggleSidebar(auto: context.isExpandedScreen));
        },
        const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
            whenWorkspaceShown(workspace.next),
        const SingleActivator(
          LogicalKeyboardKey.tab,
          control: true,
          shift: true,
        ): () =>
            whenWorkspaceShown(workspace.previous),
        const SingleActivator(
          LogicalKeyboardKey.backslash,
          control: true,
        ): () =>
            whenWorkspaceShown(workspace.toggleSplit),
      },
      child: AppShortcuts(
        onOpenFile: controller.pickAndOpenFile,
        onSearch: () => Get.toNamed(AppRoutes.search),
        onOpenSettings: () => openSettingsShortcut(
          wide: wide,
          currentRoute: Get.currentRoute,
          changeTab: controller.changeTab,
          push: Get.toNamed,
        ),
        child: wide ? scaffold : _backToHome(controller, scaffold),
      ),
    );
    if (!PlatformInfo.isDesktop) return shell;
    // Desktop: drop a file onto the window to open it (UX-34).
    return DropTarget(
      onDragEntered: (_) => controller.isDraggingFile.value = true,
      onDragExited: (_) => controller.isDraggingFile.value = false,
      onDragDone: (details) =>
          controller.openDroppedPaths([for (final f in details.files) f.path]),
      child: Stack(
        children: [
          shell,
          Obx(
            () => controller.isDraggingFile.value
                ? const _DropOverlay()
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Narrow layouts: Back on Browse or Favorites goes to Home first; on Home it leaves the app.
Widget _backToHome(AppShellController controller, Widget child) => Obx(
  () => ShellBackScope(
    index: controller.currentIndex.value,
    browseCanGoUp:
        Get.isRegistered<BrowseController>() &&
        Get.find<BrowseController>().canGoUp,
    onGoHome: () => controller.changeTab(AppShellController.homeIndex),
    child: child,
  ),
);

/// The narrow shell's Back handling (see [backGoesToHome]). A PopScope deeper in the tree (Browse's
/// folder up) is told of the same Back and keeps priority through [browseCanGoUp].
class ShellBackScope extends StatelessWidget {
  final int index;
  final bool browseCanGoUp;
  final VoidCallback onGoHome;
  final Widget child;

  const ShellBackScope({
    super.key,
    required this.index,
    required this.browseCanGoUp,
    required this.onGoHome,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final goesHome = backGoesToHome(index: index, browseCanGoUp: browseCanGoUp);
    return PopScope(
      canPop: !goesHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && goesHome) onGoHome();
      },
      child: child,
    );
  }
}

/// Shown while a file is dragged over the window.
class _DropOverlay extends StatelessWidget {
  const _DropOverlay();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          color: context.scrim.withValues(alpha: 0.4),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
            decoration: BoxDecoration(
              color: context.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.secondary, width: 2),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.file_open_outlined, color: context.secondary),
                const SizedBox(width: 12),
                Text('Drop to open', style: context.titleMedium),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _AppNavBar({required this.currentIndex, required this.onTap});

  static const _items = shellDestinations;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.surfaceContainerLowest,
        border: Border(top: BorderSide(color: context.outlineVariant)),
      ),
      child: SafeArea(
        child: SizedBox(
          height: context.scaledExtent(64),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < _items.length; i++)
                _NavItem(
                  icon: _items[i].icon,
                  activeIcon: _items[i].activeIcon,
                  label: _items[i].label,
                  selected: currentIndex == i,
                  onTap: () => onTap(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.secondary : context.onSurfaceVariant;
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? context.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                color: color,
                size: 22,
                semanticLabel: '',
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Text(
                  label,
                  style: context.labelMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What Ctrl/Cmd+, does. The wide shell shows Settings as a tab; the narrow one pushes the route,
/// but not again when it is already on top (pressing it twice must not stack Settings).
void openSettingsShortcut({
  required bool wide,
  required String currentRoute,
  required void Function(int index) changeTab,
  required void Function(String route) push,
}) {
  if (wide) {
    changeTab(AppShellController.settingsIndex);
  } else if (currentRoute != AppRoutes.settings) {
    push(AppRoutes.settings);
  }
}

/// Whether the system Back on the narrow shell should switch to Home: from Browse (unless Browse is
/// deeper than its roots or showing search results, where Back goes up a folder first) and from
/// Favorites. On Home, and anywhere else, Back is left alone.
bool backGoesToHome({required int index, required bool browseCanGoUp}) {
  if (index == AppShellController.favoritesIndex) return true;
  return index == AppShellController.filesIndex && !browseCanGoUp;
}
