import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/platform/deferred_load.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/game_night/game_night_content.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/guided_flow/step1_select_source.dart';
import 'package:how_many_mobile_meeple/guided_flow/step2_whos_playing.dart';
import 'package:how_many_mobile_meeple/guided_flow/step3_time_available.dart';
import 'package:how_many_mobile_meeple/guided_flow/step4_game_style.dart';
import 'package:how_many_mobile_meeple/guided_flow/step5_final_actions.dart';
import 'package:how_many_mobile_meeple/components/home_banner.dart';
import 'package:how_many_mobile_meeple/components/pwa_update_banner.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/empty_widget.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:package_info_plus/package_info_plus.dart';

import 'package:how_many_mobile_meeple/guided_flow/advanced_mode_widget.dart'
    deferred as advanced_mode;
import 'package:how_many_mobile_meeple/components/feature_drawer.dart'
    deferred as feature_drawer;
import 'package:how_many_mobile_meeple/components/quick_pick_sheet.dart'
    deferred as quick_pick;

/// Main guided flow homepage supporting two modes:
/// 1. Guided Flow Mode (default) - step-by-step onboarding
/// 2. Advanced Mode - full-control interface for power users
class GuidedFlowHomePage extends StatefulWidget with AppPage {
  static final String route = "Guided-flow-home-page";

  @override
  State<GuidedFlowHomePage> createState() => _GuidedFlowHomePageState();
}

class _GuidedFlowHomePageState extends State<GuidedFlowHomePage> {
  int _currentStep = 0;
  bool _showAdvancedMode = false;
  bool _showGameNight = false;

  final int _totalSteps = 5;

  bool _advancedModeLoaded = false;
  bool _advancedModeFailed = false;
  bool _featureDrawerLoaded = false;
  bool _featureDrawerFailed = false;
  bool _quickPickLoaded = false;
  bool _routeApplied = false;

