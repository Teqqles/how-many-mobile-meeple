import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:how_many_mobile_meeple/components/more_plays_notice.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';

class PlaysLoadingIndicator extends StatefulWidget {
  const PlaysLoadingIndicator({super.key});

  @override
  State<PlaysLoadingIndicator> createState() => _PlaysLoadingIndicatorState();
}

class _PlaysLoadingIndicatorState extends State<PlaysLoadingIndicator> {
  @override
  void initState() {
    super.initState();
    final model = Provider.of<AppModel>(context, listen: false);
    if (!model.playsLoaded && model.primaryPlayer != null) {
      model.loadPlays();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Selector<AppModel, ({bool loading, bool partial})>(
      selector: (_, model) => (
        loading: !model.playsLoaded && model.primaryPlayer != null,
        partial: model.playsLoaded && !model.playsComplete,
      ),
      builder: (context, state, child) => switch (state) {
        (loading: true, partial: _) => const Column(
          mainAxisSize: MainAxisSize.min,
          children: [BggLoadingNotice(), LinearProgressIndicator()],
        ),
        (loading: false, partial: true) => const MorePlaysNotice(),
        _ => const SizedBox.shrink(),
      },
    );
  }
}
