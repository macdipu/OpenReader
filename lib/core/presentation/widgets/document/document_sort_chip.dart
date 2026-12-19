import 'package:material_ui/material_ui.dart';

import '../../../domain/models/document_model.dart';
import '../../theme/theme_extensions.dart';

/// Visible "current sort" chip (DESIGN_SPEC #10 "Sort/view sub-bar") that
/// opens a menu of the [DocumentSortMode]s (BRD 7.3).
///
/// With [defaultLabel], the menu also offers the list's own order first,
/// reported as a null [mode] (Favorites: most recently favorited first).
class DocumentSortChip extends StatelessWidget {
  final DocumentSortMode? mode;
  final ValueChanged<DocumentSortMode?> onSelected;
  final String? defaultLabel;

  const DocumentSortChip({super.key, required this.mode, required this.onSelected, this.defaultLabel});

  @override
  Widget build(BuildContext context) {
    final current = mode?.label ?? defaultLabel ?? DocumentSortMode.nameAsc.label;
    return PopupMenuButton<({DocumentSortMode? mode})>(
      tooltip: 'Sort',
      onSelected: (choice) => onSelected(choice.mode),
      itemBuilder: (context) => [
        if (defaultLabel != null) PopupMenuItem(value: (mode: null), child: Text(defaultLabel!)),
        for (final m in DocumentSortMode.values) PopupMenuItem(value: (mode: m), child: Text(m.label)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: context.surfaceContainerLow,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: context.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 16, color: context.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(current, style: context.labelMedium?.copyWith(color: context.onSurface)),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 16, color: context.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
