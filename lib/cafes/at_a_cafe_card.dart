import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/app_events.dart';
import '../platform/router.dart' as r;
import 'cafe.dart';
import 'cafe_directory.dart';
import 'last_cafe.dart';

/// The way to the cafe picker from the home page, with a way back to the last
/// cafe opened.
class AtACafeCard extends StatefulWidget {
  final CafeDirectory? directory;

  const AtACafeCard({super.key, this.directory});

  @override
  State<AtACafeCard> createState() => _AtACafeCardState();
}

class _AtACafeCardState extends State<AtACafeCard> {
  Cafe? _last;

  @override
  void initState() {
    super.initState();
    _findLast();
  }

  Future<void> _findLast() async {
    final id = await LastCafe.read();
    if (id == null) return;
    final Cafe? cafe;
    try {
      cafe = await (widget.directory ?? CafeDirectory.instance).find(id);
    } catch (_) {
      return; // No list for now: the way back can wait for another visit.
    }
    if (cafe == null) {
      await LastCafe.forget();
    } else if (mounted) {
      setState(() => _last = cafe);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (_last case final cafe?) ...[
            ListTile(
              leading: Icon(Icons.history, color: scheme.primary),
              title: Text('Back to ${cafe.name}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(
                r.Router.cafePath(cafe.id),
                extra: CafeEntry.remembered.wireName,
              ),
            ),
            const Divider(height: 1),
          ],
          ListTile(
            leading: Icon(Icons.local_cafe, color: scheme.primary),
            title: const Text('At a cafe?'),
            subtitle: const Text("Pick a game from the cafe's own shelves"),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push(r.Router.cafeRoute),
          ),
        ],
      ),
    );
  }
}
