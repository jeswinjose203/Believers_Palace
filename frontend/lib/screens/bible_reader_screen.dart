import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_locale.dart';
import '../services/bible_library.dart';

class BibleSource extends StatelessWidget {
  const BibleSource({super.key, required this.edition, this.label});

  final BibleEdition edition;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () async {
        final opened = await launchUrl(Uri.parse(edition.source));
        if (!opened && context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (_) =>
                AlertDialog(content: SelectableText(edition.attribution)),
          );
        }
      },
      child: Text(label ?? '${edition.title}\n${edition.license} · eBible.org'),
    );
  }
}

class BibleReaderScreen extends StatefulWidget {
  const BibleReaderScreen({super.key, required this.library});

  final BibleLibrary library;

  @override
  State<BibleReaderScreen> createState() => _BibleReaderScreenState();
}

class _BibleReaderScreenState extends State<BibleReaderScreen> {
  late String _book = widget.library.books.keys.first;
  late String _chapter = widget.library.books[_book]!.chapters.keys.first;

  @override
  Widget build(BuildContext context) {
    final books = widget.library.books;
    final chapters = books[_book]!.chapters;
    final verses = chapters[_chapter]!.entries.toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Read the Bible'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Expanded(
                    child: DropdownButton<String>(
                      value: _book,
                      isExpanded: true,
                      items: [
                        for (final book in books.entries)
                          DropdownMenuItem(
                              value: book.key, child: Text(book.value.name)),
                      ],
                      onChanged: (book) => setState(() {
                        _book = book!;
                        _chapter = books[_book]!.chapters.keys.first;
                      }),
                    ),
                  ),
                  const SizedBox(width: 16),
                  DropdownButton<String>(
                    value: _chapter,
                    items: [
                      for (final number in chapters.keys)
                        DropdownMenuItem(value: number, child: Text(number)),
                    ],
                    onChanged: (chapter) => setState(() => _chapter = chapter!),
                  ),
                ]),
              ),
              BibleSource(
                edition: widget.library.edition,
                label: widget.library.edition == BibleEdition.english
                    ? 'Bible source · eBible.org'
                    : null,
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  key: ValueKey((_book, _chapter)),
                  padding: const EdgeInsets.all(20),
                  itemCount: verses.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SelectableText(
                      '${verses[index].key}  ${verses[index].value}',
                      style: const TextStyle(fontSize: 18, height: 1.55),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
