import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../analytics/app_events.dart';

/// Opens the platform share sheet for [url]. Where sharing is unavailable
/// (most desktop browsers), falls back to a dialog showing the link with a
/// copy button. Returns which of the two happened.
Future<ShareVia> shareLink(
  BuildContext context, {
  required String url,
  required String title,
}) async {
  try {
    await SharePlus.instance.share(
      ShareParams(title: title, uri: Uri.parse(url)),
    );
    return ShareVia.shareSheet;
  } catch (_) {
    if (context.mounted) showCopyLinkDialog(context, url);
    return ShareVia.copyLink;
  }
}

void showCopyLinkDialog(BuildContext context, String url) {
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Share Link'),
      content: SelectableText(url),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
        FilledButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: url));
            Navigator.of(dialogContext).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Link copied to clipboard')),
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Copy Link'),
        ),
      ],
    ),
  );
}
