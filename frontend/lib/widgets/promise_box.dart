import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_locale.dart';
import '../screens/bible_reader_screen.dart';
import '../screens/prayers_screen.dart';
import '../services/bible_library.dart';

enum _BibleDestination { reader, wordBox, prayers }

class PromiseBoxButton extends StatefulWidget {
  const PromiseBoxButton({super.key, required this.userId});

  final String userId;

  @override
  State<PromiseBoxButton> createState() => _PromiseBoxButtonState();
}

class _PromiseBoxButtonState extends State<PromiseBoxButton> {
  final _remainingVerses = <BibleReference>[];
  BibleReference? _lastVerse;

  BibleReference _nextVerse() {
    if (_remainingVerses.isEmpty) {
      _remainingVerses.addAll(_verses);
      _remainingVerses.shuffle();
      if (_remainingVerses.last == _lastVerse) {
        _remainingVerses.insert(0, _remainingVerses.removeLast());
      }
    }
    return _lastVerse = _remainingVerses.removeLast();
  }

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      heroTag: null,
      tooltip: context.tr('Promise Box'),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => _PromiseBoxMenu(onSelect: _open),
      ),
      child: Ink(
        width: 56,
        height: 56,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            center: Alignment(-0.45, -0.55),
            radius: 1.05,
            colors: [Color(0xFFDAB9FF), Color(0xFF8556C1), Color(0xFF4D2885)],
          ),
        ),
        child:
            const Icon(Icons.menu_book_rounded, color: Colors.white, size: 28),
      ),
    );
  }

  Future<void> _open(
      BuildContext context, _BibleDestination destination) async {
    final edition = Localizations.localeOf(context).languageCode == 'ml'
        ? BibleEdition.malayalam
        : BibleEdition.english;
    if (destination == _BibleDestination.prayers) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const PrayersScreen(),
      ));
      return;
    }
    final library = BibleLibrary.load(edition);
    if (destination == _BibleDestination.reader) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (context) => FutureBuilder(
          future: library,
          builder: (context, snapshot) => snapshot.hasData
              ? BibleReaderScreen(library: snapshot.data!)
              : Scaffold(
                  appBar: AppBar(title: Text(context.tr('Read the Bible'))),
                  body:
                      Center(child: _LibraryStatus(failed: snapshot.hasError)),
                ),
        ),
      ));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => FutureBuilder(
        future: library,
        builder: (context, snapshot) => snapshot.hasData
            ? _PromiseBoxDialog(
                userId: widget.userId,
                library: snapshot.data!,
                nextVerse: _nextVerse,
              )
            : AlertDialog(
                title: Text(context.tr('Word Box')),
                content: _LibraryStatus(failed: snapshot.hasError),
              ),
      ),
    );
  }
}

class _PromiseBoxMenu extends StatelessWidget {
  const _PromiseBoxMenu({required this.onSelect});

