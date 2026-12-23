import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/analytics.dart';
import '../analytics/app_events.dart';
import '../app_page.dart';
import '../components/disclaimer_text.dart';
import '../components/feature_drawer.dart';
import '../components/list_empty_state.dart';
import '../how_many_meeple_app_bar.dart';
import '../model/model.dart';
import '../platform/router.dart' as r;
import '../play_log/link_opener.dart';
import '../play_log/locator_stub.dart'
    if (dart.library.js_interop) '../play_log/locator_web.dart'
    as device;
import '../play_log/places.dart';
import 'cafe.dart';
import 'cafe_directory.dart';
import 'cafe_ordering.dart';

/// Finds a board game cafe by name or town, or the nearest ones first. The
/// whole list is here, so where the user is never leaves the device.
class CafePickerPage extends StatefulWidget {
  final CafeDirectory? directory;

  /// Finds where the user is; null uses the device's own way, if it has one.
  final Locator? locator;
  final Future<bool> Function() isLocationAllowed;
  final LinkOpener openLink;

  const CafePickerPage({
    super.key,
    this.directory,
    this.locator,
    this.isLocationAllowed = device.isLocationAllowed,
    this.openLink = openOutsideApp,
  });

  static final Uri suggestLink = Uri.https(
    'github.com',
    '/Teqqles/how-many-mobile-meeple/issues/new',
    {
      'title': 'Suggest a cafe',
      'body':
          'Cafe name:\nTown:\nWebsite:\n'
          'BoardGameGeek username or geeklists with its games:\n',
    },
  );

  @override
  State<CafePickerPage> createState() => _CafePickerPageState();
}

class _CafePickerPageState extends State<CafePickerPage> with AppPage {
  final TextEditingController _search = TextEditingController();
  late Future<List<Cafe>> _cafes = _load();
  Position? _position;
  bool _locating = false;
  bool _locationFailed = false;

  Locator? get _locator => widget.locator ?? device.deviceLocator;

  Future<List<Cafe>> _load() =>
      (widget.directory ?? CafeDirectory.instance).cafes();

  @override
  void initState() {
    super.initState();
    _locateIfAllowed();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppModel.of(context, listen: false).ensureLoaded();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Sorts by distance without a tap, but only where that asks nothing.
  Future<void> _locateIfAllowed() async {
    if (_locator == null) return;
    try {
      if (!await widget.isLocationAllowed()) return;
    } catch (_) {
      return; // The browser won't say, so wait to be asked.
    }
    if (mounted) await _locate();
  }

  Future<void> _locate() async {
    final locator = _locator;
    if (locator == null || _locating) return;
    setState(() {
      _locating = true;
      _locationFailed = false;
    });
    Position? position;
    try {
      position = await locator();
    } catch (_) {
      // Refused or not found: the note below the search box says so.
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _position = position ?? _position;
      _locationFailed = position == null;
    });
  }

  void _retry() => setState(() {
    _cafes = _load();
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: HowManyMeepleAppBar('Board Game Cafes', context: context),
    drawer: const FeatureDrawer(),
    endDrawer: pageDrawer(context),
    bottomNavigationBar: const AppFooter(),
    body: FutureBuilder<List<Cafe>>(
      future: _cafes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return ListEmptyState(
            icon: Icons.cloud_off,
            title: "Couldn't load cafes",
            description: 'Check your connection and try again.',
            action: FilledButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _buildCafes(context, snapshot.data!),
          ),
        );
      },
    ),
  );

  Widget _buildCafes(BuildContext context, List<Cafe> all) {
    final matching = [
      for (final cafe in all)
        if (matchesCafe(cafe, _search.text)) cafe,
    ];
    final List<({Cafe cafe, double? metres})> rows = switch (_position) {
      final position? => byDistance(matching, position),
      null => [for (final cafe in byTown(matching)) (cafe: cafe, metres: null)],
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Cafe or town',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (_locator != null && _position == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _locating
                    ? null
                    : () {
                        context.analytics.cafeLocationUsed();
                        _locate();
                      },
                icon: const Icon(Icons.my_location),
                label: Text(_locating ? 'Finding you…' : 'Use my location'),
              ),
            ),
          ),
        if (_locationFailed)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              "Couldn't find where you are, so cafes are listed by town.",
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: rows.isEmpty
              ? ListEmptyState(
                  icon: Icons.local_cafe,
                  title: 'No cafes match',
                  description: "Know one that's missing?",
                  action: _suggestButton(),
                )
              : ListView.builder(
                  itemCount: rows.length + 1,
                  itemBuilder: (context, index) => index == rows.length
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(child: _suggestButton()),
                        )
                      : _buildCafe(context, rows[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildCafe(BuildContext context, ({Cafe cafe, double? metres}) row) =>
      Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(
            Icons.local_cafe,
            color: Theme.of(context).colorScheme.secondary,
          ),
          title: Text(row.cafe.name),
          subtitle: Text(row.cafe.town),
          trailing: switch (row.metres) {
            final metres? => Text(distanceLabel(metres)),
            null => const Icon(Icons.chevron_right),
          },
          onTap: () => context.push(
            r.Router.cafePath(row.cafe.id),
            extra: CafeEntry.picker.wireName,
          ),
        ),
      );

  Widget _suggestButton() => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurface,
    ),
    onPressed: () => widget.openLink(CafePickerPage.suggestLink),
    icon: const Icon(Icons.add_location_alt_outlined),
    label: const Text('Suggest a cafe'),
  );
}
