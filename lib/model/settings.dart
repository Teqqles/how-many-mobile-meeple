import 'package:how_many_mobile_meeple/model/setting.dart';

class Settings {
  static Setting fieldsToReturnFromApi = Setting(
    "fieldsToUse",
    header: "Bgg-Field-Whitelist",
    value: "id,name,maxplayers,minplayers,minplaytime,maxplaytime,image,thumbnail,stats,lastmodified",
    enabled: true,
  );

  static Setting filterNumberOfPlayers = Setting(
    "numberOfPlayers",
    header: "Bgg-Filter-Player-Count",
    value: 5,
  );

  static Setting filterMinimumTimeToPlay = Setting(
    "minimumTimeToPlay",
    header: "Bgg-Filter-Min-Duration",
    value: 30,
  );

  static Setting filterMaximumTimeToPlay = Setting(
    "maximumTimeToPlay",
    header: "Bgg-Filter-Max-Duration",
    value: 90,
  );

  static Setting filterComplexity = Setting(
    "complexity",
    header: "Bgg-Filter-Complexity",
    value: 0.0,
  );

  static Setting filterUsingUserRecommendations = Setting(
    "useUserRecommendedFilters",
    header: "Bgg-Filter-Using-Recommended-Players",
    value: true,
    enabled: true,
  );

  static Setting filterMechanics = Setting(
    "mechanicsFilters",
    header: "Bgg-Filter-Mechanic",
    value: <String>[],
  );

  static Setting filterUseAllMechanics = Setting(
    "useAllMechanicsFilters",
    value: false,
    enabled: true,
  );

  static Setting filterIncludesExpansions = Setting(
    "includeExpansions",
    header: "Bgg-Include-Expansions",
    value: false,
    enabled: true,
  );

  static Setting filterMinRating = Setting(
    "minimumRating",
    header: "Bgg-Filter-Min-Rating",
    value: 5.0,
  );

  static Setting filterShelfOfShameOnly = Setting(
    "shelfOfShameOnly",
    value: false,
    enabled: false,
  );

  /// Whether the user tracks their plays: off, nothing play-based shows and
  /// no plays are fetched.
  static Setting trackPlays = Setting("trackPlays", value: true, enabled: true);

  static Setting preferAdvancedMode = Setting(
    "preferAdvancedMode",
    value: false,
    enabled: true,
  );

  static Setting themeMode = Setting(
    "themeMode",
    value: "system",
    enabled: true,
  );

  static Setting gameNightMode = Setting(
    "gameNightMode",
    value: false,
    enabled: true,
  );

  static Setting gameNightDurationMinutes = Setting(
    "gameNightDurationMinutes",
    value: 180,
    enabled: true,
  );

  /// Carries a shared lineup's game ids in a permalink (see GameNightPermalink).
  /// Disabled by default so it rides along only in a deliberately shared link,
  /// never in a normal request or the everyday URL.
  static Setting gameNightLineup = Setting(
    "gameNightLineup",
    value: "",
    enabled: false,
  );

  /// The only pool filter a game night applies. Disabled means "any player
  /// count", so the evening starts from the whole collection - the guided-flow
  /// filters the user set for one-game picks never leak in.
  static Setting gameNightPlayerCount = Setting(
    "gameNightPlayerCount",
    value: 4,
    enabled: false,
  );

  /// Whether a long evening ends with a wind-down "outro" game. On by default;
  /// the outro only appears above the planner's long-night threshold anyway.
  static Setting gameNightOutro = Setting(
    "gameNightOutro",
    value: true,
    enabled: true,
  );

  static Settings defaultSettings() => Settings(
    Map.from({
      Settings.fieldsToReturnFromApi.name: Settings.fieldsToReturnFromApi
          .clone(),
      Settings.filterMinimumTimeToPlay.name: Settings.filterMinimumTimeToPlay
          .clone(),
      Settings.filterMaximumTimeToPlay.name: Settings.filterMaximumTimeToPlay
          .clone(),
      Settings.filterNumberOfPlayers.name: Settings.filterNumberOfPlayers
          .clone(),
      Settings.filterUsingUserRecommendations.name: Settings
          .filterUsingUserRecommendations
          .clone(),
      Settings.filterIncludesExpansions.name: Settings.filterIncludesExpansions
          .clone(),
      Settings.filterMechanics.name: Settings.filterMechanics.clone(),
      Settings.filterUseAllMechanics.name: Settings.filterUseAllMechanics
          .clone(),
      Settings.filterComplexity.name: Settings.filterComplexity.clone(),
      Settings.filterMinRating.name: Settings.filterMinRating.clone(),
      Settings.filterShelfOfShameOnly.name: Settings.filterShelfOfShameOnly
          .clone(),
      Settings.trackPlays.name: Settings.trackPlays.clone(),
      Settings.preferAdvancedMode.name: Settings.preferAdvancedMode.clone(),
      Settings.themeMode.name: Settings.themeMode.clone(),
      Settings.gameNightMode.name: Settings.gameNightMode.clone(),
      Settings.gameNightDurationMinutes.name: Settings.gameNightDurationMinutes
          .clone(),
      Settings.gameNightLineup.name: Settings.gameNightLineup.clone(),
      Settings.gameNightPlayerCount.name: Settings.gameNightPlayerCount.clone(),
      Settings.gameNightOutro.name: Settings.gameNightOutro.clone(),
    }),
  );

  Map<String, Setting> _settings = Map<String, Setting>();

  Map<String, Setting> get allSettings => _settings;

  Map<String, Setting> get changedSettings {
    var defaults = defaultSettings();
    Map<String, Setting> filteredSettings = Map.from(_settings);
    filteredSettings.removeWhere(
      (_, setting) =>
          !setting.enabled || defaults.allSettings.values.contains(setting),
    );
    return filteredSettings;
  }

  Map<String, Setting> get enabledSettings {
    Map<String, Setting> filteredSettings = Map.from(_settings);
    filteredSettings[fieldsToReturnFromApi.name] = fieldsToReturnFromApi;
    filteredSettings.removeWhere((_, setting) => !setting.enabled);
    return filteredSettings;
  }

  Settings(this._settings);

  Setting setting(String name) {
    // Return the setting if it exists, otherwise try to get from defaults
    // This handles cases where old URLs or persisted data reference removed settings
    if (_settings.containsKey(name)) {
      return _settings[name]!;
    }

    // Try to get from default settings
    final defaults = defaultSettings();
    if (defaults._settings.containsKey(name)) {
      return defaults._settings[name]!;
    }

    // Setting doesn't exist - return a disabled placeholder to avoid crashes
    return Setting(name, value: null, enabled: false);
  }

  static int inferMinTime(int maxTime) => (maxTime * 0.5).floor();

  void updateSetting(Setting setting) => _settings[setting.name] = setting;

  void updateAllSettings(Settings settings) {
    _settings.addAll(settings.allSettings);
  }

  toJson() {
    return {'settings': allSettings};
  }

  Map<String, String> toQueryParameters() =>
      allSettings.map((_, setting) => MapEntry(setting.name, setting.value));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Settings &&
          runtimeType == other.runtimeType &&
          allSettings.toString() == other.allSettings.toString();

  @override
  int get hashCode => allSettings.toString().hashCode;

  @override
  String toString() => allSettings.toString();

  Settings clone() => Settings(Map.from(allSettings));
}
