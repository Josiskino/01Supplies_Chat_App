import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:iconsax/iconsax.dart';

import '../../../core/utils/localization_helper.dart';
import '../../../core/platform/platform_ui_provider.dart';
import '../../../core/providers/media/media_provider.dart';
import '../../../core/services/document_file_service.dart';
import 'image_source.dart';
import '../../../core/services/chat_image_cache.dart';

/// Fullscreen image viewer with zoom/pan and navigation between images.
///
/// Features:
/// - PageView for swipe navigation between images
/// - InteractiveViewer for zoom (1x-4x) and pan
/// - Double-tap to toggle zoom (1x ↔ 2x)
/// - AppBar with counter (X/Y) and transparent background
/// - Support for network URLs, bundled assets and device files
/// - Loading and error states
class ImageViewerWidget extends ConsumerStatefulWidget {
  final List<String>
  imagePaths; // URL distante, asset du bundle, ou chemin de fichier
  final int initialIndex; // Index of the image to display first

  /// Offers to keep a copy of the shown image (chat attachments).
  final bool downloadable;

  const ImageViewerWidget({
    super.key,
    required this.imagePaths,
    this.initialIndex = 0,
    this.downloadable = false,
  });

  @override
  ConsumerState<ImageViewerWidget> createState() => _ImageViewerWidgetState();
}

class _ImageViewerWidgetState extends ConsumerState<ImageViewerWidget> {
  late PageController _pageController;
  late TransformationController _transformationController;
  int _currentIndex = 0;
  bool _isZoomed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    _transformationController = TransformationController();
    _transformationController.addListener(_onTransformationChanged);
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  /// Listen to zoom changes and update state
  void _onTransformationChanged() {
    final scale = _transformationController.value.getMaxScaleOnAxis();
    final wasZoomed = _isZoomed;
    final isZoomedNow = scale > 1.0;

    if (wasZoomed != isZoomedNow) {
      setState(() {
        _isZoomed = isZoomedNow;
      });
    }
  }

  /// Handle double-tap to toggle zoom
  void _handleDoubleTap() {
    final scale = _transformationController.value.getMaxScaleOnAxis();

    if (scale > 1.1) {
      // Reset to 1x
      _transformationController.value = Matrix4.identity();
    } else {
      // Zoom to 2x centered
      _transformationController.value = Matrix4.identity()
        ..scaleByDouble(2.0, 2.0, 2.0, 1.0);
    }
  }

  /// File name of a picture, with the extension the photo library needs to
  /// recognise its format.
  static String imageFileName(String source) {
    final uri = Uri.tryParse(source);
    final segment = (uri?.pathSegments.lastOrNull ?? '').trim();
    final name = segment.isEmpty ? 'image' : Uri.decodeComponent(segment);
    return RegExp(
          r'\.(jpe?g|png|gif|webp|heic|heif)$',
          caseSensitive: false,
        ).hasMatch(name)
        ? name
        : '$name.jpg';
  }

