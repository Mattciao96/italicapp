import 'package:flutter/foundation.dart';
import 'photo_store_stub.dart'
    if (dart.library.io) 'photo_store_native.dart'
    if (dart.library.js_interop) 'photo_store_web.dart';

/// The installed offline photo pack (one WebP per taxon, published by ITALIC).
class PhotoPackInfo {
  const PhotoPackInfo({
    required this.revision,
    required this.version,
    required this.count,
    required this.bytes,
  });
  final int revision, count, bytes;
  final String version;

  Map<String, Object> toMap() => {
    'revision': revision,
    'version': version,
    'count': count,
    'bytes': bytes,
  };

  static PhotoPackInfo? fromMap(Object? raw) => raw is Map
      ? PhotoPackInfo(
          revision: (raw['revision'] as num).toInt(),
          version: raw['version'] as String,
          count: (raw['count'] as num).toInt(),
          bytes: (raw['bytes'] as num).toInt(),
        )
      : null;
}

/// Where the photos are kept: files on Android/iOS, IndexedDB on the web.
abstract class PhotoBackend {
  Future<Uint8List?> read(int taxonId);
  Future<PhotoPackInfo?> info();

  /// Replaces the whole pack; if it fails, the previous pack stays.
  Future<void> replace(Map<int, Uint8List> photos, PhotoPackInfo info);
  Future<void> clear();
}

class MemoryPhotoBackend implements PhotoBackend {
  final photos = <int, Uint8List>{};
  PhotoPackInfo? stored;
  @override
  Future<Uint8List?> read(int taxonId) async => photos[taxonId];
  @override
  Future<PhotoPackInfo?> info() async => stored;
  @override
  Future<void> replace(Map<int, Uint8List> photos, PhotoPackInfo info) async {
    this.photos
      ..clear()
      ..addAll(photos);
    stored = info;
  }

  @override
  Future<void> clear() async {
    photos.clear();
    stored = null;
  }
}

/// Offline photos of the taxa; the taxon page falls back to the online photo.
class PhotoStore {
  static PhotoBackend? _backend;
  static PhotoBackend get backend => _backend ??= createPhotoBackend();
  @visibleForTesting
  static set backend(PhotoBackend value) => _backend = value;
  static final changes = ValueNotifier<int>(0);

  static Future<Uint8List?> photo(int taxonId) async {
    try {
      return await backend.read(taxonId);
    } catch (_) {
      return null; // storage unavailable: use the online photo
    }
  }

  static Future<PhotoPackInfo?> info() async {
    try {
      return await backend.info();
    } catch (_) {
      return null;
    }
  }

  static Future<void> install(
    Map<int, Uint8List> photos,
    PhotoPackInfo info,
  ) async {
    await backend.replace(photos, info);
    changes.value++;
  }

  static Future<void> clear() async {
    await backend.clear();
    changes.value++;
  }
}
