import 'dart:convert';

import 'package:believers_palace/widgets/promise_box.dart';
import 'package:believers_palace/screens/prayers_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('returning from each section restores the Promise Box menu',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final asset = const StringCodec().decodeMessage(message);
      if (asset == 'assets/prayers/holy-rosary.en.txt') {
        return const StringCodec().encodeMessage('The Sign of the Cross');
      }
      if (asset != 'assets/bible/eng-web.json') {
        return null;
      }
      return const StringCodec().encodeMessage(jsonEncode({
        'GEN': {
          'name': 'Genesis',
          'chapters': {
            '1': {'1': 'Reader test verse.'}
          },
        },
        'PSA': {
          'name': 'Psalms',
          'chapters': {
            '62': {'5': 'Verse one.'},
            '130': {'5': 'Verse two.'},
            '4': {'8': 'Verse three.'},
            '29': {'11': 'Verse four.'},
            '46': {'1': 'Verse five.'},
          },
        },
        'PHP': {
          'name': 'Philippians',
          'chapters': {
            '4': {'13': 'Verse six.'}
          },
        },
      }));
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        floatingActionButton: PromiseBoxButton(userId: 'member'),
      ),
    ));

    await tester.tap(find.byTooltip('Promise Box'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Read the Bible'));
    await tester.pumpAndSettle();
    expect(find.text('Genesis'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Promise Box'), findsOneWidget);

    final draws = <String?>[];
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.text('Word Box'));
      await tester.pumpAndSettle();
      draws
          .add(tester.widget<SelectableText>(find.byType(SelectableText)).data);
      if (i == 0) {
        await tester.tap(find.text('Draw again'));
        await tester.pumpAndSettle();
        draws.add(
            tester.widget<SelectableText>(find.byType(SelectableText)).data);
      }
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Promise Box'), findsOneWidget);
    }
    expect(draws.take(6).toSet(), hasLength(6));
    expect(draws[6], isNot(draws[5]));

    await tester.tap(find.text('Prayers'));
    await tester.pumpAndSettle();
    expect(find.text('Holy Rosary'), findsOneWidget);
    expect(find.text('Our Father'), findsNothing);
    await tester.tap(find.text('Holy Rosary'));
    await tester.pumpAndSettle();
    expect(find.text('The Sign of the Cross'), findsOneWidget);
    expect(find.text('English'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Holy Rosary'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Promise Box'), findsOneWidget);
  });

  testWidgets('the Malayalam app locale opens the Malayalam Rosary directly',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler(
        'flutter/assets',
        (message) async => const StringCodec().decodeMessage(message) ==
                'assets/prayers/holy-rosary.ml.txt'
            ? const StringCodec().encodeMessage('അമ്പത്തിമൂന്നുമണി ജപം')
            : null);
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ml'),
      supportedLocales: [Locale('en'), Locale('ml')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: PrayersScreen(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('പരിശുദ്ധ ദൈവമാതാവിന്റെ ജപമാല'));
    await tester.pumpAndSettle();
    expect(find.text('അമ്പത്തിമൂന്നുമണി ജപം'), findsOneWidget);
  });
}
