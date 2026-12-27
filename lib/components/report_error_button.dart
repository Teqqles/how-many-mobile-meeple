import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/report_error.dart';
import 'package:how_many_mobile_meeple/play_log/link_opener.dart';
import 'package:package_info_plus/package_info_plus.dart';

export 'package:how_many_mobile_meeple/components/report_error.dart'
    show ReportSubject;

/// Opens a GitHub issue about the page being looked at, or about [subject].
class ReportErrorButton extends StatefulWidget {
  static const String label = 'Report an error';

  final ReportSubject? subject;

  /// Shortens the label where there is little room.
  final bool compact;
  final LinkOpener openLink;

  /// Where the app is; the address bar unless a test says otherwise.
  final Uri? location;

  const ReportErrorButton({
    super.key,
    this.subject,
    this.compact = false,
    this.openLink = openOutsideApp,
    this.location,
  });

  @override
  State<ReportErrorButton> createState() => _ReportErrorButtonState();
}

class _ReportErrorButtonState extends State<ReportErrorButton> {
  // Read ahead of the tap: browsers block a link opened after waiting for it.
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
    } on Exception {
      // A report without the version is still a report.
    }
  }

  void _report() => widget.openLink(
    reportErrorUrl(
      location: widget.location ?? Uri.base,
      version: _version,
      subject: widget.subject,
    ),
  );

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Report an error on GitHub',
    child: TextButton.icon(
      key: const ValueKey('report-error'),
      style: TextButton.styleFrom(
        // The primary colour is too faint on some dark palettes.
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      icon: const Icon(Icons.flag_outlined, size: 18),
      label: Text(widget.compact ? 'Report' : ReportErrorButton.label),
      onPressed: _report,
    ),
  );
}

/// A slim bar holding only the report button, for the bottom of windows that
/// don't have the app's footer.
class ReportErrorBar extends StatelessWidget {
  final ReportSubject? subject;
  final LinkOpener openLink;

  const ReportErrorBar({
    super.key,
    this.subject,
    this.openLink = openOutsideApp,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SizedBox(
      height: 48,
      child: Center(
        child: ReportErrorButton(subject: subject, openLink: openLink),
      ),
    ),
  );
}
