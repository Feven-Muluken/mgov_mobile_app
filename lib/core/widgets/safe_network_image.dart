import 'package:flutter/material.dart';

/// Network image that never breaks the layout.
///
/// Shows a neutral grey box when there is no URL, while loading, or when the
/// image fails to load. Used instead of fake placeholder photos.
class SafeNetworkImage extends StatelessWidget {
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Height of the grey box when [height] is not given and there is no real image.
  final double placeholderHeight;

  const SafeNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholderHeight = 140,
  });

  Widget _placeholder({bool loading = false}) {
    return Container(
      width: width ?? double.infinity,
      height: height ?? placeholderHeight,
      color: Colors.grey.shade200,
      alignment: Alignment.center,
      child: loading
          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(Icons.image_not_supported_outlined, color: Colors.grey.shade500),
    );
  }

  @override
  Widget build(BuildContext context) {
    final address = url?.trim() ?? '';
    if (address.isEmpty) return _placeholder();
    return Image.network(
      address,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) => _placeholder(),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(loading: true),
    );
  }
}
