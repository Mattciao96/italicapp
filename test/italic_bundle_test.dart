import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:italicapp/data/character_matrix_repository.dart';
import 'package:italicapp/data/identification_repository.dart';
import 'package:italicapp/data/italic_api_traits_repository.dart';
import 'package:italicapp/data/italic_bundle.dart';
import 'package:italicapp/data/italic_reference_repository.dart';
import 'package:italicapp/data/scientific_data.dart';
import 'package:italicapp/services/reconstructed_key.dart';

void main() {
  final zip = File(ScientificData.bundleAsset).readAsBytesSync();
  final bundle = ItalicBundle.read(ItalicBundle.unzip(zip));
  final docs = bundle.toLegacyAssets();
  Map read(String path) =>
      jsonDecode(docs[path] ?? File(path).readAsStringSync()) as Map;
  final reference = (read(ItalicBundle.checklistPath)['taxa'] as List)
      .cast<Map>()
      .map((m) => ItalicTaxon.fromMap(Map<String, dynamic>.from(m)))
      .toList();

  test('The bundled zip is the edition the app declares', () {
    expect(bundle.revision, ScientificData.bundledRevision);
    expect(reference.length, bundle.taxa.length);
    expect(reference.map((t) => t.italicId).toSet().length, reference.length);
  });

  test('Every derived document passes the repositories’ own checks', () {
    final matrix = CharacterMatrix.fromMap(
      read(ItalicBundle.matrixPath),
      reference,
    );
    expect(matrix.taxa, hasLength(reference.length));
    ApiTraitsMatrix.fromMap(read(ItalicBundle.traitsPath), reference);
    final key = ReconstructedKey.fromMap(
      read(ItalicBundle.generalKeyPath),
      reference,
    );
    expect(key.nodes.length, greaterThan(9000));
    ReconstructedKey.fromMap(read(ReconstructedKey.asset), reference);
    final keys = (read(ItalicBundle.genusKeysPath)['keys'] as List).cast<Map>();
    expect(
      keys.map(GenusKey.fromMap).whereType<GenusKey>(),
      hasLength(keys.length),
    );
  });

  test('ITALIC ecology codes become the labels the app shows', () {
    final taxon = reference.firstWhere(
      (t) => t.ecologyCodes['substrata'] == 'Epiph-Lign',
    );
    expect(taxon.substrata, 'bark; lignum');
    expect(taxon.sourceUrl, ItalicBundle.taxonPage(taxon.italicId!));
    final scales = reference.firstWhere((t) => t.ecologicalScales.isNotEmpty);
    final first = scales.ecologicalScales.values.first as Map;
    expect(first['values'], [
      for (var v = first['min'] as int; v <= (first['max'] as int); v++) v,
    ]);
  });

  test('Photos point to the WebP published by ITALIC, with credit', () {
    final row = bundle.checklistTaxon({
      ...bundle.taxa.first,
      'image': {
        'file': 'img/${bundle.taxa.first['id']}.webp',
        'author': 'P.L. Nimis',
        'owner': 'University of Trieste',
        'licence': 'CC BY-SA 4.0',
      },
    });
    final photo = ItalicTaxon.fromMap(Map<String, dynamic>.from(row)).photo!;
    expect(
      photo.url.toString(),
      'https://italic.units.it/app/data/img/${bundle.taxa.first['id']}.webp',
    );
    expect(photo.credit, '© P.L. Nimis · University of Trieste · CC BY-SA 4.0');
  });

  test(
    'Review states keep auto extractions and the pilot apart from expert checks',
    () {
      expect(ItalicBundle.review('auto'), 'needs_review');
      expect(ItalicBundle.review('manual'), 'needs_expert_review');
      expect(ItalicBundle.review('confirmed'), 'expert_confirmed');
      final pilot =
          (read(ItalicBundle.matrixPath)['taxa'] as List)
                  .cast<Map>()
                  .firstWhere((r) => r['italicId'] == 978)['cells']
              as Map;
      expect(
        pilot.values.map((c) => (c as Map)['review']),
        contains('needs_expert_review'),
      );
    },
  );

  test('Names that differ only by accents or spaces are the same taxon', () {
    expect(
      ItalicBundle.normalizedName('Absconditella  annexa (Arnold) Vězda'),
      ItalicBundle.normalizedName('Absconditella annexa (Arnold) Vezda'),
    );
  });
}
