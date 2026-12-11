import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:universal_html/html.dart' as html;

/// Hands [contents] to the user as a file called [fileName].
typedef PlayLogSaver = Future<void> Function(String fileName, String contents);

/// Asks the user for a play log file and returns its text, or null if they
/// cancelled.
typedef PlayLogPicker = Future<String?> Function();

/// The platform's way of saving and opening play log files, kept behind two
/// function seams so the play history page can be tested without a browser.
class PlayLogFiles {
  final PlayLogSaver save;

  /// Null where importing isn't supported, which hides the import action.
  final PlayLogPicker? pick;

  const PlayLogFiles({required this.save, this.pick});

  /// Browser download/upload on the web. Elsewhere the export goes through the
  /// share sheet and import is unavailable: the app only ships as web, so a
  /// native file picker isn't worth the extra dependency.
  static PlayLogFiles get platform => kIsWeb
      ? const PlayLogFiles(save: _downloadInBrowser, pick: _pickInBrowser)
      : const PlayLogFiles(save: _shareFile);

  /// "howmanymeeple-plays-teqqles-2026-12-11.json" for [username]'s plays
  /// exported on [date]. The username is cut down to characters safe in a
  /// file name, and left out when there is none.
  static String fileName(DateTime date, {String? username}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final user = (username ?? '').replaceAll(RegExp(r'[^A-Za-z0-9_.-]+'), '_');
    return 'howmanymeeple-plays-${user.isEmpty ? '' : '$user-'}'
        '${date.year}-${two(date.month)}-${two(date.day)}.json';
  }
}

const String _jsonMimeType = 'application/json';

Future<void> _downloadInBrowser(String fileName, String contents) async {
  final blob = html.Blob([contents], _jsonMimeType);
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..download = fileName
    ..click();
  html.Url.revokeObjectUrl(url);
}

Future<String?> _pickInBrowser() {
  final completer = Completer<String?>();
  final input = html.FileUploadInputElement()..accept = '.json,$_jsonMimeType';
  input.onChange.listen((_) {
    final file = input.files?.firstOrNull;
    if (file == null) {
      completer.complete(null);
      return;
    }
    final reader = html.FileReader();
    reader.onLoad.listen((_) => completer.complete(reader.result as String?));
    reader.onError.listen(
      (_) => completer.completeError(reader.error ?? 'Could not read file'),
    );
    reader.readAsText(file);
  });
  // Browsers fire "cancel" when the picker is dismissed without a choice.
  input.on['cancel'].listen((_) {
    if (!completer.isCompleted) completer.complete(null);
  });
  input.click();
  return completer.future;
}

Future<void> _shareFile(String fileName, String contents) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(
          utf8.encode(contents),
          mimeType: _jsonMimeType,
          name: fileName,
        ),
      ],
      fileNameOverrides: [fileName],
    ),
  );
}
