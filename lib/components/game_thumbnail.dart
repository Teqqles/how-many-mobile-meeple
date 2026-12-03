import 'package:flutter/material.dart';

import 'platform_independent_image.dart';

/// Small rounded game thumbnail with a casino-icon fallback, used in list rows.
///
/// While the image loads (or if it fails) the box shows a flat tint at the
/// final size, so long lists don't shift or fill with spinners as rows scroll
/// in. Rows are built lazily by their ListView.builder, so only visible
/// thumbnails request images.
class GameThumbnail extends StatelessWidget {
  static const Key placeholderKey = Key('game-thumbnail-placeholder');

  final String? thumbnail;
  final double size;

  const GameThumbnail({super.key, required this.thumbnail, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final colours = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: size,
        height: size,
        child: thumbnail != null
            ? PlatformIndependentImage(
                imageUrl: thumbnail!,
                fit: BoxFit.cover,
                placeholder: ColoredBox(
                  key: placeholderKey,
                  color: colours.surfaceContainerHighest,
                ),
              )
            : Container(
                color: colours.primaryContainer,
                child: Icon(
                  Icons.casino,
                  size: size / 2,
                  color: colours.onPrimaryContainer,
                ),
              ),
      ),
    );
  }
}