  @override
  void initState() {
    super.initState();
    // A failed load shows a way to reload instead of a spinner that never ends.
    loadDeferred(feature_drawer.loadLibrary).then(
      (_) {
        if (mounted) setState(() => _featureDrawerLoaded = true);
      },
      onError: (Object _) {
        if (mounted) setState(() => _featureDrawerFailed = true);
      },
    );
    loadDeferred(advanced_mode.loadLibrary).then(
      (_) {
        if (mounted) setState(() => _advancedModeLoaded = true);
      },
      onError: (Object _) {
        if (mounted) setState(() => _advancedModeFailed = true);
      },
    );
    loadDeferred(quick_pick.loadLibrary).then((_) {
      if (mounted) _quickPickLoaded = true;
    }, onError: (Object _) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Apply this route's URL model once per mount. A browser URL change pushes a
    // fresh home page, so re-visiting a shared Game Night link re-reads its
    // lineup from the URL. Doing it here (once per mount) rather than in build()
    // means it never clobbers edits the user makes while a link is open.
    if (!_routeApplied) {
      _routeApplied = true;
      // Only present when built under the app's GoRouter; widget tests may pump
      // this page on a bare MaterialApp, where there is no route URL to apply.
      if (GoRouter.maybeOf(context) != null) {
        final location = GoRouterState.of(context).uri.toString();
        AppModel.of(context, listen: false).applyRouteUrl(location);
      }
    }
  }

  void _syncAdvancedMode(AppModel model) {
    final value = model.settings.setting('preferAdvancedMode').getBool();
    if (value != _showAdvancedMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // A stacked duplicate home page may be disposed before this fires (see
        // HomeRouteDedupObserver), so guard against setState after dispose.
        if (mounted) setState(() => _showAdvancedMode = value);
      });
    }
  }

  void _syncGameNightMode(AppModel model) {
    final value =
        _modeFromBareRoute() ??
        model.settings.setting(Settings.gameNightMode.name).getBool();
    if (value != _showGameNight) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _showGameNight = value);
      });
    }
  }

  /// The mode a bare home route names by its path, or null when the location
  /// carries the mode in its settings instead. Reading [GoRouterState] here
  /// makes back/forward rebuild and re-sync this page.
  bool? _modeFromBareRoute() {
    if (GoRouter.maybeOf(context) == null) return null;
    final path = GoRouterState.of(context).uri.path;
    if (path == r.Router.homeRoute) return false;
    if (path == r.Router.gameNightRoute) return true;
    return null;
  }

  void _setGameNightMode(AppModel model, bool value) {
    context.analytics.modeSwitched(value ? AppMode.gameNight : AppMode.oneGame);
    final setting = model.settings.setting(Settings.gameNightMode.name);
    setting.value = value;
    setting.enabled = true;
    model.settings.updateSetting(setting);
    model.updateStore();
    setState(() => _showGameNight = value);
    // Mirror the mode into the URL so a copied link reopens it. The shared key
    // (Router._homePage) means this rewrites the address bar without remounting.
    final router = GoRouter.maybeOf(context);
    router?.go(value ? r.Router.gameNightRoute : r.Router.homeRoute);
  }

  Widget _buildModeToggle(BuildContext context, AppModel model) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SegmentedButton<bool>(
        segments: const [
          ButtonSegment(
            value: false,
            label: Text('One Game'),
            icon: Icon(Icons.casino),
          ),
          ButtonSegment(
            value: true,
            label: Text('Game Night'),
            icon: Icon(Icons.event),
          ),
        ],
        selected: {_showGameNight},
        onSelectionChanged: (selection) =>
            _setGameNightMode(model, selection.first),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        if (!model.hasLoadedPersistedData) {
          model.loadStoredData();
          model.refreshFromUrl();
        }

        _syncAdvancedMode(model);
        _syncGameNightMode(model);

        return Scaffold(
          appBar: HowManyMeepleAppBar(
            AppCommon.optionsPageTitle,
            hasSaveDialog: _showAdvancedMode && !_showGameNight,
            isHomePage: true,
            helpSection: 'home',
            model: model,
            context: context,
          ),
          drawer: _buildFeatureDrawer(),
          drawerEdgeDragWidth: 60,
          endDrawer: widget.pageDrawer(context),
          body: Column(
            children: [
              const PwaUpdateBanner(),
              const HomeBanner(),
              _buildModeToggle(context, model),
              Expanded(child: _buildModeBody(context, model)),
            ],
          ),
          bottomNavigationBar: _buildFooter(context),
          persistentFooterButtons:
              !_showGameNight &&
                  !_showAdvancedMode &&
                  _currentStep == _totalSteps - 1
              ? [widget.iconButtonGroup(context)]
              : null,
        );
      },
    );
  }

  Widget _buildModeBody(BuildContext context, AppModel model) {
    if (_showGameNight) return GameNightContent(model: model);
    if (_showAdvancedMode) return _buildAdvancedMode(context);
    return _buildGuidedFlow(context);
  }

  Widget _buildFeatureDrawer() {
    if (_featureDrawerLoaded) {
      return feature_drawer.FeatureDrawer();
    }
    if (_featureDrawerFailed) {
      return const Drawer(child: DeferredLoadFailed());
    }
    return const Drawer(child: Center(child: CircularProgressIndicator()));
  }

  /// Builds the guided flow with step progression
  Widget _buildGuidedFlow(BuildContext context) {
    return _DrawerAwareSwipeDetector(
      onSwipeLeft: () {
        final model = AppModel.of(context, listen: false);
        if (_currentStep < _totalSteps - 1) {
          final canProceed =
              _currentStep != 0 || model.items.itemList.isNotEmpty;
          if (canProceed) _goToStep(_currentStep + 1);
        }
      },
      onSwipeRight: () {
        _goToStep(_currentStep - 1);
      },
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Progress indicator
              _buildProgressIndicator(),
              const SizedBox(height: 24),

              // Current step content
              _buildCurrentStep(),

              const SizedBox(height: 24),

              // Navigation buttons (for steps 0-3)
              if (_currentStep < _totalSteps - 1) _buildStepNavigation(),
            ],
          ),
        ),
      ),
    );
  }

  /// Progress indicator showing current step with clickable step indicators
  Widget _buildProgressIndicator() {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        // Check if step 1 has items for validation
        final canAccessSteps = model.items.itemList.isNotEmpty;

        return Column(
          children: [
            Text(
              'Step ${_currentStep + 1} of $_totalSteps',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),

            // Clickable step indicators
            Row(
              children: List.generate(_totalSteps, (index) {
                final isAccessible = index == 0 || canAccessSteps;
                final isActive = index == _currentStep;
                final isCompleted = index < _currentStep;

                return Expanded(
                  child: GestureDetector(
                    onTap: isAccessible ? () => _goToStep(index) : null,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Container(
                        height: 8,
                        margin: EdgeInsets.only(
                          right: index < _totalSteps - 1 ? 4 : 0,
                        ),
                        decoration: BoxDecoration(
                          color: isCompleted || isActive
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: isActive
                            ? Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              )
                            : null,
                      ),
                    ),
                  ),
                );
              }),
            ),

            const SizedBox(height: 8),

            // Step labels
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildStepLabel(
                  0,
                  'Source',
                  canAccessSteps || _currentStep == 0,
                ),
                _buildStepLabel(1, 'Players', canAccessSteps),
                _buildStepLabel(2, 'Time', canAccessSteps),
                _buildStepLabel(3, 'Style', canAccessSteps),
                _buildStepLabel(4, 'Done', canAccessSteps),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildStepLabel(int stepIndex, String label, bool isAccessible) {
    final isActive = stepIndex == _currentStep;
    return InkWell(
      onTap: isAccessible ? () => _goToStep(stepIndex) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontSize: 10,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            color: isAccessible
                ? (isActive
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurface)
                : Theme.of(context).colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.5),
          ),
        ),
      ),
    );
  }

  /// Builds the current step widget
  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return const Step1SelectSource();
      case 1:
        return const Step2WhosPlaying();
      case 2:
        return const Step3TimeAvailable();
      case 3:
        return const Step4GameStyle();
      case 4:
        return Consumer<AppModel>(
          builder: (context, model, child) => Step5FinalActions(
            onSwitchToAdvanced: () {
              context.analytics.modeSwitched(AppMode.advanced);
              final setting = model.settings.setting('preferAdvancedMode');
              setting.value = true;
              model.updateStore();
            },
          ),
        );
      default:
        return const SizedBox();
    }
  }

  /// Moves the guided flow to [step], clamped to the flow, and records the
  /// step reached. Staying put (Next on the last step) records nothing.
  void _goToStep(int step) {
    final target = step.clamp(0, _totalSteps - 1);
    if (target == _currentStep) return;
    setState(() => _currentStep = target);
    final reached = GuidedStep.at(target);
    if (reached != null) context.analytics.guidedStepViewed(reached);
  }

  /// Step navigation buttons (Next/Skip)
  Widget _buildStepNavigation() {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        final canProceedFromStep1 =
            _currentStep != 0 || model.items.itemList.isNotEmpty;

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Back button (except on first step)
            if (_currentStep > 0)
              OutlinedButton.icon(
                onPressed: () => _goToStep(_currentStep - 1),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back'),
              )
            else
              const SizedBox.shrink(),

            Row(
              children: [
                // Skip button (not available on Step 1)
                if (_currentStep > 0)
                  TextButton(
                    onPressed: () => _goToStep(_currentStep + 1),
                    child: const Text('Skip'),
                  ),
                if (_currentStep > 0) const SizedBox(width: 8),

                // Next button
                FilledButton.icon(
                  onPressed: canProceedFromStep1
                      ? () => _goToStep(_currentStep + 1)
                      : null,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text('Next'),
                ),

                // Quick Pick button
                if (_currentStep < _totalSteps - 1) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(
                    onPressed: canProceedFromStep1
                        ? () => _showQuickPick(context)
                        : null,
                    icon: const Icon(Icons.bolt),
                    label: const Text('Quick Pick'),
                  ),
                ],

                // Finish button - skip straight to results
                if (_currentStep < _totalSteps - 1) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: canProceedFromStep1
                        ? () => _goToStep(_totalSteps - 1)
                        : null,
                    icon: const Icon(Icons.check),
                    label: const Text('Finish'),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }

  void _showQuickPick(BuildContext context) {
    if (_quickPickLoaded) {
      quick_pick.QuickPickSheet.show(context, from: EntryPoint.guided);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Quick Pick couldn't load yet."),
        action: SnackBarAction(label: 'Reload', onPressed: reloadPage),
      ),
    );
  }

  /// Builds the BGG attribution footer (required by BGG API usage guidelines)
  Widget _buildFooter(BuildContext context) {
    return Container(
      height: 60,
      color: Theme.of(context).highlightColor,
      child: FutureBuilder<Widget>(
        future: _footerDisplay(context),
        builder: (context, snapshot) {
          if (snapshot.hasData) return snapshot.data!;
          return EmptyWidget();
        },
      ),
    );
  }

  Future<Widget> _footerDisplay(BuildContext context) async {
    var version = await _getAppVersion();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Container(height: double.infinity, child: BGGAttribution()),
        Padding(
          padding: const EdgeInsets.only(right: 8.0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DisclaimerText("(v:$version)", context),
              const SizedBox(width: 4),
              Tooltip(
                message: 'About',
                child: GestureDetector(
                  onTap: () => context.push(r.Router.aboutRoute),
                  child: Icon(
                    Icons.info_outline,
                    size: 20,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<String> _getAppVersion() async {
    PackageInfo packageInfo = await PackageInfo.fromPlatform();
    return packageInfo.version;
  }

  /// Advanced mode - shows the full existing UI
  Widget _buildAdvancedMode(BuildContext context) {
    if (_advancedModeLoaded) {
      return _buildAdvancedModeContent(context);
    }
    if (_advancedModeFailed) return const DeferredLoadFailed();
    return const Center(child: CircularProgressIndicator());
  }

  Widget _buildAdvancedModeContent(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      context.analytics.modeSwitched(AppMode.guided);
                      final setting = model.settings.setting(
                        'preferAdvancedMode',
                      );
                      setting.value = false;
                      setting.enabled = true;
                      model.settings.updateSetting(setting);
                      await model.updateStore();
                    },
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back to Guided Flow'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                advanced_mode.AdvancedModeWidget(),
                const SizedBox(height: 16),
                widget.iconButtonGroup(context),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DrawerAwareSwipeDetector extends StatefulWidget {
  final VoidCallback onSwipeLeft;
  final VoidCallback onSwipeRight;
  final Widget child;

  const _DrawerAwareSwipeDetector({
    required this.onSwipeLeft,
    required this.onSwipeRight,
    required this.child,
  });

  @override
  State<_DrawerAwareSwipeDetector> createState() =>
      _DrawerAwareSwipeDetectorState();
}

class _DrawerAwareSwipeDetectorState extends State<_DrawerAwareSwipeDetector> {
  double? _startX;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        _startX = event.position.dx;
      },
      onPointerUp: (event) {
        final startX = _startX;
        _startX = null;
        if (startX == null) return;
        if (startX < 60) return;
        final dx = event.position.dx - startX;
        if (dx.abs() < 50) return;
        if (dx < 0) {
          widget.onSwipeLeft();
        } else {
          widget.onSwipeRight();
        }
      },
      child: widget.child,
    );
  }
}
