import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

import '../../../domain/models/document_model.dart';
import '../../theme/theme_extensions.dart';
import '../../utils/file_size_formatter.dart';

/// Tells the user a file in Recents is gone (moved or deleted) and that its entry was removed from
/// Recents. A file that can be found again offers Locate: the picker, and its favorite and reading
/// position move to the file chosen. A temporary copy of another app's file (`temporaryCopy`) cannot be
/// located, so the dialog only says to open it again from that app. Resolves to true for Locate
/// (CR-FILE-RELOCATE).
Future<bool> showMissingFileDialog(
    {required String name, required bool temporaryCopy}) async {
  final locate = await Get.dialog<bool>(
    AlertDialog(
      title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            temporaryCopy
                ? 'This was a temporary copy from another app. Open it again from that app.'
                : 'This file may have been moved or deleted.',
          ),
          const SizedBox(height: 8),
          const Text('It was removed from Recents.'),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Get.back(result: false),
            child: Text(temporaryCopy ? 'OK' : 'Close')),
        if (!temporaryCopy)
          FilledButton(
              onPressed: () => Get.back(result: true),
              child: const Text('Locate…')),
      ],
    ),
  );
  return locate == true;
}

/// What to do with the copy of a file another app shared, once its reader is closed.
enum SharedCopyChoice { keep, saveCopy, remove }

/// The user's answer: [choice], and [remember] to make it the setting so the question is not asked
/// again.
class SharedCopyDecision {
  const SharedCopyDecision(this.choice, {this.remember = false});

  final SharedCopyChoice choice;
  final bool remember;
}

/// Asked when the reader of a file another app shared is closed (Android): a bottom sheet, within thumb
/// reach. The safe default is not to keep the copy (the original stays in the other app), so swiping the
/// sheet away, tapping outside or pressing Back means "Don't keep"; keeping is something the user picks.
Future<SharedCopyDecision> showSharedCopyDialog(
    {required DocumentModel document}) async {
  final decision = await Get.bottomSheet<SharedCopyDecision>(
    SharedCopySheet(document: document),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
  );
  return decision ?? const SharedCopyDecision(SharedCopyChoice.remove);
}

/// The content of [showSharedCopyDialog].
class SharedCopySheet extends StatefulWidget {
  const SharedCopySheet({super.key, required this.document});

  final DocumentModel document;

  @override
  State<SharedCopySheet> createState() => _SharedCopySheetState();
}

class _SharedCopySheetState extends State<SharedCopySheet> {
  bool _remember = false;

  void _choose(SharedCopyChoice choice) =>
      Get.back(result: SharedCopyDecision(choice, remember: _remember));

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final accent = document.category.accentColor(context);
    final tint = document.category.tintColor(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        // A Material, not a coloured box, so the checkbox's ripple shows.
        child: Material(
          color: context.surfaceContainerLow,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: context.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text('Keep a copy of this file?',
                    style: context.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: accent.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        document.badgeCode,
                        style: context.labelSmall?.copyWith(
                            color: accent, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${formatFileSize(document.sizeBytes)} · opened from another app',
                            style: context.bodySmall
                                ?.copyWith(color: context.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'The original stays in the other app. A copy kept here can be reopened from Recents; otherwise it '
                  'is removed from this device and from Recents.',
                  style: context.bodyMedium
                      ?.copyWith(color: context.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52)),
                        onPressed: () => _choose(SharedCopyChoice.remove),
                        child: const Text("Don't keep"),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52)),
                        onPressed: () => _choose(SharedCopyChoice.keep),
                        child: const Text('Keep'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(44)),
                  onPressed: () => _choose(SharedCopyChoice.saveCopy),
                  icon: const Icon(Icons.save_alt_rounded, size: 20),
                  label: const Text('Save a copy to my device…'),
                ),
                const Divider(height: 12),
                CheckboxListTile(
                  key: const Key('shared-copy-remember'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _remember,
                  onChanged: (value) =>
                      setState(() => _remember = value ?? false),
                  title: Text("Don't ask again", style: context.bodyMedium),
                  subtitle: Text(
                    'Do what I tap now (Keep or Don\'t keep) every time. Change it in Settings > Privacy & data.',
                    style: context.bodySmall
                        ?.copyWith(color: context.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
