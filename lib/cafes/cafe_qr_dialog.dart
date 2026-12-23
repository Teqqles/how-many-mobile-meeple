import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../components/qr_code_image.dart';
import '../components/share_link.dart';
import '../platform/router.dart' as r;
import '../util/file_saver.dart';
import 'cafe.dart';
import 'plain_button.dart';

typedef SaveFile = Future<void> Function(
  String fileName,
  Uint8List bytes, {
  required String mimeType,
});

/// Shows a cafe's page as a QR code, to scan from the screen or to save and
/// print for the cafe's tables.
class CafeQrDialog extends StatelessWidget {
  final Cafe cafe;
  final SaveFile save;

  const CafeQrDialog({super.key, required this.cafe, this.save = saveFile});

  static Future<void> show(BuildContext context, Cafe cafe) => showDialog(
    context: context,
    builder: (_) => CafeQrDialog(cafe: cafe),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = r.Router.cafeLink(cafe.id);
    // Printed codes get scuffed and spilt on, so this one can lose a quarter
    // of its squares and still scan. A cafe's link always fits.
    final code = QrCodeImage.tryFrom(
      link,
      semanticsLabel: 'QR code for ${cafe.name}',
      errorCorrectLevel: QrErrorCorrectLevel.quartile,
    )!;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(cafe.name, style: theme.textTheme.titleLarge),
              const SizedBox(height: 12),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 288),
                  child: code,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                "Scan with a phone camera to open this cafe's games. Save the "
                'image to print it for the tables.',
              ),
              const SizedBox(height: 12),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                overflowSpacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  OutlinedButton.icon(
                    style: plainButton(context),
                    onPressed: () =>
                        shareLink(context, url: link, title: cafe.name),
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('Share link'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _saveImage(context, code),
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('Save image'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveImage(BuildContext context, QrCodeImage code) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await save(
        '${cafe.id}-qr.png',
        await code.toPng(),
        mimeType: 'image/png',
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't save the image.")),
      );
    }
  }
}
