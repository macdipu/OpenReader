import 'package:get/get.dart';

import '../../../core/domain/models/document_model.dart';
import '../../../core/presentation/controllers/base_controller.dart';
import '../../../core/presentation/controllers/document_interaction_controller.dart';
import '../../../core/presentation/utils/state_status.dart';
import '../../../services/utilities/document_properties_service.dart';
import '../../../services/utilities/file_metadata_service.dart';

/// Drives the File Information screen (BRD 9.16, ODF-010): fresh filesystem
/// metadata plus the Share/Favorite/Open With actions, all delegated to the
/// single shared [DocumentInteractionController] rather than reimplemented.
///
/// Document properties (page/sheet/slide count, title, author) load after
/// the filesystem metadata, in the background, so the sheet opens as soon as
/// the file is stat'ed and a large document never holds it up.
class FileInformationController extends BaseController {
  final DocumentModel document;
  final FileMetadataService _metadataService;
  final DocumentPropertiesService _propertiesService;
  final DocumentInteractionController _interactions;

  FileInformationController({
    required this.document,
    FileMetadataService? metadataService,
    DocumentPropertiesService? propertiesService,
    DocumentInteractionController? interactions,
  })  : _metadataService = metadataService ?? FileMetadataService.instance,
        _propertiesService = propertiesService ?? DocumentPropertiesService.instance,
        _interactions = interactions ?? Get.find<DocumentInteractionController>();

  final metadata = Rxn<FileMetadata>();

  /// Null until read (see [propertiesLoading]); [DocumentProperties.empty]
  /// when the file holds none or they can't be read.
  final properties = Rxn<DocumentProperties>();
  final propertiesLoading = false.obs;

  /// Bumped on every [load] so a slow properties read from an earlier load
  /// can't overwrite a newer one.
  int _loadGeneration = 0;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    final generation = ++_loadGeneration;
    status.value = StateStatus.loading;
    properties.value = null;
    final result = await _metadataService.read(
      path: document.path,
      extension: document.extension,
      category: document.category,
    );
    if (generation != _loadGeneration) return;
    if (result == null) {
      // BRD 9.16 corner case: file deleted after this screen opened.
      status.value = StateStatus.error;
      errorMessage.value = 'This file may have been moved or deleted.';
      return;
    }
    errorMessage.value = null;
    metadata.value = result;
    status.value = StateStatus.success;
    await _loadProperties(generation);
  }

  Future<void> _loadProperties(int generation) async {
    propertiesLoading.value = true;
    final result = await _propertiesService.read(path: document.path, category: document.category);
    if (generation != _loadGeneration || isClosed) return;
    properties.value = result;
    propertiesLoading.value = false;
  }

  bool get isFavorite => _interactions.isFavorite(document.id);

  Future<void> toggleFavorite() => _interactions.toggleFavorite(document.id);

  /// Re-checks accessibility itself (a file/permission change between this
  /// screen's [load] and an action button press is the BRD 9.16 corner case
  /// this guards, not just the initial load).
  Future<void> share() => _interactions.shareDocument(document);

  Future<void> openWith() => _interactions.openWithExternalApp(document);
}
