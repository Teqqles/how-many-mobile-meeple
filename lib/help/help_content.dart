import 'package:flutter/material.dart';

/// A single point of guidance within a help section.
class HelpItem {
  final IconData icon;
  final String title;
  final String body;

  const HelpItem({required this.icon, required this.title, required this.body});
}

/// A page-scoped group of help items. [id] matches the page it describes so
/// the help page can scroll straight to the relevant guidance.
class HelpSection {
  final String id;
  final IconData icon;
  final String title;
  final String summary;
  final List<HelpItem> items;

  const HelpSection({
    required this.id,
    required this.icon,
    required this.title,
    required this.summary,
    required this.items,
  });
}

/// Static help content for the whole app. Each section maps to a page via its
/// [HelpSection.id]; the app bar passes that id so help opens in context.
class HelpContent {
  // Section ids - kept in sync with the ids passed by each page's app bar.
  static const String home = 'home';
  static const String list = 'list';
  static const String random = 'random';
  static const String favourites = 'favourites';
  static const String playLog = 'play-log';
  static const String shelfOfShame = 'shelf-of-shame';
  static const String collectionInsights = 'collection-insights';
  static const String settings = 'settings';
  static const String gameDetail = 'game-detail';

  static const List<HelpSection> sections = [
    HelpSection(
      id: home,
      icon: Icons.home_outlined,
      title: 'Finding Games',
      summary:
          'The home screen walks you through five steps to find the right '
          'game for your group. Swipe or tap the step dots to move around - '
          'you can also jump straight to results with Finish or Quick Pick.',
      items: [
        HelpItem(
          icon: Icons.source,
          title: 'Step 1 - Source',
          body:
              'Choose where your games come from: Trending pulls the hottest '
              'games on BoardGameGeek (no account needed), Collection searches '
              'your own BGG collection by username, and Geeklist uses a '
              'community list ID. You can add several sources at once and set a '
              'primary player with the crown icon.',
        ),
        HelpItem(
          icon: Icons.people_outline,
          title: 'Step 2 - Players',
          body:
              'Set how many people are playing with the slider or a quick '
              'preset. Recommendations are filtered to games that support that '
              'player count.',
        ),
        HelpItem(
          icon: Icons.schedule,
          title: 'Step 3 - Time',
          body:
              'Drag the two handles to set the shortest and longest play '
              'time you want. Presets below cover common session lengths.',
        ),
        HelpItem(
          icon: Icons.tune,
          title: 'Step 4 - Style',
          body:
              'Set game weight from Light to Expert (leave at 0 for any), '
              'and tap mechanic chips to prefer certain game types. Leave '
              'mechanics unselected to include everything.',
        ),
        HelpItem(
          icon: Icons.check_circle_outline,
          title: 'Step 5 - Results',
          body:
              'From here you can view the full matching list, pick one random '
              'game, or save your current filters to reload later.',
        ),
        HelpItem(
          icon: Icons.bolt,
          title: 'Advanced Mode',
          body:
              'Prefer all controls on one screen? Switch to Advanced Mode '
              'from Step 5 or the settings drawer. Toggle "Always Use Advanced '
              'Mode" to make it the default.',
        ),
      ],
    ),
    HelpSection(
      id: list,
      icon: Icons.format_list_numbered,
      title: 'Game List',
      summary:
          'The list shows every game matching your filters, with thumbnails '
          'and ratings.',
      items: [
        HelpItem(
          icon: Icons.swipe,
          title: 'Swipe Actions',
          body:
              'Swipe a game right to add it to Favourites, or left to ignore '
              'it so it stays out of future results.',
        ),
        HelpItem(
          icon: Icons.touch_app,
          title: 'Open a Game',
          body:
              'Tap any game to see its full details, including player counts, '
              'play time, and a link to BoardGameGeek.',
        ),
      ],
    ),
    HelpSection(
      id: random,
      icon: Icons.casino,
      title: 'Random Game',
      summary:
          'Beat decision paralysis - this picks one game at random from your '
          'filtered results.',
      items: [
        HelpItem(
          icon: Icons.refresh,
          title: 'Pick Again',
          body:
              'Not feeling it? Roll again for another game from the same '
              'filtered set.',
        ),
      ],
    ),
    HelpSection(
      id: favourites,
      icon: Icons.favorite,
      title: 'Favourites & Ignored',
      summary:
          'Your saved and hidden games live here, reachable from the heart '
          'icon and the menu.',
      items: [
        HelpItem(
          icon: Icons.favorite_border,
          title: 'Favourites',
          body:
              'Games you swipe right on, or tap the heart on, are saved here '
              'for quick access.',
        ),
        HelpItem(
          icon: Icons.visibility_off_outlined,
          title: 'Ignored Games',
          body:
              'Games you swipe left on are hidden from future results. Open '
              'Ignored Games from the menu to restore them.',
        ),
      ],
    ),
    HelpSection(
      id: playLog,
      icon: Icons.history,
      title: 'Play History',
      summary: 'Keep a record of the games you have played and when.',
      items: [
        HelpItem(
          icon: Icons.add,
          title: 'Logging Plays',
          body:
              'Record a play with Log a Play, here or in the menu, or with '
              'Played it on a game. Open More details to add how long it '
              'took, where you played and any comments. The duration starts '
              'as the game\'s minimum playtime. Use my location picks a place '
              'you named there before; its position stays on this device, as '
              'does your history. Tap a play logged here to change or '
              'remove it. Plays from BoardGameGeek open with a link to '
              'manage them there.',
        ),
        HelpItem(
          icon: Icons.send_outlined,
          title: 'Post to BG Stats',
          body:
              'On a phone or tablet, saves the play and opens it in the BG '
              'Stats app, ready to '
              'import. In your history, plays logged here have a BG Stats '
              'button of their own; posting one again updates it there. If BG Stats then '
              'posts it to BoardGameGeek for you, it still counts once here '
              'and gains a BGG badge.',
        ),
        HelpItem(
          icon: Icons.qr_code_2,
          title: 'Share a Play',
          body:
              'After logging a play, or beside any play in your history, '
              'Share shows a QR code. That includes plays from '
              'BoardGameGeek. Friends scan it with their '
              'phone camera to add the play to their own history here or to '
              'BG Stats, or you can send them the link. Pick BG Stats above '
              'the code to open it there directly. The players, with any BGG '
              'usernames, scores, date and place are shared; your comments '
              'are not.',
        ),
        HelpItem(
          icon: Icons.swap_horiz,
          title: 'Logging in BG Stats Instead',
          body:
              'On a phone or tablet, turn on Log plays in BG Stats in '
              'Settings and Played it opens a new play in BG Stats with the game '
              'already chosen. So is the location, if you have named the '
              'place with Use my location and your browser still lets us see '
              'where you are. Those plays only appear here if BG Stats posts '
              'them to BoardGameGeek.',
        ),
        HelpItem(
          icon: Icons.grid_view,
          title: 'Thumbnail View',
          body:
              'Switch the history to thumbnails with the toggle at the top: '
              'one tile per game for each month, under year and month '
              'headings, with the number of plays that month on its corner. '
              'A gold, silver or bronze cup marks your best finish that '
              'month, when the play records a winner and the scores. '
              'Hover or long-press a tile for its play dates, or tap it to '
              'open the game. Plays with no date sit under Undated. The view '
              'you pick is remembered.',
        ),
        HelpItem(
          icon: Icons.import_export,
          title: 'Export and Import',
          body:
              'Use the export/import menu at the top to save all your plays - '
              'logged here and loaded from BGG - as a JSON file, as a backup '
              'or to move them to another browser. Importing a file adds any '
              'plays logged here that you don\'t already have, so importing '
              'the same file twice is safe. Its BGG plays are skipped, as '
              'they load from BGG.',
        ),
      ],
    ),
    HelpSection(
      id: shelfOfShame,
      icon: Icons.shelves,
      title: 'Shelf of Shame',
      summary:
          'Surface the games in your collection you own but have rarely or '
          'never played. Needs a BGG collection added as a source.',
      items: [
        HelpItem(
          icon: Icons.swap_horiz,
          title: 'Trade Pile',
          body:
              'Switch to Trade pile for games you could sell or trade. Each '
              'has gone two years without a play, or was never played in '
              'over a year of owning it, and is also low rated for your '
              'collection, much heavier or lighter than the games you play, '
              'or the wrong size for your usual group. The labels say why. '
              'Keep it takes a game off the pile; Games you\'re keeping, at '
              'the end, puts it back. Your own shelf only.',
        ),
        HelpItem(
          icon: Icons.person_outline,
          title: 'Whose Shelf?',
          body:
              'The shelf uses your primary player\'s BGG collection. Set the '
              'primary player with the crown icon on Step 1.',
        ),
        HelpItem(
          icon: Icons.history_toggle_off,
          title: 'Not Tracking Plays?',
          body:
              'With nothing played in the last 12 months, or Track My Plays '
              'turned off in Settings, the shelf becomes My Collection, under My '
              'Games in the menu: your whole collection, without play counts. Play History, play '
              'insights and Unplayed only stay out of the way too, until you '
              'log a play or turn tracking back on. Year in Review stays, '
              'with the games that joined your collection.',
        ),
      ],
    ),
    HelpSection(
      id: collectionInsights,
      icon: Icons.insights,
      title: 'Collection Insights',
      summary:
          'A dashboard summarising your collection: headline totals, complexity '
          'and play-time spreads, player-count coverage, and your most common '
          'mechanics. Needs a BGG collection added as a source.',
      items: [
        HelpItem(
          icon: Icons.grid_view,
          title: 'Overview',
          body:
              'Totals for base games and expansions, plus average and median '
              'ratings and average weight across the collection.',
        ),
        HelpItem(
          icon: Icons.bar_chart,
          title: 'Distributions',
          body:
              'Complexity and play-time bars show how your games spread '
              'across light-to-heavy and quick-to-epic bands.',
        ),
        HelpItem(
          icon: Icons.people_outline,
          title: 'Player Counts',
          body:
              'For each player count, the solid bar is how many games play '
              'best there; the faint bar is how many support it.',
        ),
        HelpItem(
          icon: Icons.calendar_month,
          title: 'Play Calendar',
          body:
              'A square for every day of the last 12 months - or a year you '
              'pick - shaded by how many games you played. Shows your longest '
              'and current streaks, your busiest day and your favourite '
              'weekday. Tap a day to see what you played.',
        ),
        HelpItem(
          icon: Icons.auto_awesome,
          title: 'Year in Review',
          body:
              'Your year in board games as a story: your top games, what was '
              'new to you, your busiest month, h-index, time at the table and '
              'who you played with. It opens each December and stays in the spotlight until mid-January, and past years stay to look back on. Open it from the banner here or the menu, '
              'swipe or tap through, and save any card as an image to share.',
        ),
      ],
    ),
    HelpSection(
      id: settings,
      icon: Icons.settings,
      title: 'Settings & Filters',
      summary:
          'The settings drawer (gear icon) holds advanced filters and app '
          'preferences.',
      items: [
        HelpItem(
          icon: Icons.filter_alt_outlined,
          title: 'Advanced Filters',
          body:
              'Fine-tune results with options like recommended player-count '
              'filtering, including expansions, and showing all mechanics.',
        ),
        HelpItem(
          icon: Icons.save_outlined,
          title: 'Saved Settings',
          body:
              'Save a set of filters so you can reload them in one tap next '
              'time.',
        ),
      ],
    ),
    HelpSection(
      id: gameDetail,
      icon: Icons.info_outline,
      title: 'Game Details',
      summary: 'The detail page shows everything about a single game.',
      items: [
        HelpItem(
          icon: Icons.favorite_border,
          title: 'Save & Log',
          body:
              'Tap the heart to favourite a game, and log a play to add it '
              'to your Play History. Start typing a player\'s name to pick '
              'from the people you play with, most regular first. To log '
              'any game, choose Log a Play from the menu.',
        ),
        HelpItem(
          icon: Icons.extension,
          title: 'Expansions',
          body:
              'A game lists all its expansions, with a tick on the ones your '
              'primary player owns. An expansion links back to the games it '
              'expands and shows the rest of its family. The expansions your '
              'primary player owns also show under the random pick and the '
              'Game Night main and backup, and fold under each game in the '
              'list, favourites and Shelf of Shame. They count toward player '
              'counts too: with a 5-6 player extension, a 4-player game shows '
              'up for six.',
        ),
        HelpItem(
          icon: Icons.menu_book,
          title: 'Learn to play (experimental)',
          body:
              'Some games show buttons pinned to the bottom right: the '
              'rulebook, a quick reference made from it (the turn order, '
              'key rules and what the symbols mean, each with its page), '
              'and a how-to-play video, which plays right here when '
              'it is on YouTube. They are found automatically, so check they '
              'match your edition, and use Report an error if one is wrong. '
              'On a computer most rulebooks open in a window here; '
              'otherwise they open in a new tab. Games without any show no '
              'buttons.',
        ),
        HelpItem(
          icon: Icons.open_in_new,
          title: 'View on BGG',
          body:
              'Open the game on BoardGameGeek for full rules, images, and '
              'community reviews.',
        ),
      ],
    ),
  ];

  static HelpSection? forId(String? id) {
    if (id == null) return null;
    for (final section in sections) {
      if (section.id == id) return section;
    }
    return null;
  }
}
