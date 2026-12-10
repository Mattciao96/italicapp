import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/data/photo_store.dart';
import 'package:italicapp/pages/italic_taxon_page.dart';
import 'package:italicapp/services/data_updates.dart';
import 'package:italicapp/widgets/offline_photos_card.dart';

final photos = {
  1: Uint8List.fromList([1, 2, 3]),
  2: Uint8List.fromList([4, 5]),
  978: Uint8List.fromList([6]),
};

List<int> photoZip() {
  final archive = Archive();
  for (final e in photos.entries) {
    archive.add(ArchiveFile.bytes('img/${e.key}.webp', e.value));
  }
  return ZipEncoder().encode(archive);
}

Map<String, Object> manifest(List<int> data, List<int> images) => {
  'format': 1,
  'version': '2027.1',
  'revision': 2027061501,
  'built_at': '2027-06-15T10:00:00+00:00',
  'taxa_count': 3,
  'data': {
    'url': 'italic-data-2027.1.zip',
    'bytes': data.length,
    'sha256': sha256.convert(data).toString(),
  },
  'images': {
    'url': 'italic-images-2027.1.zip',
    'bytes': images.length,
    'sha256': sha256.convert(images).toString(),
    'count': photos.length,
  },
  'img_base': 'https://italic.units.it/app/data/img/',
};

MockClient server(List<int> images, {List<int>? served}) =>
    MockClient((r) async {
      if (r.url == DataUpdates.manifest) {
        return http.Response(jsonEncode(manifest([0], images)), 200);
      }
      if (r.url.path.endsWith('italic-images-2027.1.zip')) {
        return http.Response.bytes(served ?? images, 200);
      }
      return http.Response('', 404);
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryPhotoBackend backend;
  final zip = photoZip();
  setUp(() => PhotoStore.backend = backend = MemoryPhotoBackend());

  test('The manifest announces the photo pack next to the data', () {
    final release = DataRelease.fromManifest(
      manifest([0], zip),
      DataUpdates.manifest,
    );
    expect(
      release.photos!.url.toString(),
      'https://italic.units.it/app/data/italic-images-2027.1.zip',
    );
    expect(release.photos!.count, 3);
    expect(
      () => DataRelease.fromManifest({
        ...manifest([0], zip),
        'images': {
          'url': 'https://example.com/i.zip',
          'bytes': 10,
          'sha256': 'x',
          'count': 1,
        },
      }, DataUpdates.manifest),
      throwsFormatException,
    );
  });

  test(
    'A verified pack is stored and every photo is readable offline',
    () async {
      final updates = DataUpdates(client: server(zip));
      final info = await updates.installPhotos((await updates.check())!);
      expect(info.count, 3);
      expect(info.version, 'ITALIC 2027.1');
      expect((await PhotoStore.info())!.revision, 2027061501);
      for (final e in photos.entries) {
        expect(await PhotoStore.photo(e.key), e.value);
      }
      expect(await PhotoStore.photo(5), isNull);
      updates.close();
    },
  );

  test('A damaged pack is rejected and the previous photos stay', () async {
    await PhotoStore.install(
      {
        7: Uint8List.fromList([9]),
      },
      const PhotoPackInfo(
        revision: 2026121002,
        version: 'ITALIC 2026.2',
        count: 1,
        bytes: 1,
      ),
    );
    final damaged = [...zip]..[zip.length ~/ 2] ^= 0xff;
    final updates = DataUpdates(client: server(zip, served: damaged));
    await expectLater(
      updates.installPhotos((await updates.check())!),
      throwsFormatException,
    );
    expect((await PhotoStore.info())!.version, 'ITALIC 2026.2');
    expect(await PhotoStore.photo(7), [9]);
    updates.close();
  });

  testWidgets('The taxon page uses the offline photo when it is there', (
    tester,
  ) async {
    backend.photos[978] = Uint8List.fromList([1, 2, 3]);
    final photo = ItalicPhoto(
      url: Uri.parse('https://italic.units.it/app/data/img/978.webp'),
      author: 'P.L. Nimis',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [TaxonPhoto(photo: photo, taxonId: 978)]),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is MemoryImage),
      findsOneWidget,
    );
    expect(find.text('© P.L. Nimis'), findsOneWidget);
  });

  testWidgets('Without offline photos the page asks the network', (
    tester,
  ) async {
    final photo = ItalicPhoto(
      url: Uri.parse('https://italic.units.it/app/data/img/2.webp'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [TaxonPhoto(photo: photo, taxonId: 2)]),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage),
      findsOneWidget,
    );
  });

  testWidgets('Settings: download, then delete the offline photos', (
    tester,
  ) async {
    final updates = DataUpdates(client: server(zip));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: OfflinePhotosCard(updates: updates)),
      ),
    );
    await tester.pump();
    expect(find.text('Scarica foto'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('download-photos')));
      for (var i = 0; i < 50 && backend.stored == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();
    expect(find.text('Foto disponibili senza connessione.'), findsOneWidget);
    expect(find.textContaining('3 foto sul dispositivo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('delete-photos')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(backend.stored, isNull);
    expect(find.text('Scarica foto'), findsOneWidget);
    updates.close();
  });
}
