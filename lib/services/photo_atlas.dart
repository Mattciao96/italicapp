import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:idb_shim/idb.dart';

import '../data/observation_database.dart';
import '../data/photo_store.dart';
import 'data_updates.dart';
import 'photo_atlas_files.dart';

/// The photos of the species pages for use without a network: the photo pack ITALIC
/// publishes with each data edition (one WebP per taxon, about 50 MB), announced in
/// https://italic.units.it/app/data/manifest.json and verified by size and sha256.
class PhotoAtlas extends ChangeNotifier {
  PhotoAtlas({this.factory, DataUpdates Function()? updates})
    : _updates = updates ?? DataUpdates.new;

  static final shared = PhotoAtlas();

  /// Only for the "guide seen" preference (tests pass an in-memory factory).
  final IdbFactory? factory;
  final DataUpdates Function() _updates;
  Future<Database>? _opening;
  Future<void>? _loading;
  DataUpdates? _download;

  /// The photos on this device, null if none were downloaded.
  PhotoPackInfo? installed;

  /// The latest edition announced by ITALIC, after [check].
  DataRelease? release;
  bool downloading = false, removing = false, checking = false;
  bool _cancelled = false;
  int transferred = 0;

  /// Changes whenever the stored photos change, so open pages reload them.
  int revision = 0;
  String? error;

  PhotoRelease? get pack => release?.photos;
  int get storedBytes => installed?.bytes ?? 0;
  bool get ready => installed != null;

  /// A newer photo pack than the stored one is published.
  bool get updateAvailable =>
      pack != null &&
      installed != null &&
      installed!.revision < release!.revision;
  bool get working => downloading || removing;

  Future<void> initialize() => _loading ??= _readInstalled();

  Future<void> _readInstalled() async {
    unawaited(_removeOldAtlas());
    installed = await PhotoStore.info();
    notifyListeners();
  }

  /// Frees the space of the GitHub atlas of versions up to 0.8.25.
  Future<void> _removeOldAtlas() async {
    try {
      await removeOldAtlasFiles();
      final tx = (await _database()).transaction('parts', idbModeReadWrite);
      await tx.objectStore('parts').clear();
      await tx.completed;
    } catch (_) {
      // Nothing to free, or no local storage: the new photos do not depend on it.
    }
  }

  /// Reads the manifest (needs a connection); false when offline or not published.
  Future<bool> check() async {
    if (checking) return pack != null;
    checking = true;
    error = null;
    notifyListeners();
    final updates = _updates();
    try {
      release = await updates.check();
      if (pack == null) {
        error = 'ITALIC non ha ancora pubblicato le foto per l’app.';
      }
    } catch (_) {
      error =
          'Serve una connessione a internet per scaricare le foto. Riprova quando sei online.';
    } finally {
      updates.close();
      checking = false;
      notifyListeners();
    }
    return pack != null;
  }

  Future<void> download() async {
    if (working) return;
    downloading = true;
    _cancelled = false;
    transferred = 0;
    error = null;
    notifyListeners();
    final updates = _download = _updates();
    try {
      await initialize();
      if (pack == null && !await check()) return;
      final bytes = pack!.bytes;
      installed = await updates.installPhotos(
        release!,
        progress: (p) {
          if (_cancelled) throw StateError('Download interrotto');
          final now = (p * bytes).round();
          // Keep the progress indicator smooth without rebuilding on every HTTP packet.
          if (now - transferred >= 256 * 1024 || p >= 1) {
            transferred = now;
            notifyListeners();
          }
        },
      );
      revision++;
    } catch (_) {
      error = _cancelled
          ? null
          : 'Download interrotto. Le foto precedenti restano disponibili. Verifica rete e spazio libero, poi riprova.';
    } finally {
      updates.close();
      _download = null;
      transferred = 0;
      downloading = false;
      notifyListeners();
    }
  }

  /// Stops the download; the next one starts again from the beginning.
  void pause() {
    _cancelled = true;
    _download?.close();
  }

  Future<void> remove() async {
    if (working) return;
    removing = true;
    error = null;
    notifyListeners();
    try {
      await PhotoStore.clear();
      installed = null;
      revision++;
    } catch (_) {
      error = 'Impossibile rimuovere le foto. Riprova.';
    } finally {
      removing = false;
      notifyListeners();
    }
  }

  /// The stored photo of a taxon, null if the photos were not downloaded.
  Future<Uint8List?> image(int taxonId) => PhotoStore.photo(taxonId);

  Future<Database> _database() => _opening ??= _open();

  Future<Database> _open() async {
    try {
      final provider = factory ?? await observationDatabaseFactory();
      if (provider == null) throw StateError('Archivio locale non disponibile');
      return await provider.open(
        'italicapp_photo_atlas',
        version: 1,
        onUpgradeNeeded: (event) {
          event.database.createObjectStore('parts');
          event.database.createObjectStore('preferences');
        },
      );
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<bool> guideSeen() async {
    final tx = (await _database()).transaction('preferences', idbModeReadOnly);
    final seen = await tx.objectStore('preferences').getObject('welcome-v1');
    await tx.completed;
    return seen == true;
  }

  Future<void> markGuideSeen() async {
    final tx = (await _database()).transaction('preferences', idbModeReadWrite);
    await tx.objectStore('preferences').put(true, 'welcome-v1');
    await tx.completed;
  }
}
