@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/setting.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/platform/router.dart';
import 'package:how_many_mobile_meeple/platform/web/url_fragment_extractor.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_api_client.dart';

/// On load, Flutter web routes on the path plus query of the shared URL.
String _locationOf(String url) {
  final uri = Uri.parse(url);
  return uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
}

void _set(AppModel model, Setting base, Object value) {
  final setting = model.settings.setting(base.name)
    ..value = value
    ..enabled = true;
  model.settings.updateSetting(setting);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaysService.clearCache();
    HttpRetryClient.setDelayFunction((_) => Future.value());
    HttpRetryClient.setTestClient(mockApiClient());
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    PlaysService.clearCache();
  });

  Future<AppModel> sender() async {
    final model = AppModel();
    await model.replaceItems(Items([Item('teqqles'), Item('dragonc')]));
    return model;
  }

  test('the link opens the same page with the same sources', () async {
    final url = Router.searchPermalink(Router.listRoute, await sender());

    final extractor = UrlFragmentExtractor.fromLocation(_locationOf(url));
    expect(Uri.parse(url).path, startsWith('${Router.listRoute}/'));
    expect(
      extractor.extractItems().itemList.map((i) => i.name),
      containsAll(['teqqles', 'dragonc']),
    );
  });

  test('the link carries the search filters', () async {
    final model = await sender();
    _set(model, Settings.filterNumberOfPlayers, 2);
    _set(model, Settings.filterMaximumTimeToPlay, 60);

    final url = Router.searchPermalink(Router.randomRoute, model);
    final settings = UrlFragmentExtractor.fromLocation(_locationOf(url))
        .extractSettings();

    expect(Uri.parse(url).path, startsWith('${Router.randomRoute}/'));
    final players = settings.setting(Settings.filterNumberOfPlayers.name);
    expect(players.enabled, isTrue);
    expect(players.getInt(), 2);
    final maxTime = settings.setting(Settings.filterMaximumTimeToPlay.name);
    expect(maxTime.enabled, isTrue);
    expect(maxTime.getInt(), 60);
  });

  test('the link leaves the sender\'s personal preferences out', () async {
    final model = await sender();
    _set(model, Settings.themeMode, 'dark');
    _set(model, Settings.preferAdvancedMode, true);
    _set(model, Settings.gameNightMode, true);

    final url = Router.searchPermalink(Router.listRoute, model);

    expect(url, isNot(contains(Settings.themeMode.name)));
    expect(url, isNot(contains(Settings.preferAdvancedMode.name)));
    expect(url, isNot(contains(Settings.gameNightMode.name)));
  });

  test('sharing leaves the sender\'s live settings untouched', () async {
    final model = await sender();
    _set(model, Settings.themeMode, 'dark');

    Router.searchPermalink(Router.listRoute, model);

    expect(model.settings.setting(Settings.themeMode.name).getString(), 'dark');
  });
}
