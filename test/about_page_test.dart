import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:italicapp/pages/about_page.dart';
import 'package:italicapp/data/identification_repository.dart';
import 'package:italicapp/data/original_key_repository.dart';
import 'support/italic_assets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Author and MIT license are available without a network request',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AboutPage()));
      expect(find.text('Progetto e sviluppo: Luca Grazia'), findsOneWidget);
      await tester.tap(find.text('Licenza MIT · codice di Italic Go'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Permission is hereby granted'),
        findsOneWidget,
      );
      expect(
        File('LICENSE').readAsStringSync(),
        File('assets/legal/mit.txt').readAsStringSync(),
      );
    },
  );
  test('Every new catalogue entry resolves to its exact bundled key', () async {
    final entries = await PublishedKeyCatalog.load();
    final archive = await OriginalKeyArchive.load();
    expect(entries.where((e) => e.$1 == 'local').length, 4);
    expect(
      entries.where((e) => e.$1 == 'italy').length,
      originalKeyCount('italy'),
    );
    for (final item in entries) {
      final key = archive.forEntry(item.$2);
      expect(key, isNotNull, reason: item.$2.name);
      expect(key!.id.toString(), item.$2.url.queryParameters['key_id']);
    }
  });
}
