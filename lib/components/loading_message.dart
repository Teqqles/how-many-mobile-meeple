import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';

/// The one line under a loading spinner, the most telling there is: how many
/// games have arrived, else why BGG is taking a while, else [text].
class LoadingMessage extends StatelessWidget {
  final String? text;

  const LoadingMessage([this.text, Key? key]) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        PartialLoads.instance,
        BggLoadProgress.instance,
      ]),
      builder: (context, _) {
        if (PartialLoads.instance.progress != null) {
          return const PartialLoadProgress();
        }
        if (BggLoadProgress.instance.wait != null) {
          return const BggLoadingNotice();
        }
        return switch (text) {
          final text? => Text(
            text,
            style: const TextStyle(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          null => const SizedBox.shrink(),
        };
      },
    );
  }
}
