import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/js.dart' as js;

/// Loads a deferred library, trying once more if the first attempt fails.
///
/// On the web each deferred library is a separate file fetched on demand. A
/// dropped connection, or a browser holding files from an older release, makes
/// that fetch fail, and without a retry the caller waits for ever.
Future<void> loadDeferred(
  Future<void> Function() load, {
  Duration retryAfter = const Duration(milliseconds: 500),
}) async {
  try {
    await load();
  } catch (_) {
    await Future<void>.delayed(retryAfter);
    await load();
  }
}

/// Reloads the page, which fetches a matching set of files for the current
/// release. Does nothing off the web.
void reloadPage() {
  if (!kIsWeb) return;
  try {
    js.context.callMethod('eval', ['window.location.reload()']);
  } catch (_) {}
}

/// Shown in place of a part of the app whose code could not be loaded.
class DeferredLoadFailed extends StatelessWidget {
  final VoidCallback onReload;

  const DeferredLoadFailed({super.key, this.onReload = reloadPage});

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('deferred-load-failed'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 40),
            const SizedBox(height: 12),
            const Text(
              "Couldn't load this part of the app.",
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('deferred-load-reload'),
              onPressed: onReload,
              icon: const Icon(Icons.refresh),
              label: const Text('Reload'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loads a deferred library, then shows the page it gates. The load future is
/// memoized so ancestor rebuilds reuse it rather than remounting the page.
class DeferredPage extends StatefulWidget {
  final Future<void> Function() loadLibrary;
  final Widget Function() builder;
  final Duration retryAfter;

  const DeferredPage({
    super.key,
    required this.loadLibrary,
    required this.builder,
    this.retryAfter = const Duration(milliseconds: 500),
  });

  @override
  State<DeferredPage> createState() => _DeferredPageState();
}

class _DeferredPageState extends State<DeferredPage> {
  late final Future<void> _future = loadDeferred(
    widget.loadLibrary,
    retryAfter: widget.retryAfter,
  );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (snapshot.hasError) {
            return const Scaffold(body: DeferredLoadFailed());
          }
          return widget.builder();
        }
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    );
  }
}