  /// Downloads the current picture, then keeps a copy outside the app.
  Future<void> _download() async {
    if (_saving || widget.imagePaths.isEmpty) return;
    final source = widget.imagePaths[_currentIndex];
    final l10n = LocalizationHelper.of(context);
    final overlays = ref.read(platformUiProvider).overlays;
    final files = ref.read(documentFileServiceProvider);
    final box = context.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    final name = imageFileName(source);
    setState(() => _saving = true);
    String message;
    var isError = false;
    try {
      final file = await files.obtain(source: source, fileName: name);
      final kept = await files.keep(
        file,
        name: name,
        mimeType: 'image/${_imageSubtype(name)}',
        origin: origin,
      );
      message = switch (kept) {
        KeptFile.saved => l10n.chatDocumentSaved,
        KeptFile.savedToGallery => l10n.chatMediaSavedToGallery,
        KeptFile.shared || KeptFile.cancelled => '',
      };
    } on DocumentFileException catch (e) {
      isError = true;
      message = switch (e.kind) {
        DocumentFailureKind.galleryDenied => l10n.chatGalleryDenied,
        DocumentFailureKind.storage => l10n.chatDocumentStorageFailed,
        DocumentFailureKind.expired => l10n.chatDocumentExpired,
        _ => l10n.chatDocumentDownloadFailed,
      };
    } catch (_) {
      isError = true;
      message = l10n.chatDocumentDownloadFailed;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (message.isNotEmpty) {
      overlays.notify(context: context, message: message, isError: isError);
    }
  }

  static String _imageSubtype(String name) {
    final extension = name.split('.').last.toLowerCase();
    return extension == 'jpg' ? 'jpeg' : extension;
  }

  /// Check if path is a network image
  bool _isNetworkImage(String path) {
    return path.startsWith('http://') || path.startsWith('https://');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Iconsax.arrow_left, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: Text(
          '${_currentIndex + 1}/${widget.imagePaths.length}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        centerTitle: true,
        actions: [
          if (widget.downloadable && widget.imagePaths.isNotEmpty)
            IconButton(
              tooltip: LocalizationHelper.of(context).chatImageSave,
              onPressed: _saving ? null : _download,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Iconsax.document_download, color: Colors.white),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
            // Reset zoom when changing page
            _transformationController.value = Matrix4.identity();
          });
        },
        itemCount: widget.imagePaths.length,
        itemBuilder: (context, index) {
          return _buildImagePage(widget.imagePaths[index]);
        },
      ),
    );
  }

  /// Build individual image page with zoom/pan
  Widget _buildImagePage(String imagePath) {
    return GestureDetector(
      onDoubleTap: _handleDoubleTap,
      child: InteractiveViewer(
        transformationController: _transformationController,
        minScale: 1.0,
        maxScale: 4.0,
        panEnabled: _isZoomed, // Pan only when zoomed
        child: Center(
          child: _isNetworkImage(imagePath)
              ? _buildNetworkImage(imagePath)
              : _buildLocalImage(imagePath),
        ),
      ),
    );
  }

  /// Build network image with loading and error states.
  ///
  /// Utilise directement [CachedNetworkImage] au lieu du widget image partagé :
  /// sur fond noir plein écran, il faut un indicateur blanc, là où le widget
  /// partagé impose un shimmer clair pensé pour les listes.
  Widget _buildNetworkImage(String url) {
    return CachedNetworkImage(
      imageUrl: url,
      // The same permanent store as the thread's thumbnails.
      cacheManager: ChatImageCache.instance,
      cacheKey: ChatImageCache.keyFor(url),
      fit: BoxFit.contain,
      placeholder: (context, _) => const Center(
        child: SizedBox(
          width: 40,
          height: 40,
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      ),
      errorWidget: (context, _, _) => _buildErrorWidget(),
    );
  }

  /// Build local image — asset du bundle ou fichier de l'appareil.
  ///
  /// Passe par [imageProviderFor] et non par `Image.file` : un asset donné à
  /// `File` désigne un chemin relatif qui n'existe pas au moment de l'exécution,
  /// et la visionneuse n'affichait alors que son écran d'erreur.
  Widget _buildLocalImage(String path) {
    return Image(
      image: imageProviderFor(path),
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return _buildErrorWidget();
      },
    );
  }

  /// Build error widget with retry button
  Widget _buildErrorWidget() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Iconsax.gallery_slash, color: Colors.red.shade400, size: 64),
        const SizedBox(height: 16),
        const Text(
          'Impossible de charger l\'image',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton.icon(
          onPressed: () {
            // Force reload by resetting transformation and rebuilding
            _transformationController.value = Matrix4.identity();
            setState(() {});
          },
          icon: const Icon(Iconsax.refresh, size: 18),
          label: const Text('Réessayer'),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
        ),
      ],
    );
  }
}
