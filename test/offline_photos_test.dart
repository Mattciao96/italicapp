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
import 'dart:io';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:italicapp/pages/photo_atlas_page.dart';
import 'package:italicapp/services/photo_atlas.dart';
import 'package:italicapp/widgets/taxon_photo_card.dart';
import 'package:url_launcher/link.dart';
import 'package:italicapp/services/data_updates.dart';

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
  final png = File(
    'android/app/src/main/res/mipmap-mdpi/ic_launcher.png',
  ).readAsBytesSync();
  setUp(() => PhotoStore.backend = backend = MemoryPhotoBackend());
  PhotoAtlas atlasFor(MockClient client) => PhotoAtlas(
    factory: newIdbFactoryMemory(),
    updates: () => DataUpdates(client: client),
  );
  final ramalina = ItalicTaxon(
    scientificName: 'Ramalina arsenii Sérus. & van den Boom',
    italicId: 978,
    photo: ItalicPhoto(
      url: Uri.parse('https://italic.units.it/app/data/img/978.webp'),
      author: 'P.L. Nimis',
      licence: 'CC BY-SA 4.0',
    ),
  );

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
    'The atlas downloads the verified pack, survives a restart and is removable',
    () async {
      final atlas = atlasFor(server(zip));
      await atlas.initialize();
      expect(atlas.ready, isFalse);
      expect(await atlas.check(), isTrue);
      expect(atlas.pack!.count, 3);
      await atlas.download();
      expect(atlas.error, isNull);
      expect(atlas.ready, isTrue);
      expect(atlas.installed!.version, 'ITALIC 2027.1');
      expect(atlas.revision, 1);
      for (final e in photos.entries) {
        expect(await atlas.image(e.key), e.value);
      }
      expect(await atlas.image(5), isNull);
      final reopened = atlasFor(
        MockClient((_) async => throw const SocketException('offline')),
      );
      await reopened.initialize();
      expect(reopened.ready, isTrue);
      expect(await reopened.check(), isFalse);
      expect(reopened.error, contains('connessione'));
      expect(await reopened.guideSeen(), isFalse);
      await reopened.markGuideSeen();
      await reopened.remove();
      expect(reopened.ready, isFalse);
      expect(backend.stored, isNull);
      expect(await reopened.image(1), isNull);
      expect(await reopened.guideSeen(), isTrue);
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
    final atlas = atlasFor(server(zip, served: damaged));
    await atlas.initialize();
    await atlas.check();
    expect(atlas.updateAvailable, isTrue);
    await atlas.download();
    expect(atlas.error, contains('Download interrotto'));
    expect(atlas.installed!.version, 'ITALIC 2026.2');
    expect(await atlas.image(7), [9]);
  });

  test('Interrupting the download stores nothing and shows no error', () async {
    late PhotoAtlas atlas;
    final client = MockClient.streaming((request, _) async {
      if (request.url == DataUpdates.manifest) {
        return http.StreamedResponse(
          Stream.value(utf8.encode(jsonEncode(manifest([0], zip)))),
          200,
        );
      }
      atlas.pause();
      return http.StreamedResponse(Stream.value(zip), 200);
    });
    atlas = atlasFor(client);
    await atlas.download();
    expect(atlas.ready, isFalse);
    expect(atlas.error, isNull);
    expect(backend.stored, isNull);
  });

  testWidgets(
    'A downloaded photo shows offline, enlarges and links to its page',
    (tester) async {
      backend.photos[978] = png;
      final atlas = atlasFor(server(zip));
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TaxonPhotoCard(taxon: ramalina, atlas: atlas),
              ),
            ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 40));
        await tester.pump();
      });
      await tester.pumpAndSettle();
      final image = tester.widget<Image>(find.byType(Image).first);
      expect(image.image, isA<MemoryImage>());
      expect(find.text('Foto offline · tocca per ingrandire'), findsOneWidget);
      expect(find.text('© P.L. Nimis · CC BY-SA 4.0'), findsOneWidget);
      final link = tester.widget<Link>(find.byType(Link));
      expect(link.uri!.queryParameters['num'], '978');
      await tester.tap(find.byKey(const ValueKey('taxon-photo-enlarge')));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text(ramalina.scientificName), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Without downloaded photos the card asks the network', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaxonPhotoCard(
              taxon: ramalina,
              atlas: atlasFor(server(zip)),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage),
      findsOneWidget,
    );
  });

  testWidgets('A taxon without an ITALIC photo says so', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaxonPhotoCard(
            taxon: const ItalicTaxon(scientificName: 'Senza foto', italicId: 5),
            atlas: atlasFor(server(zip)),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(
      find.text('Nessuna foto in ITALIC per questa scheda.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'The atlas page downloads the photos, then offers to remove them',
    (tester) async {
      final atlas = atlasFor(server(zip));
      await tester.runAsync(() async {
        await tester.pumpWidget(
          MaterialApp(home: PhotoAtlasPage(atlas: atlas)),
        );
        for (var i = 0; i < 50 && atlas.pack == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump();
      expect(find.textContaining('3 immagini'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('atlas-download')));
        for (var i = 0; i < 50 && atlas.installed == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('atlas-ready')), findsOneWidget);
      expect(
        find.text('Le foto sono aggiornate all’ultima edizione.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('atlas-remove')), findsOneWidget);
      expect(find.byKey(const ValueKey('atlas-download')), findsNothing);
    },
  );
}
