import 'package:flutter/material.dart';

/// Marks [child] as the page's own word on what's loading. While it shows,
/// [UnlessPageLoading] elsewhere on the page stays quiet, so a page never
/// says it is loading twice.
class PageLoading extends StatefulWidget {
  final Widget child;

  const PageLoading({super.key, required this.child});

  @override
  State<PageLoading> createState() => _PageLoadingState();
}

class _PageLoadingState extends State<PageLoading> {
  _Claims? _claims;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final claims = _Claims.of(context);
    if (identical(claims, _claims)) return;
    _claims?.change(-1);
    _claims = claims..change(1);
  }

  @override
  void dispose() {
    _claims?.change(-1);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Shows [child] only while no [PageLoading] is on the same page.
class UnlessPageLoading extends StatelessWidget {
  final Widget child;

  const UnlessPageLoading({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final claims = _Claims.of(context);
    return ListenableBuilder(
      listenable: claims,
      builder: (context, child) =>
          claims.any ? const SizedBox.shrink() : child!,
      child: child,
    );
  }
}

/// The [PageLoading]s on one page. Kept by route: pages under the current one
/// stay built, and must not silence it.
class _Claims extends ChangeNotifier {
  static final _byRoute = Expando<_Claims>();
  static final _noRoute = Object();

  int _count = 0;

  bool get any => _count > 0;

  static _Claims of(BuildContext context) =>
      _byRoute[ModalRoute.of(context) ?? _noRoute] ??= _Claims();

  /// Tells listeners after the frame: claims come and go while the tree
  /// builds, when nothing can be marked for rebuilding.
  void change(int by) {
    _count += by;
    WidgetsBinding.instance.addPostFrameCallback((_) => notifyListeners());
  }
}
