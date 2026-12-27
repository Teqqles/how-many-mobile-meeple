import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';
import 'package:how_many_mobile_meeple/play_log/link_opener.dart';

import 'document_frame_stub.dart'
    if (dart.library.js_interop) 'document_frame_web.dart';

/// Builds what shows the document at an address.
typedef DocumentFrameBuilder = Widget Function(Uri source);

/// Whether this device's browsers show a PDF inside a page. Phones and tablets
/// don't do it well: Android offers a download instead, and iOS may show only
/// the first page.
bool get _browserFramesPdfs => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  TargetPlatform.android ||
  TargetPlatform.iOS ||
  TargetPlatform.fuchsia => false,
};

/// Opens [rulebook] over the page, at [page] if given, so reading it does not
/// leave the app. One that can't be framed opens outside the app instead. Call
/// it straight from a tap, or browsers block that as a pop-up.
void showRulebook(
  BuildContext context,
  GuideLink rulebook, {
  int? page,
  LinkOpener openLink = openOutsideApp,
}) {
  final source = page == null
      ? rulebook.url
      : rulebook.url.replace(fragment: 'page=$page');
  if (!_browserFramesPdfs || !rulebook.isFrameablePdf) {
    openLink(source);
    return;
  }
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) =>
          RulebookPage(rulebook: rulebook, source: source, openLink: openLink),
    ),
  );
}

/// A rulebook PDF filling the window, with a way back and a way to open it in
/// its own tab, which also covers a site that refuses to be framed.
class RulebookPage extends StatelessWidget {
  final GuideLink rulebook;

  /// The rulebook's address, with the page to open at if there is one.
  final Uri source;
  final LinkOpener openLink;
  final DocumentFrameBuilder frameBuilder;

  const RulebookPage({
    super.key,
    required this.rulebook,
    required this.source,
    this.openLink = openOutsideApp,
    this.frameBuilder = buildDocumentFrame,
  });

  @override
  Widget build(BuildContext context) {
    final detail = rulebook.detail;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const ValueKey('rulebook-close'),
          icon: const Icon(Icons.close),
          tooltip: 'Close rulebook',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          detail == null ? 'Rulebook' : 'Rulebook: $detail',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            key: const ValueKey('rulebook-open-outside'),
            style: TextButton.styleFrom(
              foregroundColor:
                  Theme.of(context).appBarTheme.foregroundColor ??
                  Theme.of(context).colorScheme.onSurface,
            ),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open in new tab'),
            onPressed: () => openLink(source),
          ),
        ],
      ),
      body: SizedBox.expand(child: frameBuilder(source)),
      bottomNavigationBar: ReportErrorBar(
        subject: ReportSubject('rulebook', rulebook.url),
        openLink: openLink,
      ),
    );
  }
}
