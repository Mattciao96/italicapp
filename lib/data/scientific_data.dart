import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:idb_shim/idb.dart';
import 'italic_bundle.dart';
import 'observation_database.dart';

/// Scientific packages have their own database; the diary and reviews are never replaced.
///
/// An edition is the ITALIC offline bundle (zip, about 3 MB) published at
/// https://italic.units.it/app/data/. Each edition is stored once, as its zip, and is
/// turned into the documents the repositories read when first needed. Editions
/// stay available so saved identification paths keep their original key.
class ScientificData {
  /// Edition of `assets/italic/italic-data.zip` (its taxa.json `revision`).
  /// Stored editions keep the zip as base64 text (about 4 MB each).
  static const bundledRevision = 2026121003;
  static const bundledVersion = 'Dati inclusi · ITALIC 2026.3';

  /// Edition of the JSON files shipped up to app build 19 (saved paths without revision).
  static const legacyRevision = 2026110301;
  static const bundleAsset = 'assets/italic/italic-data.zip';

  /// Curated by the app, not published by ITALIC: always read from the app assets.
  static const curated = [
    'assets/italic/flavoparmelia_key.json',
    'assets/italic/character_dictionary_v3.json',
    'assets/italic/physcia_reconstructed_key_v1.json',
  ];
  static const paths = [...ItalicBundle.derivedPaths, ...curated];

  static final changes = ValueNotifier<int>(0);
  static Future<void>? _initializing;
  static Database? _db;
  static int currentRevision = bundledRevision;
  static String currentVersion = bundledVersion;
  static final _editions = <int, Future<Map<String, String>>>{};

  static Future<void> initialize({IdbFactory? factory}) =>
      _initializing ??= _initialize(factory);
  static Future<void> _initialize(IdbFactory? factory) async {
    try {
      final provider = factory ?? await observationDatabaseFactory();
      if (provider == null) return;
      _db = await provider.open(
        'italicapp_scientific_packages',
        version: 1,
        onUpgradeNeeded: (e) {
          e.database.createObjectStore('packages', keyPath: 'id');
        },
      );
      final active = await _get('active');
      if (active is Map &&
          (active['revision'] as num).toInt() > bundledRevision &&
          await _get('revision:${active['revision']}') != null) {
        currentRevision = (active['revision'] as num).toInt();
        currentVersion = active['version'] as String;
      }
      // Pin the bundled edition once so an APK update cannot reinterpret old paths.
      if (await _get('revision:$bundledRevision') == null) {
        await _put({
          'id': 'revision:$bundledRevision',
          'revision': bundledRevision,
          'version': bundledVersion,
          'zip': base64Encode(await _bundledZip()),
        });
      }
    } catch (_) {
      // Bundle remains available even when update storage cannot be opened.
      _db = null;
    }
  }

  static Future<Object?> _get(String id) async {
    final tx = _db!.transaction('packages', idbModeReadOnly);
    final value = await tx.objectStore('packages').getObject(id);
    await tx.completed;
    return value;
  }

  static Future<void> _put(Map<String, Object> value) async {
    final tx = _db!.transaction('packages', idbModeReadWrite);
    await tx.objectStore('packages').put(value);
    await tx.completed;
  }

  static Future<Uint8List>? _bundled;
  static Future<Uint8List> _bundledZip() => _bundled ??= rootBundle
      .load(bundleAsset)
      .then((data) => data.buffer.asUint8List());

  static Future<Map<String, String>> _decode(Uint8List zip) =>
      compute(ItalicBundle.adapt, zip, debugLabel: 'ITALIC bundle');

  /// Documents of an edition: bundled zip, stored zip, or a legacy record of JSON files.
  static Future<Map<String, String>> _edition(
    int revision,
  ) => _editions[revision] ??=
      () async {
        if (revision == bundledRevision) return _decode(await _bundledZip());
        final stored = _db == null ? null : await _get('revision:$revision');
        if (stored is Map && stored['zip'] is String) {
          return _decode(base64Decode(stored['zip'] as String));
        }
        if (stored is Map && stored['files'] is Map) {
          return Map<String, String>.from(stored['files'] as Map);
        }
        throw StateError(
          'Edizione salvata non disponibile. Il percorso originale resta conservato.',
        );
      }()..catchError((_) {
        _editions.remove(revision);
        return const <String, String>{};
      });

  static Future<String> loadString(String path, {int? revision}) async {
    await initialize();
    final edition = await _edition(revision ?? currentRevision);
    if (edition[path] case final text?) return text;
    if (curated.contains(path)) return rootBundle.loadString(path);
    throw StateError('$path non è nei dati ITALIC.');
  }

  /// Stores a verified bundle zip and makes it the active edition.
  static Future<void> install(
    Uint8List zip, {
    required int revision,
    required String version,
    Map<String, String>? documents,
  }) async {
    await initialize();
    if (_db == null) {
      throw StateError(
        'Archivio aggiornamenti non disponibile. I dati precedenti restano attivi.',
      );
    }
    if (revision <= currentRevision) {
      throw StateError('Questa edizione è già installata.');
    }
    final tx = _db!.transaction('packages', idbModeReadWrite);
    final store = tx.objectStore('packages');
    await store.put({
      'id': 'revision:$revision',
      'revision': revision,
      'version': version,
      'zip': base64Encode(zip), // portable across IndexedDB and sembast
    });
    await store.put({'id': 'active', 'revision': revision, 'version': version});
    await tx.completed;
    if (documents != null) _editions[revision] = Future.value(documents);
    currentRevision = revision;
    currentVersion = version;
  }

  static void notifyInstalled() => changes.value++;
  @visibleForTesting
  static Future<void> reset() async {
    _db?.close();
    _db = null;
    _initializing = null;
    _editions.clear();
    _bundled = null;
    currentRevision = bundledRevision;
    currentVersion = bundledVersion;
  }
}
