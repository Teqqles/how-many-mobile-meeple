import 'package:flutter/material.dart';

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
/// Keep this in step with the code: a new kind of stored data, analytics
/// event property or third party means a change here and to [lastUpdated].
class PrivacyPage extends StatelessWidget {
  static const String lastUpdated = '4 December 2026';

  static const List<PrivacySection> sections = [
    PrivacySection('The short version', [
      'How Many Meeple has no accounts and sets no cookies. What you enter '
          'stays in your browser. We collect anonymous usage statistics, '
          'which never identify you, and you can switch them off below.',
    ]),
    PrivacySection('Kept in your browser', [
      'To remember your setup between visits, the app saves these in your '
          "browser's local storage, on your device only: the BoardGameGeek "
          'usernames and geeklists you add, your filters and saved settings, '
          'favourites, ignored games, recently viewed games, plays you log '
          '(including player names you type), your theme, and your usage '
          'statistics choice.',
      'Game images are also cached on your device so they load faster.',
      "Clearing this site's data in your browser removes all of it.",
    ]),
    PrivacySection('Sent to our server', [
      'To find your games, the app sends the usernames or geeklist numbers '
          'you add, and the filters you choose, to our server at '
          'api.howmanymeeple.com. The server fetches collections, plays and '
          'game images from BoardGameGeek and passes them back to you, so '
          'BoardGameGeek sees our server rather than you.',
      'BoardGameGeek collections and plays are public, so we only ever '
          'handle what anyone can already see on BoardGameGeek.',
    ]),
    PrivacySection('Anonymous usage statistics', [
      'To learn which features people use and to test improvements, the app '
          'sends anonymous events to PostHog, hosted in the EU. For example: '
          'which page was opened, that a search was shared, or that a game '
          'night was regenerated.',
      'These events never include usernames, geeklists, game names, page '
          'addresses or anything you type. No cookies are used: each visit is '
          'a fresh anonymous session that is forgotten when you close the '
          'page, and your IP address is not kept.',
      'Some first-time visitors are shown one of two versions of a page so '
          'we can compare them. The version you get is saved like any other '
          'setting, and you can change it in the settings drawer.',
      'Turn this off at any time. It takes effect at once, and nothing is '
          'sent while it is off.',
    ], showUsageStatsToggle: true),
    PrivacySection('Other services', [
      'The site is hosted on Amazon Web Services.',
      "Parts of the app's rendering engine, and some fonts, are loaded from "
          'Google (gstatic.com), so Google receives a standard web request '
          'from your browser when the app starts.',
    ]),
    PrivacySection('Shared links', [
      'When you share a search, a game or a game night, the link carries the '
          'usernames, geeklists and filters behind it, so anyone you send it '
          'to can see them.',
    ]),
    PrivacySection('Questions', [
      'Ask on GitHub: github.com/Teqqles/how-many-mobile-meeple/issues.',
    ]),
  ];

  const PrivacyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Last updated $lastUpdated',
            style: textTheme.bodySmall?.copyWith(
              color: Theme.of(context).disabledColor,
            ),
          ),
          const SizedBox(height: 8),
          for (final section in sections) _buildSection(context, section),
        ],
      ),
    );
  }

  Widget _buildSection(BuildContext context, PrivacySection section) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              section.title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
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
}
