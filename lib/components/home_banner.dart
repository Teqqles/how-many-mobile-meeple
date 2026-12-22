import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/pwa_install_banner.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_banner.dart';

/// The strip across the top of the home page: in December, with plays this
/// year, the way into Year in Review; otherwise the install prompt.
class HomeBanner extends StatelessWidget {
  /// The current time; defaults to now. For tests.
  final DateTime? now;

  const HomeBanner({super.key, this.now});

  @override
  Widget build(BuildContext context) {
    final year = YearInReviewStrip.yearToPromote(
      AppModel.of(context).allPlays,
      now ?? DateTime.now(),
    );
    return year == null
        ? const PwaInstallBanner()
        : YearInReviewStrip(year: year);
  }
}
