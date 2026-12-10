import 'dart:convert';
import 'dart:io';
import 'package:italicapp/data/italic_bundle.dart';
import 'package:italicapp/data/scientific_data.dart';

Map<String, String>? _documents;

/// An app data file as the app reads it: derived from the bundled ITALIC zip,
/// or read from disk for curated assets and test reports.
String italicAsset(String path) {
  _documents ??= ItalicBundle.adapt(
    File(ScientificData.bundleAsset).readAsBytesSync(),
  );
  return _documents![path] ?? File(path).readAsStringSync();
}

Map _json(String path) => jsonDecode(italicAsset(path)) as Map;

/// Checklist size of the bundled edition (it changes with every ITALIC edition).
int get taxaCount => (_json(ItalicBundle.checklistPath)['taxa'] as List).length;

/// Figures of the bundled general key, so tests follow ITALIC's edits to key 1692.
({
  int covered,
  int extra,
  int unresolved,
  int unrepresented,
  int paths,
  int couplets,
  String cladoniaGroup,
})
get keyStats {
  final key = _json(ItalicBundle.generalKeyPath);
  return (
    covered: (key['taxa'] as List).length,
    extra: (key['additionalSourceTaxa'] as List).length,
    unresolved:
        ((key['diagnostics'] as Map)['unresolvedTerminals'] as List).length,
    unrepresented: (key['unrepresentedTaxa'] as List).length,
    paths: key['pathCount'] as int,
    couplets: (key['nodes'] as List)
        .where((n) => ((n as Map)['choices'] as List).isNotEmpty)
        .length,
    cladoniaGroup:
        (key['nodes'] as List).cast<Map>().firstWhere(
              (n) => n['unresolvedLabel'] == 'Cladonia coccifera-group',
            )['id']
            as String,
  );
}

/// Cells with a value in the bundled character matrix (omitted cells are unknown).
int get matrixCells => (_json(ItalicBundle.matrixPath)['taxa'] as List).fold(
  0,
  (sum, row) => sum + ((row as Map)['cells'] as Map).length,
);

/// Taxa whose ITALIC reproduction code indicates soredia / isidia.
int reproductionIndications(String cell) =>
    (_json(ItalicBundle.traitsPath)['taxa'] as List)
        .where((row) => ((row as Map)['cells'] as Map)[cell] == 1)
        .length;

/// Checklist taxa whose ecological scale [label] includes class [value].
int taxaWithScale(String label, int value) =>
    (_json(ItalicBundle.checklistPath)['taxa'] as List).where((t) {
      final scale = ((t as Map)['ecologicalScales'] as Map?)?[label] as Map?;
      return (scale?['values'] as List?)?.contains(value) ?? false;
    }).length;
