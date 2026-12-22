import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/model/model.dart';

import 'game_thumbnail.dart';

/// A [GameThumbnail] for a game that may have no [thumbnail] to hand - a
/// played game outside the collection. Falls back to the one the model knows,
/// and failing that asks [AppModel.thumbnailLookups] for it, withdrawing the
/// ask if it leaves the screen first. Built by a lazy list or grid, so only
/// games on screen ever ask.
class LazyGameThumbnail extends StatefulWidget {
  final int gameId;
  final String? thumbnail;
  final double size;

  const LazyGameThumbnail({
    super.key,
    required this.gameId,
    required this.thumbnail,
    this.size = 44,
  });

  @override
  State<LazyGameThumbnail> createState() => _LazyGameThumbnailState();
}

class _LazyGameThumbnailState extends State<LazyGameThumbnail> {
  late final AppModel _model = AppModel.of(context, listen: false);

  String? get _known => widget.thumbnail ?? _model.thumbnailFor(widget.gameId);

  @override
  void initState() {
    super.initState();
    if (_known == null) _model.thumbnailLookups.request(widget.gameId);
  }

  @override
  void didUpdateWidget(LazyGameThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.gameId == widget.gameId) return;
    _model.thumbnailLookups.cancel(oldWidget.gameId);
    if (_known == null) _model.thumbnailLookups.request(widget.gameId);
  }

  @override
  void dispose() {
    _model.thumbnailLookups.cancel(widget.gameId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final known = _known;
    if (known != null) return _thumbnail(known);
    return ListenableBuilder(
      listenable: _model.thumbnailLookups,
      builder: (context, _) =>
          _thumbnail(_model.thumbnailLookups[widget.gameId]),
    );
  }

  Widget _thumbnail(String? thumbnail) =>
      GameThumbnail(thumbnail: thumbnail, size: widget.size);
}
