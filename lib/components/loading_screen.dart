import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:how_many_mobile_meeple/components/loading_fun_facts.dart';
import 'package:how_many_mobile_meeple/components/loading_message.dart';
import 'package:how_many_mobile_meeple/components/page_loading.dart';

/// Fills a page while its games load: a big spinner, one line on how it's
/// going and a fun fact to pass the time.
class LoadingScreen extends StatelessWidget {
  static const findingGames = 'Finding games to play';

  final String message;

  const LoadingScreen({super.key, this.message = findingGames});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.secondary;
    final spinnerSize = (MediaQuery.sizeOf(context).width / 2).clamp(
      0.0,
      200.0,
    );
    return PageLoading(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpinKitCubeGrid(
                size: spinnerSize,
                itemBuilder: (context, index) {
                  final isLight = (index ~/ 3 + index % 3) % 2 == 0;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      color: isLight ? color : color.withValues(alpha: 0.5),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              LoadingMessage(message),
              const SizedBox(height: 16),
              const LoadingFunFacts(),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small spinner for a page waiting on something quicker, which says why
/// only when BGG makes it a long wait.
class LoadingSpinner extends StatelessWidget {
  const LoadingSpinner({super.key});

  @override
  Widget build(BuildContext context) => const PageLoading(
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [CircularProgressIndicator(), LoadingMessage()],
      ),
    ),
  );
}
