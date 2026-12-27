import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/board_game_item_input_widget.dart';
import 'package:how_many_mobile_meeple/components/board_game_item_list_widget.dart';
import 'package:how_many_mobile_meeple/components/complexity_filter_widget.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/mechanic_filter_widget.dart';
import 'package:how_many_mobile_meeple/components/player_filter_widget.dart';
import 'package:how_many_mobile_meeple/components/rating_filter_widget.dart';
import 'package:how_many_mobile_meeple/components/time_filter_widget.dart';

import 'package:how_many_mobile_meeple/components/home_banner.dart';

import 'app_page.dart';

import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';

import 'app_common.dart';

import 'how_many_meeple_app_bar.dart';

import 'package:how_many_mobile_meeple/model/model.dart';

class HomePage extends StatelessWidget with AppPage {
  static final String route = "Home-page";

  @override
  Widget build(BuildContext context) {
    final model = AppModel.of(context, listen: false);
    if (!model.hasLoadedPersistedData) {
      model.loadStoredData();
      model.refreshFromUrl();
    }
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        AppCommon.optionsPageTitle,
        hasSaveDialog: true,
        isHomePage: true,
        model: model,
        context: context,
      ),
      drawer: const FeatureDrawer(),
      drawerEdgeDragWidth: 60,
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const AppFooter(),
      body: const Column(
        children: <Widget>[
          HomeBanner(),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: <Widget>[
                  BoardGameItemInputWidget(),
                  BoardGameItemListWidget(),
                  TimeFilterWidget(),
                  PlayerFilterWidget(),
                  ComplexityFilterWidget(),
                  RatingFilterWidget(),
                  MechanicFilterWidget(),
                ],
              ),
            ),
          ),
        ],
      ),
      persistentFooterButtons: [iconButtonGroup(context)],
    );
  }
}
