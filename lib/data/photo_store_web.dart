import 'package:flutter/foundation.dart';
import 'package:idb_shim/idb_browser.dart';
import 'photo_store.dart';

PhotoBackend createPhotoBackend() => _IdbPhotoBackend();

/// Photos as binary values in IndexedDB (key: taxon id; 'info': the pack).
class _IdbPhotoBackend implements PhotoBackend {
  Future<Database>? _db;
  Future<Database> get db => _db ??= getIdbFactory()!.open(
    'italicapp_photos',
    version: 1,
    onUpgradeNeeded: (e) => e.database.createObjectStore('photos'),
  );

  Future<Object?> _get(Object key) async {
    final tx = (await db).transaction('photos', idbModeReadOnly);
    final value = await tx.objectStore('photos').getObject(key);
    await tx.completed;
    return value;
  }

  @override
  Future<Uint8List?> read(int taxonId) async => switch (await _get(taxonId)) {
    final Uint8List bytes => bytes,
    final List<int> bytes => Uint8List.fromList(bytes),
    _ => null,
  };

  @override
  Future<PhotoPackInfo?> info() async =>
      PhotoPackInfo.fromMap(await _get('info'));

  @override
  Future<void> replace(Map<int, Uint8List> photos, PhotoPackInfo info) async {
    final tx = (await db).transaction('photos', idbModeReadWrite);
    final store = tx.objectStore('photos');
    await store.clear();
    for (final e in photos.entries) {
      await store.put(e.value, e.key);
    }
    await store.put(info.toMap(), 'info');
    await tx.completed;
  }

  @override
  Future<void> clear() async {
    final tx = (await db).transaction('photos', idbModeReadWrite);
    await tx.objectStore('photos').clear();
    await tx.completed;
  }
}
