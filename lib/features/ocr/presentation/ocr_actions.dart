

import '../../../core/presentation/widgets/snackbar/custom_snackbar.dart';

/// Tells the reader no text was found on a page that OCR just read.
void showNoTextFound() => CustomSnackbar.show(message: 'No text found on this page', type: SnackbarType.warning);


/// Tells the reader how a read of several pages ended.
void showExtractDone(int pagesWithText) => pagesWithText == 0
    ? CustomSnackbar.show(message: 'No text found in those pages', type: SnackbarType.warning)
    : CustomSnackbar.show(
        message: pagesWithText == 1 ? 'Text found on 1 page' : 'Text found on $pagesWithText pages',
        type: SnackbarType.success,
      );
