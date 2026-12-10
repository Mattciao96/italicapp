import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'photo_store.dart';

PhotoBackend createPhotoBackend() => _FilePhotoBackend();

/// One file per photo. On iOS in Library/Caches: Apple wants re-downloadable data
/// out of the iCloud backup; on Android in the private app storage.
class _FilePhotoBackend implements PhotoBackend {
  Future<Directory>? _root;
  Future<Directory> get root => _root ??=
      (Platform.isIOS
              ? getApplicationCacheDirectory()
              : getApplicationSupportDirectory())
          .then((d) => Directory('${d.path}/italic_photos'));

  @override
  Future<Uint8List?> read(int taxonId) async {
    final file = File('${(await root).path}/$taxonId.webp');
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<PhotoPackInfo?> info() async {
    final file = File('${(await root).path}/info.json');
    return await file.exists()
        ? PhotoPackInfo.fromMap(jsonDecode(await file.readAsString()))
        : null;
  }

  @override
  Future<void> replace(Map<int, Uint8List> photos, PhotoPackInfo info) async {
    final dir = await root;
    final next = Directory('${dir.path}.new');
    if (await next.exists()) await next.delete(recursive: true);
    await next.create(recursive: true);
    for (final e in photos.entries) {
      await File('${next.path}/${e.key}.webp').writeAsBytes(e.value);
    }
    await File(
      '${next.path}/info.json',
    ).writeAsString(jsonEncode(info.toMap()));
    if (await dir.exists()) await dir.delete(recursive: true);
    await next.rename(dir.path);
  }

  @override
  Future<void> clear() async {
    final dir = await root;
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
