import 'dart:convert';

import 'package:flutter/services.dart';

enum BibleEdition {
  english('eng-web', 'World English Bible Classic', 'Public domain'),
  malayalam('mal', 'ഇന്ത്യൻ റിവൈസ്ഡ് വേർഷൻ · മലയാളം',
      '© 2017, 2019 Bridge Communication Systems · CC BY-SA 4.0');

  const BibleEdition(this.asset, this.title, this.license);

  final String asset;
  final String title;
  final String license;

  String get source => 'https://ebible.org/details.php?id=$asset';
  String get attribution => '$title · $license\n$source';
}

typedef BibleReference = ({
  String book,
  String chapter,
  String verse,
  String savedKey,
});

class BibleBook {
  const BibleBook(this.name, this.chapters);

  final String name;
  final Map<String, Map<String, String>> chapters;
}

class BibleLibrary {
  const BibleLibrary._(this.edition, this.books);

  final BibleEdition edition;
  final Map<String, BibleBook> books;
  static final _cache = <BibleEdition, Future<BibleLibrary>>{};

  static Future<BibleLibrary> load(BibleEdition edition) =>
      _cache.putIfAbsent(edition, () => _load(edition));

  static Future<BibleLibrary> _load(BibleEdition edition) async {
    try {
      final json =
          await rootBundle.loadString('assets/bible/${edition.asset}.json');
      final data = jsonDecode(json) as Map<String, dynamic>;
      return BibleLibrary._(edition, data.map((id, value) {
        final book = value as Map<String, dynamic>;
        final chapters = book['chapters'] as Map<String, dynamic>;
        return MapEntry(
            id,
            BibleBook(
              book['name'] as String,
              chapters.map((number, verses) => MapEntry(
                    number,
                    Map<String, String>.from(verses as Map),
                  )),
            ));
      }));
    } catch (_) {
      _cache.remove(edition);
      rethrow;
    }
  }

  String reference(BibleReference verse) =>
      '${books[verse.book]!.name} ${verse.chapter}:${verse.verse}';

  String text(BibleReference verse) =>
      books[verse.book]!.chapters[verse.chapter]![verse.verse]!;
}
