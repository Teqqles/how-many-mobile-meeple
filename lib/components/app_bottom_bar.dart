import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';

/// The footer for pages that use the player's plays: how loading them is
/// going, when it matters, above the shared footer.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key});

  @override
  Widget build(BuildContext context) => const Column(
    mainAxisSize: MainAxisSize.min,
    children: [PlaysLoadingIndicator(), AppFooter()],
  );
}
