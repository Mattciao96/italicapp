import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Deletes the photo atlas of versions up to 0.8.25 (GitHub parts, up to 184 MB).
Future<void> removeOldAtlasFiles() async {
  final folder = Directory(
    '${(await getApplicationSupportDirectory()).path}/photo_atlas',
  );
  if (await folder.exists()) await folder.delete(recursive: true);
}