  final Future<void> Function(BuildContext, _BibleDestination) onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(22, 12, 12, 8),
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
      title: Row(
        children: [
          Expanded(child: Text(context.tr('Promise Box'))),
          IconButton(
            tooltip: context.tr('Close'),
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, (destination, icon, title, subtitle)) in const [
              (
                _BibleDestination.reader,
                Icons.menu_book_rounded,
                'Read the Bible',
                'Browse books and chapters'
              ),
              (
                _BibleDestination.wordBox,
                Icons.bookmark_border_rounded,
                'Word Box',
                'Draw and save a verse'
              ),
              (
                _BibleDestination.prayers,
                Icons.favorite_border_rounded,
                'Prayers',
                'Rosary and common prayers'
              ),
            ].indexed) ...[
              if (index > 0) const SizedBox(height: 8),
              Material(
                color: colors.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  leading: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SizedBox.square(
                      dimension: 42,
                      child: Icon(icon, color: colors.onPrimaryContainer),
                    ),
                  ),
                  title: Text(context.tr(title),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  subtitle: Text(context.tr(subtitle)),
                  trailing: Icon(Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant),
                  onTap: () => onSelect(context, destination),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LibraryStatus extends StatelessWidget {
  const _LibraryStatus({required this.failed});

  final bool failed;

  @override
  Widget build(BuildContext context) => failed
      ? Text(context.tr('Could not load the Bible.'))
      : const Center(
          widthFactor: 1, heightFactor: 1, child: CircularProgressIndicator());
}

// Keep the existing saved keys so bookmarks survive a translation switch.
const _verses = <BibleReference>[
  (book: 'PSA', chapter: '62', verse: '5', savedKey: 'Psalm 62:5'),
  (book: 'PSA', chapter: '130', verse: '5', savedKey: 'Psalm 130:5'),
  (book: 'PSA', chapter: '4', verse: '8', savedKey: 'Psalm 4:8'),
  (book: 'PSA', chapter: '29', verse: '11', savedKey: 'Psalm 29:11'),
  (book: 'PHP', chapter: '4', verse: '13', savedKey: 'Philippians 4:13'),
  (book: 'PSA', chapter: '46', verse: '1', savedKey: 'Psalm 46:1'),
];

class _PromiseBoxDialog extends StatefulWidget {
  const _PromiseBoxDialog({
    required this.userId,
    required this.library,
    required this.nextVerse,
  });

  final String userId;
  final BibleLibrary library;
  final BibleReference Function() nextVerse;

  @override
  State<_PromiseBoxDialog> createState() => _PromiseBoxDialogState();
}

class _PromiseBoxDialogState extends State<_PromiseBoxDialog> {
  late BibleReference _verse = widget.nextVerse();
  Set<String>? _saved;
  bool _saving = false;
  String? _status;

  String get _storageKey => 'promise_box.saved.${widget.userId}';

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getStringList(_storageKey) ?? [];
      if (mounted) setState(() => _saved = saved.toSet());
    } catch (_) {
      if (mounted) setState(() => _status = 'Could not load saved verses.');
    }
  }

  Future<void> _save() async {
    final saved = {..._saved!, _verse.savedKey};
    setState(() => _saving = true);
    try {
      final preferences = await SharedPreferences.getInstance();
      final success =
          await preferences.setStringList(_storageKey, saved.toList());
      if (!mounted) return;
      setState(() {
        if (success) _saved = saved;
        _status = success ? 'Verse saved.' : 'Could not save verse.';
      });
    } catch (_) {
      if (mounted) setState(() => _status = 'Could not save verse.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copy() async {
    final verse = _verse;
    final library = widget.library;
    try {
      await Clipboard.setData(ClipboardData(
        text:
            '${library.text(verse)}\n${library.reference(verse)}\n${library.edition.attribution}',
      ));
      if (mounted) setState(() => _status = 'Verse copied for sharing.');
    } on PlatformException {
      if (mounted) setState(() => _status = 'Could not copy verse.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final saved = _saved ?? const <String>{};
    final library = widget.library;
    final isSaved = saved.contains(_verse.savedKey);
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 480),
      title: Text(context.tr('Word Box')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    library.text(_verse),
                    style: TextStyle(
                        fontSize: 21,
                        height: 1.4,
                        color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(height: 10),
                  Text(library.reference(_verse),
                      style: TextStyle(color: colors.onPrimaryContainer)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton(
                onPressed: () => setState(() {
                  _verse = widget.nextVerse();
                  _status = null;
                }),
                child: Text(context.tr('Draw again')),
              ),
              OutlinedButton(
                onPressed: isSaved || _saved == null || _saving ? null : _save,
                child: Text(context.tr(isSaved ? 'Saved' : 'Save')),
              ),
              OutlinedButton(
                onPressed: _copy,
                child: Text(context.tr('Copy to share')),
              ),
            ],
          ),
          if (_status case final status?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child:
                  Semantics(liveRegion: true, child: Text(context.tr(status))),
            ),
          if (saved.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(context.tr('Saved verses')),
              children: [
                for (final verse
                    in _verses.where((verse) => saved.contains(verse.savedKey)))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(library.reference(verse)),
                    subtitle: Text(library.text(verse)),
                  ),
              ],
            ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(context.tr('Verse source')),
            children: [BibleSource(edition: library.edition)],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Close')),
        ),
      ],
    );
  }
}
