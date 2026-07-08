import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

/// Renders a menu item's image regardless of source.
///
/// `imagePath` may be a remote URL (from the prod `product.productImage`
/// field) or a local file path (a photo the vendor just picked but hasn't
/// uploaded yet). Picks `Image.network` vs `Image.file` accordingly and shows
/// a graceful placeholder while loading or on error.
class MenuItemImage extends StatelessWidget {
  const MenuItemImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
    this.iconSize = 28,
  });

  final String? imagePath;
  final BoxFit fit;
  final double iconSize;

  bool get _isNetwork {
    final p = imagePath;
    return p != null && (p.startsWith('http://') || p.startsWith('https://'));
  }

  Widget _placeholder({bool spinner = false}) {
    return Container(
      color: AppColors.primary.withValues(alpha: 0.1),
      alignment: Alignment.center,
      child: spinner
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.primary),
            )
          : Icon(Icons.fastfood_rounded,
              color: AppColors.primary.withValues(alpha: 0.6), size: iconSize),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = imagePath;
    if (p == null || p.isEmpty) return _placeholder();

    if (_isNetwork) {
      return Image.network(
        p,
        fit: fit,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _placeholder(spinner: true),
        errorBuilder: (context, error, stack) => _placeholder(),
      );
    }

    return Image.file(
      File(p),
      fit: fit,
      errorBuilder: (context, error, stack) => _placeholder(),
    );
  }
}
