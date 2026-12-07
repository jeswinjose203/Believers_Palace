import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_locale.dart';

typedef _Prayer = ({
  String englishTitle,
  String malayalamTitle,
  IconData icon,
  String category,
  Map<String, String> assets,
  String? source,
});

const _prayers = <_Prayer>[
  (
    englishTitle: 'Holy Rosary',
    malayalamTitle: 'പരിശുദ്ധ ദൈവമാതാവിന്റെ ജപമാല',
    icon: Icons.favorite_border_rounded,
    category: 'Marian prayers',
    assets: {
      'en': 'assets/prayers/holy-rosary.en.txt',
      'ml': 'assets/prayers/holy-rosary.ml.txt',
    },
    source: 'St Mary’s Syro-Malabar Mission, Newcastle',
  ),
  (
    englishTitle: 'Prayers for Confession',
    malayalamTitle: 'കുമ്പസാരത്തിനുള്ള ജപം',
    icon: Icons.volunteer_activism_outlined,
    category: 'Confession',
    assets: {'en': 'assets/prayers/confession.en.txt'},
    source: 'St Mary’s Syro-Malabar Mission, Newcastle',
  ),
  (
    englishTitle: 'Novena to Our Lady of Perpetual Help',
    malayalamTitle: 'നിത്യസഹായ മാതാവിന്റെ നൊവേന',
    icon: Icons.church_outlined,
    category: 'Novenas',
    assets: {},
    source: null,
  ),
  (
    englishTitle: 'Cheriya Oppeesu',
    malayalamTitle: 'ചെറിയ ഒപ്പീസ്',
    icon: Icons.local_florist_outlined,
    category: 'For the Departed',
    assets: {},
    source: null,
  ),
  (
    englishTitle: 'Way of the Cross',
    malayalamTitle: 'കുരിശിന്റെ വഴി',
    icon: Icons.church_outlined,
    category: 'Holy Week',
    assets: {},
    source: null,
  ),
];

String _title(_Prayer prayer, String language) =>
    language == 'ml' ? prayer.malayalamTitle : prayer.englishTitle;

class PrayersScreen extends StatelessWidget {
  const PrayersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    return _PrayerPage(
      title: context.tr('Prayers'),
      children: [
        for (final prayer in _prayers)
          if (prayer.assets[language] case final asset?)
            Card(
              child: ListTile(
                leading: Icon(prayer.icon),
                title: Text(_title(prayer, language)),
                subtitle: Text(context.tr(prayer.category)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  final text = rootBundle.loadString(asset);
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => _PrayerReading(
                      title: _title(prayer, language),
                      text: text,
                      source: prayer.source,
                    ),
                  ));
                },
              ),
            )
          else
            Card(
              child: ListTile(
                enabled: false,
                leading: Icon(prayer.icon),
                title: Text(_title(prayer, language)),
                subtitle: Text(
                  '${context.tr(prayer.category)}\n${context.tr('Prayer text not available yet')}',
                ),
              ),
            ),
      ],
    );
  }
}

class _PrayerReading extends StatelessWidget {
  const _PrayerReading({required this.title, required this.text, this.source});

  final String title;
  final Future<String> text;
  final String? source;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: text,
      builder: (context, snapshot) => _PrayerPage(
        title: title,
        children: [
          if (snapshot.hasData) ...[
            SelectableText(
              snapshot.data!,
              style:
                  Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.65),
            ),
            if (source != null) ...[
              const SizedBox(height: 24),
              Text(source!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ] else if (snapshot.hasError)
            Text(context.tr('Could not load the prayer.'))
          else
            const Center(child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}

class _PrayerPage extends StatelessWidget {
  const _PrayerPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: children,
          ),
        ),
      ),
    );
  }
}
