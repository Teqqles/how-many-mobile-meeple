// coverage:ignore-file
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

class DisclaimerText extends StatelessWidget {
  final String data;
  final BuildContext context;

  const DisclaimerText(this.data, this.context, {Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Text(data, style: TextStyle(color: Theme.of(context).disabledColor));
  }
}

/// The shared page footer: BGG attribution on the left, then a way to report
/// an error, the app version and an About link on the right. Required by the
/// BGG API usage guidelines.
class AppFooter extends StatelessWidget {
  /// Narrower than this, the report button's label is shortened to fit.
  static const double _compactBelow = 480;

  const AppFooter({Key? key}) : super(key: key);

  Future<String> _appVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      color: Theme.of(context).highlightColor,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          const SizedBox(height: double.infinity, child: BGGAttribution()),
          // Shrinks to fit beside the logo on the narrowest phones.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ReportErrorButton(
                      compact: MediaQuery.sizeOf(context).width < _compactBelow,
                    ),
                    FutureBuilder<String>(
                      future: _appVersion(),
                      builder: (context, snapshot) => DisclaimerText(
                        snapshot.hasData ? '(v:${snapshot.data})' : '',
                        context,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'About',
                      child: GestureDetector(
                        onTap: () => context.push(r.Router.aboutRoute),
                        child: Icon(
                          Icons.info_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class BGGAttribution extends StatelessWidget {
  static const String bggLogoAsset = 'lib/images/powered_by_bgg.png';
  static const String bggWebsiteUrl = 'https://boardgamegeek.com';

  const BGGAttribution({Key? key}) : super(key: key);

  Future<void> _launchBGGUrl() async {
    final Uri url = Uri.parse(bggWebsiteUrl);
    // On web, open in a new tab. On mobile, open in default browser.
    if (kIsWeb) {
      if (!await launchUrl(url, webOnlyWindowName: '_blank')) {
        throw Exception('Could not launch $bggWebsiteUrl');
      }
    } else {
      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw Exception('Could not launch $bggWebsiteUrl');
      }
    }
  }

  /// The plate's size: its shape cuts the blank margin above and below the
  /// logo in the image file, so the plate sits close around the artwork.
  static const Size _plateSize = Size(144, 36);

  /// BGG's logo has dark lettering, lost on a dark page. Dark mode sets it on
  /// a white plate rather than recolour their artwork.
  Widget _buildPlate(Widget logo) => Center(
    widthFactor: 1,
    child: Container(
      key: const ValueKey('bgg-logo-plate'),
      width: _plateSize.width,
      height: _plateSize.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.black87),
        child: logo,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final logo = Image.asset(
      bggLogoAsset,
      fit: dark ? BoxFit.cover : BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => const Padding(
        padding: EdgeInsets.all(8.0),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Powered by Board Game Geek',
            style: TextStyle(
              fontSize: 12,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    );
    return InkWell(
      onTap: _launchBGGUrl,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        child: dark ? _buildPlate(logo) : logo,
      ),
    );
  }
}
