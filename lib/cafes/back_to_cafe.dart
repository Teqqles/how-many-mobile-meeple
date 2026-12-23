import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/app_events.dart';
import '../platform/router.dart' as r;
import 'cafe.dart';
import 'cafe_directory.dart';
import 'last_cafe.dart';

/// The way back to the last cafe opened; nothing until there is one.
class BackToCafe extends StatefulWidget {
  final CafeDirectory? directory;

  /// Space around the way back, taken up only when it shows.
  final EdgeInsetsGeometry padding;

  const BackToCafe({super.key, this.directory, this.padding = EdgeInsets.zero});

  @override
  State<BackToCafe> createState() => _BackToCafeState();
}

class _BackToCafeState extends State<BackToCafe> {
  Cafe? _last;

  @override
  void initState() {
    super.initState();
    LastCafe.changes.addListener(_findLast);
    _findLast();
  }

  @override
  void dispose() {
    LastCafe.changes.removeListener(_findLast);
    super.dispose();
  }

  Future<void> _findLast() async {
    final Cafe? cafe;
    try {
      final id = await LastCafe.read();
      if (id == null) return;
      cafe = await (widget.directory ?? CafeDirectory.instance).find(id);
    } catch (_) {
      return; // Can't be read for now: the way back can wait for another visit.
    }
    if (cafe == null) {
      await LastCafe.forget();
    } else if (mounted) {
      setState(() => _last = cafe);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cafe = _last;
    if (cafe == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: widget.padding,
      child: Material(
        color: scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(Icons.history, color: scheme.onSurface),
          title: Text('Back to ${cafe.name}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(
            r.Router.cafePath(cafe.id),
            extra: CafeEntry.remembered.wireName,
          ),
        ),
      ),
    );
  }
}
