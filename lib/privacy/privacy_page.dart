import 'package:flutter/material.dart';

import '../components/disclaimer_text.dart';
import '../components/usage_stats_toggle.dart';

/// One heading of the privacy page and its paragraphs.
class PrivacySection {
  final String title;
  final List<String> paragraphs;

  /// Show the "Share Anonymous Usage Stats" switch under this section.
  final bool showUsageStatsToggle;

  const PrivacySection(
    this.title,
    this.paragraphs, {
    this.showUsageStatsToggle = false,
  });
}

/// What the app keeps, what it sends, and to whom, in plain language.
///
/// Keep this in step with the code: a new kind of stored data, link contents,
/// analytics event or third party means a change here and to [lastUpdated].
class PrivacyPage extends StatelessWidget {
  static const String lastUpdated = '26 December 2026';

  static const List<PrivacySection> sections = [
    PrivacySection('The short version', [
      'How Many Meeple? has no accounts, no adverts and no cookies. Your '
          'plays, favourites and settings stay in your browser unless you '
          'choose to share them. We collect anonymous usage statistics, which '
          'never identify you, and you can switch them off below.',
    ]),
    PrivacySection('Kept in your browser', [
      'To remember your setup between visits, the app saves these on your '
          'device: the BoardGameGeek usernames and geeklists you add, your '
          'filters and settings, favourites, ignored games, games you chose '
          'to keep off the trade pile, recently viewed games, the last cafe you opened, and the plays you log with their players, scores, places '
          'and comments. Plays also keep the BoardGameGeek usernames of '
          'players we recognise from your BoardGameGeek plays. Your usage '
          'statistics choice, and which version of a page you were shown, '
          'are kept there too.',
      'Game images may be kept on your device too, so they load faster.',
      "Clearing this site's data in your browser removes all of it. Export "
          'your plays from Play History first if you want to keep them.',
    ]),
    PrivacySection('Your location', [
      'The app only asks for your location when you tap Use my location, '
          'while logging a play or looking for a cafe. The places you name are saved on your device with '
          'their position, so they can be filled in next time.',
      'If you have allowed this and turned on Log plays in BG Stats, the app '
          'also checks where you are when you open or return to it, to fill '
          'in the place.',
      'If you have allowed this, the cafe list also puts the nearest first '
          'as soon as you open it. The app downloads the whole list and sorts '
          'it on your device.',
      'Your position never leaves your device. The name you gave a place is '
          'part of the play, so it goes wherever you send that play.',
    ]),
    PrivacySection('Sent to our server', [
      'To find your games, the app sends the usernames or geeklist numbers '
          'you add, and the filters you choose, to our server. It fetches '
          'collections, plays and game images from BoardGameGeek and passes '
          'them back to you, so BoardGameGeek sees our server rather than '
          'you. Plays you log here are not sent to it, though it looks up '
          'the games in them.',
      "Opening a cafe's page asks for the usernames or geeklists that hold "
          "the cafe's games in the same way.",
      'The server keeps copies of the collections and plays it fetches, so '
          'they load faster next time. Plays include the names and usernames '
          'of everyone recorded in them, and have no set expiry. They are '
          'only what BoardGameGeek shows publicly.',
      'Its logs note the usernames and geeklists it looks up, to help us fix '
          'problems. Some of these logs have no set expiry.',
    ]),
    PrivacySection('Anonymous usage statistics', [
      'To learn which features people use and to test improvements, the app '
          'sends anonymous events to PostHog, hosted in the EU. For example: '
          'which page was opened, that a search was shared, or that a play '
          'was logged.',
      'These events never include usernames, geeklists, game names, page '
          'addresses or anything you type. No cookies are used: each visit is '
          'a fresh anonymous session, forgotten when you close the page, and '
          'PostHog is set to discard your IP address.',
      'Some first-time visitors are shown one of two versions of a page so '
          'we can compare them. The version you get is saved like any other '
          'setting, and you can change it in the settings drawer.',
      'Turn this off at any time. It takes effect at once, and nothing is '
          'sent while it is off.',
    ], showUsageStatsToggle: true),
    PrivacySection('Sharing and links', [
      'A link to a search or game night carries the usernames, geeklists and '
          'filters behind it.',
      'A QR code or link to a play, whether logged here or on BoardGameGeek, '
          'carries the game, date, duration, place, and the players with '
          'their scores and any BoardGameGeek usernames. Your comments are '
          'left out.',
      'Anyone who has a link can see what it carries, and it cannot be taken '
          'back. Please check your friends are happy to have their names '
          'shared.',
    ]),
    PrivacySection('Rulebooks and videos', [
      "On a game's page, the app asks our server for that game's rulebook, "
          'quick reference and how-to-play video. Only the game is sent.',
      'A rulebook is loaded from the site that hosts it, in a window here or '
          'in a new tab. Either way, that site sees an ordinary visit from '
          'your browser.',
      "Videos play in YouTube's privacy-enhanced mode (youtube-nocookie.com), "
          'which sets no cookies until a video plays. Videos start as soon as '
          "you open them, and from then on YouTube's own privacy policy "
          'applies. Watch on YouTube opens YouTube itself.',
      'To find these guides, our server asks Anthropic\'s Claude to search the '
          'web and read rulebooks, giving it only game names and details from '
          'BoardGameGeek. Nothing about you is sent.',
    ]),
    PrivacySection('BG Stats', [
      'BG Stats is a separate app with its own privacy policy. Nothing goes '
          'to it unless you choose.',
      'Post to BG Stats sends it the whole play: the game, date, duration, '
          'place, comments, and the players with their scores and any '
          'BoardGameGeek usernames. With Log plays in BG Stats turned on, '
          'logging a play sends it the game and place, when known. A friend '
          'who scans a BG Stats code you share sends it that play, without '
          'your comments.',
      'These travel in a link to bgstatsapp.com. If the app is not installed, '
          'or does not catch the link, it opens on their website instead.',
    ]),
    PrivacySection('Other services', [
      'The site and our server are hosted on Amazon Web Services.',
      'Part of what draws the app, and some fonts, are loaded from Google '
          '(gstatic.com), so Google receives a standard web request from your '
          'browser when the app starts.',
    ]),
    PrivacySection('BG Cafe', [
      "Map on a cafe's page opens Google Maps, and Website opens the cafe's "
          'own site. Each sees an ordinary visit from your browser, and only '
          'when you tap it.',
    ]),
    PrivacySection('Reporting an error', [
      'Report an error opens a new issue on GitHub, filled in with the page '
          'you were on, the app version and, for a rulebook or video, its '
          'link. BoardGameGeek usernames and searches in the page address are '
          'left out. Nothing is posted until you submit it there, with your '
          'own GitHub account. Issues are public.',
    ]),
    PrivacySection('Questions', [
      'To ask about any of this, or to have data about you removed from our '
          'server, open an issue on GitHub at '
          'github.com/Teqqles/how-many-mobile-meeple/issues. Issues are '
          'public, so leave out anything private.',
    ]),
  ];

  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      bottomNavigationBar: const AppFooter(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Last updated $lastUpdated',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final section in sections) _buildSection(theme, section),
        ],
      ),
    );
  }

  Widget _buildSection(ThemeData theme, PrivacySection section) => Card(
    margin: const EdgeInsets.symmetric(vertical: 8),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            section.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          for (final paragraph in section.paragraphs) ...[
            const SizedBox(height: 8),
            Text(paragraph),
          ],
          if (section.showUsageStatsToggle) ...[
            const SizedBox(height: 12),
            const UsageStatsToggle(showInfoButton: false),
          ],
        ],
      ),
    ),
  );
}
