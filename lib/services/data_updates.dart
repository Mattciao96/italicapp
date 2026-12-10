import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import '../data/scientific_data.dart';
import '../data/italic_bundle.dart';
import '../data/italic_reference_repository.dart';
import '../data/character_matrix_repository.dart';
import '../data/italic_api_traits_repository.dart';
import '../data/identification_repository.dart';
import 'reconstructed_key.dart';

/// An edition announced by https://italic.units.it/app/data/manifest.json.
class DataRelease {
  const DataRelease({
    required this.revision,
    required this.version,
    required this.bytes,
    required this.sha256Hash,
    required this.dataUrl,
    this.format = ItalicBundle.format,
  });
  final int revision, bytes, format;
  final String version, sha256Hash;
  final Uri dataUrl;

  /// False when the bundle layout is newer than this app: update the app first.
  bool get supported => format == ItalicBundle.format;

  static bool trusted(Uri uri) =>
      uri.scheme == 'https' &&
      uri.host == 'italic.units.it' &&
      uri.path.startsWith('/app/data/') &&
      uri.userInfo.isEmpty &&
      !uri.hasPort;

  factory DataRelease.fromManifest(Map raw, Uri manifest) {
    final data = raw['data'] as Map;
    final url = manifest.resolve(data['url'] as String);
    final length = data['bytes'] as int;
    if (length <= 0 ||
        length > 70 * 1024 * 1024 ||
        !trusted(url) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(data['sha256'] as String)) {
      throw const FormatException('Pacchetto di aggiornamento non valido.');
    }
    return DataRelease(
      revision: raw['revision'] as int,
      version: 'ITALIC ${raw['version']}',
      bytes: length,
      sha256Hash: data['sha256'] as String,
      dataUrl: url,
      format: raw['format'] as int,
    );
  }
}

class DataUpdates {
  DataUpdates({http.Client? client}) : client = client ?? http.Client();
  final http.Client client;
  static final manifest = Uri.parse('${ItalicBundle.dataBase}manifest.json');

  Future<DataRelease?> check() async {
    final response = await client
        .get(manifest, headers: {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200 || response.bodyBytes.length > 65536) {
      throw StateError(
        'Controllo aggiornamenti non disponibile. Riprova con una connessione attiva.',
      );
    }
    return DataRelease.fromManifest(
      jsonDecode(utf8.decode(response.bodyBytes)) as Map,
      manifest,
    );
  }

  /// Checks the download and everything the app derives from it; returns the documents.
  static Map<String, String> validate(
    List<int> bytes,
    DataRelease release,
    Map<String, String> curated,
  ) {
    if (bytes.length != release.bytes ||
        sha256.convert(bytes).toString() != release.sha256Hash) {
      throw const FormatException(
        'Download incompleto o non corrispondente alla versione pubblicata.',
      );
    }
    final bundle = ItalicBundle.read(ItalicBundle.unzip(bytes));
    if (bundle.revision != release.revision) {
      throw const FormatException('Versione dei dati non corrispondente.');
    }
    final files = bundle.toLegacyAssets();
    Map read(String path) => jsonDecode(files[path] ?? curated[path]!) as Map;
    final reference = (read(ItalicBundle.checklistPath)['taxa'] as List)
        .cast<Map>()
        .map((m) => ItalicTaxon.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    CharacterMatrix.fromMap(read(ItalicBundle.matrixPath), reference);
    ApiTraitsMatrix.fromMap(read(ItalicBundle.traitsPath), reference);
    ReconstructedKey.fromMap(read(ItalicBundle.generalKeyPath), reference);
    // the curated Physcia key must still match the new checklist
    ReconstructedKey.fromMap(read(ReconstructedKey.asset), reference);
    final keys = read(ItalicBundle.genusKeysPath)['keys'] as List;
    if (keys.any((k) => k is! Map || GenusKey.fromMap(k) == null)) {
      throw const FormatException('Catalogo chiavi non valido.');
    }
    return files;
  }

  Future<void> install(
    DataRelease release, {
    void Function(double)? progress,
  }) async {
    if (!release.supported) {
      throw StateError('Per questi dati serve prima aggiornare l’app.');
    }
    final response = await client
        .send(http.Request('GET', release.dataUrl))
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw StateError(
        'Download non disponibile. I dati attuali restano utilizzabili.',
      );
    }
    final buffer = BytesBuilder(copy: false);
    var received = 0;
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 35),
    )) {
      received += chunk.length;
      if (received > release.bytes) {
        throw const FormatException('Dimensione del download non valida.');
      }
      buffer.add(chunk);
      progress?.call(received / release.bytes);
    }
    final zip = buffer.takeBytes();
    final curated = {
      ReconstructedKey.asset: await rootBundle.loadString(
        ReconstructedKey.asset,
      ),
    };
    final documents = await compute(_validateRequest, (zip, release, curated));
    await ScientificData.install(
      zip,
      revision: release.revision,
      version: release.version,
      documents: documents,
    );
    ReconstructedKey.clearCache();
    GenusKeyCatalog.clearCache();
    ScientificData.notifyInstalled();
  }

  void close() => client.close();
}

Map<String, String> _validateRequest(
  (Uint8List, DataRelease, Map<String, String>) request,
) => DataUpdates.validate(request.$1, request.$2, request.$3);
