import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/pwa_install_banner.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_banner.dart';

/// The strip across the top of the home page: in Year in Review season, with
/// plays in the year it reviews, the way in; otherwise the install prompt.
class HomeBanner extends StatelessWidget {
  /// The current time; defaults to now. For tests.
  final DateTime? now;

  const HomeBanner({super.key, this.now});

  @override
  Widget build(BuildContext context) {
    final model = AppModel.of(context);
    final year = model.showPlayFeatures
        ? YearInReviewStrip.yearToPromote(model.allPlays, now ?? DateTime.now())
        : null;
    return year == null
        ? const PwaInstallBanner()
        : YearInReviewStrip(year: year);
  }
}
