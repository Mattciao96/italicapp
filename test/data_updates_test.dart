import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:italicapp/data/italic_bundle.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/data/scientific_data.dart';
import 'package:italicapp/data/observation_repository.dart';
import 'package:italicapp/models/observation.dart';
import 'package:italicapp/services/data_updates.dart';
import 'package:italicapp/services/reconstructed_key.dart';

const newer = 2027061501;

/// The bundled zip republished as a newer edition with one changed note.
List<int> newerZip() {
  final files = ItalicBundle.unzip(
    File(ScientificData.bundleAsset).readAsBytesSync(),
  );
  final taxa = jsonDecode(files['taxa.json']!) as Map;
  taxa['revision'] = newer;
  ((taxa['taxa'] as List).first as Map)['notes'] = 'Nota della nuova edizione';
  files['taxa.json'] = jsonEncode(taxa);
  final archive = Archive();
  for (final e in files.entries) {
    archive.add(ArchiveFile.string(e.key, e.value));
  }
  return ZipEncoder().encode(archive);
}

Map<String, Object> manifest(List<int> zip, {int format = 1}) => {
  'format': format,
  'version': '2027.1',
  'revision': newer,
  'built_at': '2027-06-15T10:00:00+00:00',
  'taxa_count': 3594,
  'data': {
    'url': 'italic-data-2027.1.zip',
    'bytes': zip.length,
    'sha256': sha256.convert(zip).toString(),
  },
  'img_base': 'https://italic.units.it/app/data/img/',
};

Future<String?> firstNote({int? revision}) async {
  final repo = ItalicReferenceRepository();
  await repo.load(revision: revision);
  final first = repo.taxa.firstWhere((t) => t.italicId == firstId);
  return first.note;
}

late int firstId;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<int> zip;
  late DataRelease release;
  late MockClient server;
  setUpAll(() {
    zip = newerZip();
    final taxa = jsonDecode(ItalicBundle.unzip(zip)['taxa.json']!) as Map;
    firstId = ((taxa['taxa'] as List).first as Map)['id'];
    release = DataRelease.fromManifest(manifest(zip), DataUpdates.manifest);
    server = MockClient((r) async {
      if (r.url == DataUpdates.manifest) {
        return http.Response(jsonEncode(manifest(zip)), 200);
      }
      if (r.url == release.dataUrl) return http.Response.bytes(zip, 200);
      return http.Response('', 404);
    });
  });
  tearDown(() async {
    await ScientificData.reset();
    ReconstructedKey.clearCache();
  });

  test('No manifest yet is reported honestly', () async {
    final updates = DataUpdates(
      client: MockClient((r) async => http.Response('', 404)),
    );
    expect(await updates.check(), isNull);
    updates.close();
  });

  test('The manifest announces the ITALIC bundle next to it', () async {
    final updates = DataUpdates(client: server);
    final found = (await updates.check())!;
    expect(found.revision, newer);
    expect(found.version, 'ITALIC 2027.1');
    expect(
      found.dataUrl.toString(),
      'https://italic.units.it/app/data/italic-data-2027.1.zip',
    );
    expect(found.supported, isTrue);
    expect(
      () => DataRelease.fromManifest({
        ...manifest(zip),
        'data': {
          'url': 'https://example.com/x.zip',
          'bytes': 10,
          'sha256': 'x',
        },
      }, DataUpdates.manifest),
      throwsFormatException,
    );
    updates.close();
  });

  test('A damaged download is rejected before activation', () {
    expect(
      () => DataUpdates.validate(zip.sublist(1), release, const {}),
      throwsFormatException,
    );
    expect(ScientificData.currentRevision, ScientificData.bundledRevision);
  });

  test(
    'A verified update persists offline; the bundled edition and the diary remain',
    () async {
      final factory = newIdbFactoryMemory();
      await ScientificData.initialize(factory: factory);
      final repo = ObservationRepository(factory: factory);
      await repo.save(
        Observation(
          id: 'original',
          createdAt: DateTime.utc(2026, 11, 3),
          latitude: 45,
          longitude: 11,
          horizontalAccuracy: 3,
          notes: 'Diario da conservare',
        ),
      );
      final old = await firstNote();
      final updates = DataUpdates(client: server);
      await updates.install(release);
      expect(ScientificData.currentRevision, newer);
      expect(await firstNote(), 'Nota della nuova edizione');
      expect(await firstNote(revision: ScientificData.bundledRevision), old);
      expect((await ReconstructedKey.loadGeneral()).nodes, isNotEmpty);
      expect((await repo.all()).single.notes, 'Diario da conservare');
      await ScientificData.reset();
      await ScientificData.initialize(factory: factory);
      expect(ScientificData.currentRevision, newer);
      expect(ScientificData.currentVersion, 'ITALIC 2027.1');
      expect(await firstNote(), 'Nota della nuova edizione');
      await repo.close();
      updates.close();
    },
  );

  test(
    'A newer bundle layout asks for an app update and downloads nothing',
    () async {
      var downloads = 0;
      final updates = DataUpdates(
        client: MockClient((r) async {
          downloads++;
          return http.Response('', 200);
        }),
      );
      final future = DataRelease.fromManifest(
        manifest(zip, format: 2),
        DataUpdates.manifest,
      );
      expect(future.supported, isFalse);
      await expectLater(updates.install(future), throwsStateError);
      expect(downloads, 0);
      updates.close();
    },
  );
}
