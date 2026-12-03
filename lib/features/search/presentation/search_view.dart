import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

import '../../../core/presentation/utils/screen_utils.dart';
import '../../../core/domain/models/document_category.dart';
import '../../../core/presentation/controllers/document_interaction_controller.dart';
import '../../../core/presentation/theme/theme_extensions.dart';
import '../../../core/presentation/utils/file_size_formatter.dart';
import '../../../core/presentation/utils/state_status.dart';
import '../../../core/presentation/widgets/document/document_list_tile.dart';
import '../../../core/presentation/widgets/empty/common_empty_view.dart';
import '../../../core/presentation/widgets/loading_view/loading_view.dart';
import '../../file_information/presentation/file_information_view.dart';
import 'search_controller.dart';
import '../../../core/presentation/utils/document_date_formatter.dart';
import '../../../app/shell/app_shell_controller.dart';

/// Local Search & Filter (DESIGN_SPEC.md #07): search field, format filter
/// chips, result count, matched-substring highlighting.
class SearchView extends GetView<SearchDocumentsController> {
  const SearchView({super.key});

  @override
  Widget build(BuildContext context) {
    final interactions = Get.find<DocumentInteractionController>();

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: controller.queryController,
          autofocus: true,
          onChanged: controller.onQueryChanged,
          style: context.bodyLarge,
          decoration: const InputDecoration(
            hintText: 'Search documents',
            border: InputBorder.none,
          ),
        ),
        actions: [
          Obx(() => controller.query.value.isEmpty
              ? const SizedBox.shrink()
              : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.clear_rounded), onPressed: controller.clear)),
        ],
      ),
      body: ContentConstraint(
        child: Obx(() {
        if (controller.status.value.isInitial) {
          return const CommonEmptyView(icon: Icons.search_rounded, message: 'Search documents by filename.');
        }
        if (controller.status.value.isLoading) return const LoadingView();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Obx(() => _CategoryFilterRow(
                  selected: controller.selectedCategory.value,
                  onSelected: controller.selectCategory,
                )),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      // Only documents opened before are indexed (no storage
                      // scan, CR-OPENREADER-BROWSE); "Search on device" looks
                      // on disk from the Browse tab.
                      '${controller.filteredResults.length} opened document(s) found',
                      style: context.bodySmall?.copyWith(color: context.onSurfaceVariant),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _searchOnDevice(context),
                    icon: const Icon(Icons.manage_search_rounded, size: 18),
                    label: const Text('Search on device'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Builder(builder: (context) {
                final items = controller.filteredResults;
                if (items.isEmpty) {
                  final filtered = controller.selectedCategory.value != null;
                  return CommonEmptyView(
                    icon: Icons.search_off_rounded,
                    message: 'No opened documents match.',
                    subtitle: filtered ? 'Try all formats.' : 'Search your device to find files you haven\'t opened yet.',
                    actionLabel: filtered ? 'Clear filter' : 'Search on device',
                    onAction: filtered ? () => controller.selectCategory(null) : () => _searchOnDevice(context),
                  );
                }
                return ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final document = items[index];
                    return Obx(() => DocumentListTile(
                          document: document,
                          isFavorite: interactions.isFavorite(document.id),
                          onTap: () => interactions.openDocument(document),
                          onToggleFavorite: (_) => interactions.toggleFavorite(document.id),
                          onShare: () => interactions.shareDocument(document),
                          onShowInfo: () => showFileInformationSheet(context, document),
                          onOpenWith: () => interactions.openWithExternalApp(document),
                          onDelete: () async {
                            if (await interactions.confirmAndDelete(document)) controller.removeResult(document.id);
                          },
                          trailingLabel:
                              '${formatFileSize(document.sizeBytes)} • ${formatDocumentDate(document.modifiedAt)}',
                          highlight: controller.query.value,
                        ));
                  },
                );
              }),
            ),
          ],
        );
        }),
      ),
    );
  }

  /// Hands the query to the Browse tab, which searches the folder it's in
  /// (or all storage) on disk.
  void _searchOnDevice(BuildContext context) {
    final query = controller.query.value;
    // Navigator, not Get.back(): with a snackbar showing, Get.back() only
    // closes the snackbar and leaves this screen up.
    Navigator.of(context).pop();
    Get.find<AppShellController>().searchOnDevice(query);

  }
}

class _CategoryFilterRow extends StatelessWidget {
  final DocumentCategory? selected;
  final ValueChanged<DocumentCategory?> onSelected;

  const _CategoryFilterRow({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final categories = DocumentCategory.values.where((c) => c != DocumentCategory.unknown).toList();
    return SizedBox(
      height: context.scaledExtent(40),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _Pill(label: 'All Formats', selected: selected == null, onTap: () => onSelected(null)),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _Pill(
                label: category.label,
                selected: selected == category,
                accent: category.accentColor(context),
                onTap: () => onSelected(category),
              ),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color? accent;
  final VoidCallback onTap;

  const _Pill({required this.label, required this.selected, this.accent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(button: true, selected: selected, child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? context.primary : context.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? context.primary : context.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!selected && accent != null) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
              const SizedBox(width: 8),
            ],
            Text(label, style: context.labelMedium?.copyWith(color: selected ? context.onPrimary : context.onSurface)),
          ],
        ),
      ),
    ));
  }
}
