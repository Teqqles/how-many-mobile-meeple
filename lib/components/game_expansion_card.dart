import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/platform_independent_image.dart';
import 'package:how_many_mobile_meeple/model/game.dart';

/// An expansion's name without its base game's name in front, which every card
/// in a list for that game would repeat: "Cthulhu Wars: Azathoth" reads
/// "Azathoth" under Cthulhu Wars. A name that does not lead with [baseName],
/// or is nothing but it, is returned whole.
String shortExpansionName(String name, String? baseName) {
  if (baseName == null || baseName.isEmpty) return name;
  final match = RegExp('^${RegExp.escape(baseName)}\\s*[:\\-–—]\\s*')
      .firstMatch(name);
  if (match == null || match.end >= name.length) return name;
  return name.substring(match.end);
}

/// A compact expansion card - thumbnail over a two-line name - sized to pack
/// densely in a [Wrap]. [owned] adds a tick badge; [current] outlines the card
/// in the primary colour, for the expansion whose page this is.
class GameExpansionCard extends StatelessWidget {
  static const double width = 104;
  static const double imageHeight = 64;

  final Game expansion;
  final String label;
  final bool owned;
  final bool current;
  final VoidCallback? onTap;

  const GameExpansionCard({
    super.key,
    required this.expansion,
    required this.label,
    this.owned = false,
    this.current = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final url = (expansion.thumbnail?.isNotEmpty ?? false)
        ? expansion.thumbnail!
        : expansion.imageUrl;
    return SizedBox(
      width: width,
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: current
              ? BorderSide(color: scheme.primary, width: 2)
              : BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: imageHeight,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    url.isEmpty
                        ? Container(
                            color: scheme.surfaceContainerHighest,
                            child: Icon(
                              Icons.extension,
                              color: scheme.onSurfaceVariant,
                            ),
                          )
                        : PlatformIndependentImage(
                            imageUrl: url,
                            fit: BoxFit.cover,
                          ),
                    if (owned)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Tooltip(
                          message: 'You own this',
                          child: Container(
                            key: const ValueKey('expansion-owned-badge'),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: scheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: scheme.onPrimary,
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              Icons.check,
                              size: 14,
                              color: scheme.onPrimary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontWeight: current ? FontWeight.w700 : null),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
