import 'dart:async';

import 'package:url_launcher/url_launcher.dart';

/// Opens a link outside the app.
typedef LinkOpener = void Function(Uri link);

/// Opens [link] the platform's way. Call it straight from a tap, or browsers
/// block it as a pop-up.
void openOutsideApp(Uri link) => unawaited(
  launchUrl(
    link,
    mode: LaunchMode.externalApplication,
  ).catchError((_) => false),
);
