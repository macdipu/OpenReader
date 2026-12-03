import 'package:material_ui/material_ui.dart';

/// What to read: the pages OCR should run on, from 0.
enum OcrScopeKind { thisPage, allPages, range }

/// Pages `from`..`to` (1-based, inclusive) clamped to a document of [pageCount] pages, or null when
/// [from] or [to] is not a page number or [from] is after [to].
List<int>? ocrPagesInRange(String from, String to, int pageCount) {
  final start = int.tryParse(from.trim());
  final end = int.tryParse(to.trim());
  if (start == null || end == null || start < 1 || end < 1 || start > pageCount || start > end) return null;
  final last = end > pageCount ? pageCount : end;
  return [for (var page = start; page <= last; page++) page - 1];
}

/// Asks which pages to read: this page, all of them or a range. Gives the page indexes (from 0), or
/// null when it was closed.
Future<List<int>?> showOcrScopeSheet(BuildContext context, {required int currentPage, required int pageCount}) {
  return showModalBottomSheet<List<int>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _OcrScopeSheet(currentPage: currentPage, pageCount: pageCount),
  );
}

class _OcrScopeSheet extends StatefulWidget {
  const _OcrScopeSheet({required this.currentPage, required this.pageCount});

  /// The page in view, from 1.
  final int currentPage;
  final int pageCount;

  @override
  State<_OcrScopeSheet> createState() => _OcrScopeSheetState();
}

class _OcrScopeSheetState extends State<_OcrScopeSheet> {
  OcrScopeKind _kind = OcrScopeKind.thisPage;
  late final _from = TextEditingController(text: '${widget.currentPage}');
  late final _to = TextEditingController(text: '${widget.pageCount}');
  String? _error;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  void _submit() {
    switch (_kind) {
      case OcrScopeKind.thisPage:
        Navigator.pop(context, [widget.currentPage - 1]);
      case OcrScopeKind.allPages:
        Navigator.pop(context, [for (var page = 0; page < widget.pageCount; page++) page]);
      case OcrScopeKind.range:
        final pages = ocrPagesInRange(_from.text, _to.text, widget.pageCount);
        if (pages == null) {
          setState(() => _error = 'Enter pages from 1 to ${widget.pageCount}, the first before the last');
          return;
        }
        Navigator.pop(context, pages);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Extract text', style: text.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Reads the text in pictures so it can be selected and copied. Pages already read are kept.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<OcrScopeKind>(
                groupValue: _kind,
                onChanged: (value) => setState(() {
                  _kind = value ?? _kind;
                  _error = null;
                }),
                child: Column(
                  children: [
                    RadioListTile<OcrScopeKind>(
                      value: OcrScopeKind.thisPage,
                      title: Text('This page (${widget.currentPage})'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    RadioListTile<OcrScopeKind>(
                      value: OcrScopeKind.allPages,
                      title: Text('Whole document (${widget.pageCount} pages)'),
                      contentPadding: EdgeInsets.zero,
                    ),
                    RadioListTile<OcrScopeKind>(
                      value: OcrScopeKind.range,
                      title: const Text('Page range'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              if (_kind == OcrScopeKind.range)
                Row(
                  children: [
                    Expanded(child: _pageField(_from, 'From page')),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('to')),
                    Expanded(child: _pageField(_to, 'To page')),
                  ],
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
                ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _submit, child: const Text('Extract')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pageField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      onChanged: (_) => setState(() => _error = null),
      onSubmitted: (_) => _submit(),
    );
  }
}
