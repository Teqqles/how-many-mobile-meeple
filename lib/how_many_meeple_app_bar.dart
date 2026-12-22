import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'analytics/analytics.dart';
import 'analytics/app_events.dart';
import 'app_common.dart';
import 'components/share_link.dart';
import 'model/model.dart';
import 'platform/router.dart' as r;
import 'save_dialog.dart';

class HowManyMeepleAppBar extends AppBar {
  HowManyMeepleAppBar(
    String subtitle, {
    required BuildContext context,
    bool hasSaveDialog = false,
    bool isHomePage = false,
    String? helpSection,
    String? shareSearchRoute,
    AppModel? model,
    List<Widget> actions = const [],
  }) : super(
         backgroundColor: Theme.of(context).colorScheme.primary,
         foregroundColor: Theme.of(context).colorScheme.onPrimary,
         leading: Builder(
           builder: (ctx) => isHomePage
               ? IconButton(
                   icon: const Icon(Icons.menu),
                   tooltip: 'Menu',
                   onPressed: () => Scaffold.of(ctx).openDrawer(),
                 )
               : Row(
                   mainAxisSize: MainAxisSize.min,
                   children: [
                     IconButton(
                       icon: const Icon(Icons.menu),
                       tooltip: 'Menu',
                       onPressed: () => Scaffold.of(ctx).openDrawer(),
                     ),
                     IconButton(
                       icon: const Icon(Icons.arrow_back),
                       tooltip: 'Back',
                       onPressed: () {
                         if (ctx.canPop()) {
                           ctx.pop();
                         } else {
                           ctx.go(r.Router.homeRoute);
                         }
                       },
                     ),
                   ],
                 ),
         ),
         leadingWidth: isHomePage ? null : 96,
         titleSpacing: isHomePage ? null : 0,
         title: Column(
           mainAxisAlignment: MainAxisAlignment.center,
           crossAxisAlignment: CrossAxisAlignment.start,
           children: <Widget>[
             Builder(
               builder: (ctx) => Tooltip(
                 message: 'Home',
                 child: InkWell(
                   onTap: () => ctx.go(r.Router.homeRoute),
                   child: const FittedBox(
                     fit: BoxFit.scaleDown,
                     child: Text(AppCommon.appTitle),
                   ),
                 ),
               ),
             ),
             Text(subtitle, style: const TextStyle(fontSize: 12)),
           ],
         ),
         actions: [
           Row(
             mainAxisSize: MainAxisSize.min,
             children: [
               Builder(
                 builder: (ctx) => IconButton(
                   icon: const Icon(Icons.help_outline, size: 20),
                   tooltip: 'Help',
                   visualDensity: VisualDensity.compact,
                   onPressed: () => ctx.push(
                     helpSection == null
                         ? r.Router.helpRoute
                         : '${r.Router.helpRoute}/$helpSection',
                   ),
                 ),
               ),
               Builder(
                 builder: (ctx) => IconButton(
                   icon: const Icon(Icons.favorite, size: 20),
                   tooltip: 'Favourites',
                   visualDensity: VisualDensity.compact,
                   onPressed: () => ctx.push(r.Router.favouritesRoute),
                 ),
               ),
               if (shareSearchRoute != null)
                 Builder(
                   builder: (ctx) => IconButton(
                     icon: const Icon(Icons.share, size: 20),
                     tooltip: 'Share this search',
                     visualDensity: VisualDensity.compact,
                     onPressed: () async {
                       final analytics = ctx.analytics;
                       final via = await shareLink(
                         ctx,
                         url: r.Router.searchPermalink(
                           shareSearchRoute,
                           AppModel.of(ctx, listen: false),
                         ),
                         title: 'My game search on How Many Meeple',
                       );
                       analytics.searchShared(via);
                     },
                   ),
                 ),
               if (hasSaveDialog && model != null)
                 IconButton(
                   icon: const Icon(Icons.save, size: 20),
                   tooltip: 'Save Settings',
                   visualDensity: VisualDensity.compact,
                   onPressed: () => showDialog(
                     context: context,
                     builder: (context) => SaveDialog(model: model),
                   ),
                 ),
               ...actions,
               Builder(
                 builder: (ctx) => IconButton(
                   icon: const Icon(Icons.settings, size: 20),
                   tooltip: 'Settings',
                   visualDensity: VisualDensity.compact,
                   onPressed: () => Scaffold.of(ctx).openEndDrawer(),
                 ),
               ),
             ],
           ),
         ],
       );
}
