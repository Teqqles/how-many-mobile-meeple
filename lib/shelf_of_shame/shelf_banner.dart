import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

/// The strip above a shelf's games saying whose they are and how many.
class ShelfBanner extends StatelessWidget {
  final String label;

  /// Whether the shelf is someone else's, followed from a link.
  final bool viewingOther;

  const ShelfBanner({
    super.key,
    required this.label,
    this.viewingOther = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: (viewingOther ? scheme.tertiaryContainer : scheme.primaryContainer)
          .withAlpha(120),
      child: Row(
        children: [
          if (viewingOther)
            Icon(Icons.visibility, size: 16, color: scheme.tertiary)
          else
            FaIcon(FontAwesomeIcons.crown, size: 14, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
                color: viewingOther
                    ? scheme.onTertiaryContainer
                    : scheme.onPrimaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
