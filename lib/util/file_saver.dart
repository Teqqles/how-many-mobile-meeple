import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:universal_html/html.dart' as html;

/// Hands [bytes] to the user as a file called [fileName]: a download in the
/// browser, the share sheet elsewhere.
Future<void> saveFile(
  String fileName,
  Uint8List bytes, {
  required String mimeType,
}) => kIsWeb
    ? _download(fileName, bytes, mimeType)
    : _share(fileName, bytes, mimeType);

Future<void> _download(
  String fileName,
  Uint8List bytes,
  String mimeType,
) async {
  final url = html.Url.createObjectUrlFromBlob(html.Blob([bytes], mimeType));
  html.AnchorElement(href: url)
    ..download = fileName
    ..click();
  html.Url.revokeObjectUrl(url);
}

/// Opens the share sheet for [bytes] as a file called [fileName], with
/// optional [text]. In a browser without file sharing it downloads instead.
Future<void> shareFile(
  String fileName,
  Uint8List bytes, {
  required String mimeType,
  String? text,
}) => _share(fileName, bytes, mimeType, text: text);

Future<void> _share(
  String fileName,
  Uint8List bytes,
  String mimeType, {
  String? text,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
      fileNameOverrides: [fileName],
      text: text,
    ),
  );
}
