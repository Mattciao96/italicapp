import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

/// The ITALIC offline bundle (https://italic.units.it/app/data/, built by ITALIC
/// twice a year from its database) turned into the documents the repositories read.
///
/// The bundle replaces the old scraping/API/SQL-dump pipeline of `tools/`:
/// ITALIC publishes the data, the app only reshapes it. Pure Dart, so it also runs
/// in an isolate and in plain `dart test`.
class ItalicBundle {
  ItalicBundle._(
    this.taxa,
    this.vocab,
    this.key,
    this.genera,
    this.characters,
    this.originalKeys,
    this.version,
    this.revision,
    this.builtAt,
  );

  /// Bundle layout this app reads (manifest `format`).
  static const format = 1;

  /// Where ITALIC publishes manifest, bundles and photos.
  static const dataBase = 'https://italic.units.it/app/data/';

  /// Text files of a bundle zip; anything else in the archive is ignored.
  static Map<String, String> unzip(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    return {
      for (final entry in archive.files)
        if (entry.isFile && files.contains(entry.name))
          entry.name: utf8.decode(entry.content as List<int>),
    };
  }

  /// Zip bytes to the documents the repositories read (run it in an isolate).
  static Map<String, String> adapt(List<int> zip) =>
      ItalicBundle.read(unzip(zip)).toLegacyAssets();

  /// Files inside `italic-data-<version>.zip`.
  static const files = [
    'taxa.json',
    'vocab.json',
    'general_key.json',
    'genera.json',
    'description_characters.json',
    'original_keys.json',
  ];

  /// Documents produced for the repositories (the curated ones stay app assets).
  static const checklistPath = 'assets/italic/italic_checklist.json';
  static const traitsPath = 'assets/italic/api_traits_matrix_v2.json';
  static const matrixPath = 'assets/italic/character_matrix_v2.json';
  static const generalKeyPath =
      'assets/italic/general_reconstructed_key_v1.json';
  static const genusKeysPath = 'assets/italic/italic_genus_keys.json';
  static const originalKeysPath = 'assets/italic/original_keys_v1.json';
  static const keyCatalogPath = 'assets/italic/original_key_catalog_v1.json';
  static const derivedPaths = [
    checklistPath,
    traitsPath,
    matrixPath,
    generalKeyPath,
    genusKeysPath,
    originalKeysPath,
    keyCatalogPath,
  ];

  final List<Map> taxa;
  final Map vocab, key;
  final List<Map> genera, characters;
  final Map originalKeys;
  final String version, builtAt;
  final int revision;

  factory ItalicBundle.read(Map<String, String> files) {
    for (final name in ItalicBundle.files) {
      if (!files.containsKey(name)) {
        throw FormatException('Il pacchetto ITALIC non contiene $name.');
      }
    }
    Object? read(String name) => jsonDecode(files[name]!);
    final taxa = read('taxa.json') as Map;
    final list = (taxa['taxa'] as List).cast<Map>();
    final ids = list.map((t) => t['id']).toSet();
    if (list.isEmpty || list.length > 15000 || ids.length != list.length) {
      throw const FormatException('Checklist ITALIC non valida.');
    }
    return ItalicBundle._(
      list,
      read('vocab.json') as Map,
      read('general_key.json') as Map,
      (read('genera.json') as List).cast<Map>(),
      (read('description_characters.json') as List).cast<Map>(),
      read('original_keys.json') as Map,
      taxa['version'] as String,
      taxa['revision'] as int,
      taxa['built_at'] as String,
    );
  }

  /// All derived documents, as JSON strings keyed by their legacy asset path.
  Map<String, String> toLegacyAssets() => {
    checklistPath: jsonEncode(checklist()),
    traitsPath: jsonEncode(traitsMatrix()),
    matrixPath: jsonEncode(characterMatrix()),
    generalKeyPath: jsonEncode(generalKey()),
    genusKeysPath: jsonEncode(genusKeys()),
    originalKeysPath: jsonEncode(originalKeyArchive()),
    keyCatalogPath: jsonEncode(originalKeyCatalog()),
  };

  static String taxonPage(int id) =>
      'https://italic.units.it/index.php?num=$id&procedure=taxonpage';

  Map<String, String> _labels(String name) =>
      Map<String, String>.from(vocab[name] as Map);

  // ---------------------------------------------------------------- checklist

  static const _ecologyFields = {
    'growth_form': 'growthForm',
    'photobiont': 'photobiont',
    'reproduction': 'reproductiveStrategy',
    'substrata': 'substrata',
  };
  static const _traitFields = {
    'oc': 'OC',
    'coast': 'COAST',
    'srw': 'SRW',
    'paras': 'PARAS',
    'tax': 'TAX',
    'metal': 'METAL',
    'pion': 'PION',
  };

  Map<String, dynamic> checklistTaxon(Map t) {
    final id = t['id'] as int;
    final ecology = Map<String, dynamic>.from(t['ecology'] as Map? ?? {});
    final substrata = _labels('substrata');
    final codes = ((ecology['substrata'] as String?) ?? '').split('-');
    final indicators = vocab['indicators'] as Map;
    final commonness = (vocab['commonness'] as List).cast<String>();
    final ecoregions = _labels('ecoregions');
    final image = t['image'] as Map?;
    return {
      'scientificName': t['name'],
      'italicId': id,
      'synonyms': t['synonyms'] ?? const [],
      if (t['distribution'] case final String d when d.isNotEmpty)
        'distribution': d,
      'description': t['description'] ?? '',
      if (t['notes'] != null) 'note': t['notes'],
      if (ecology['growth_form'] != null)
        'growthForm': _labels('growth_form')[ecology['growth_form']],
      if (ecology['substrata'] != null)
        'substrata': [
          for (final e in substrata.entries)
            if (codes.contains(e.key)) e.value,
        ].join('; '),
      if (ecology['photobiont'] != null)
        'photobiont': _labels('photobiont')[ecology['photobiont']],
      if (ecology['reproduction'] != null)
        'reproductiveStrategy': _labels(
          'reproduction',
        )[ecology['reproduction']],
      if (t['commonness'] case final Map c)
        'belts': {
          for (final e in c.entries)
            ecoregions[e.key]!: commonness[e.value as int],
        },
      if (t['indicators'] case final Map scales)
        'ecologicalScales': {
          for (final e in scales.entries)
            (indicators[e.key] as Map)['label']: {
              'min': (e.value as List)[0],
              'max': (e.value as List)[1],
              'values': [
                for (
                  var v = (e.value as List)[0] as int;
                  v <= ((e.value as List)[1] as int);
                  v++
                )
                  v,
              ],
            },
        },
      'sourceUrl': taxonPage(id),
      if (t['ecology'] != null)
        'ecologyCodes': {
          for (final e in _ecologyFields.entries) e.value: ecology[e.key] ?? '',
        },
      if (t['ecology'] != null)
        'ecologicalTraits': {
          for (final e in _traitFields.entries)
            if (ecology[e.key] != null) e.value: ecology[e.key],
        },
      if (image != null)
        'image': {
          'url': '$dataBase${image['file']}',
          if (image['author'] != null) 'author': image['author'],
          if (image['owner'] != null) 'owner': image['owner'],
          if (image['licence'] != null) 'licence': image['licence'],
        },
    };
  }

  Map<String, dynamic> checklist() => {
    'metadata': {
      'source': 'https://italic.units.it/',
      'source_name': 'ITALIC · dati offline per italicGo $version',
      'generated_at': builtAt,
      'count': taxa.length,
      'checklist_count': taxa.length,
      'status': 'italic-offline-bundle-v1',
      'images': 'bundle',
      'ecology_enrichment': {
        'source': 'ITALIC offline bundle',
        'matched_taxa': taxa.where((t) => t['ecology'] != null).length,
        'imported_at': builtAt,
      },
    },
    'taxa': [for (final t in taxa) checklistTaxon(t)],
  };

  // ------------------------------------------------------------ traits matrix

  /// Italian labels of the /api/v2/traits-pa columns.
  static const traitLabels = {
    'growth_form_fruticose': 'Tallo fruticoso',
    'growth_form_foliose': 'Tallo foglioso',
    'growth_form_squamulose': 'Tallo squamuloso',
    'growth_form_leprose': 'Tallo leproso',
    'growth_form_crustose': 'Tallo crostoso',
    'growth_form_lichenicolous': 'Lichenicolo (campo API growth_form)',
    'photobiont_cyanobacterial': 'Fotobionte cianobatterico',
    'photobiont_trentepohlioid': 'Fotobionte trentepohlioide',
    'photobiont_chlorococcoid': 'Fotobionte clorococcoide',
    'photobiont_absent': 'Fotobionte assente',
    'ascocarps_present': 'Ascocarpi presenti',
    'ascocarps_perithecioid': 'Ascocarpi peritecioidi',
    'ascocarps_apothecioid': 'Ascocarpi apotecioidi',
    'apothecia_lecanorine': 'Apoteci lecanorini',
    'apothecia_lirelliform': 'Apoteci lirelliformi',
    'ascospores_pigmented': 'Ascospore pigmentate',
    'ascospores_hyaline': 'Ascospore ialine',
    'ascospores_1-celled': 'Ascospore unicellulari',
    'ascospores_2-celled': 'Ascospore bicellulari',
    'ascospores_more_than_2-celled': 'Ascospore con più di due cellule',
    'ascospores_polarilocular': 'Ascospore polariloculari',
    'ascospores_muriform_or_submuriform': 'Ascospore muriformi / submuriformi',
    'ascospores_less_than_8_per_ascus': 'Meno di 8 ascospore per asco',
    'ascospores_8_per_ascus': '8 ascospore per asco',
    'ascospores_more_than_8_per_ascus': 'Più di 8 ascospore per asco',
    'cortex_k_negative': 'Corteccia K−',
    'cortex_k_yellow_to_orange': 'Corteccia K+ giallo / arancio',
    'cortex_k_red': 'Corteccia K+ rosso',
    'cortex_k_yellow_turning_to_red': 'Corteccia K+ giallo → rosso',
  };
  static const reproductionLabels = {
    'reproduction_soredia_or_similar':
        'Riproduzione · soredi o strutture simili',
    'reproduction_isidia_or_similar': 'Riproduzione · isidi o strutture simili',
  };

  /// Narrow explicit-text checks: flags only, API values are never repaired.
  static List<Map<String, String>> descriptionConflicts(
    String description,
    Map<String, int?> cells,
  ) {
    final findings = <Map<String, String>>[];
    final eight = RegExp(
      r'\bAsci\s+8[- ]spored\b',
      caseSensitive: false,
    ).firstMatch(description);
    if (eight != null &&
        (cells['ascospores_less_than_8_per_ascus'] == 1 ||
            cells['ascospores_more_than_8_per_ascus'] == 1 ||
            cells['ascospores_8_per_ascus'] == 0)) {
      findings.add({
        'field': 'ascospores_per_ascus',
        'descriptionQuote': eight.group(0)!,
        'reason':
            'API state differs from explicit local description: compare sources',
      });
    }
    final yellow = RegExp(
      r'\bSpot tests?:\s*upper cortex\s+K\+\s*yellow(?=\s*\(|\s*,|\s*;)',
      caseSensitive: false,
    ).firstMatch(description);
    if (yellow != null &&
        (cells['cortex_k_red'] == 1 ||
            cells['cortex_k_yellow_turning_to_red'] == 1)) {
      findings.add({
        'field': 'cortex_K',
        'descriptionQuote': yellow.group(0)!,
        'reason':
            'API red reaction differs from explicit local yellow reaction: compare sources',
      });
    }
    return findings;
  }

  Map<String, dynamic> traitsMatrix() {
    final columns = (vocab['traits'] as List).cast<String>();
    final noData = (vocab['traits_no_data'] as List).cast<int?>();
    final repro = _labels('reproduction');
    return {
      'schemaVersion': 2,
      // same values as /api/v2/traits-pa: the bundle uses the same ITALIC code
      'source': 'ITALIC API v2 traits-pa',
      'semantics':
          '29 API states with 1/0/null plus two positive-only reproductive strategy indications; similar structures included; no manual approval or inferred organ absence',
      'requestedTaxa': taxa.length,
      'errors': const [],
      'bundle': {'version': version, 'revision': revision, 'builtAt': builtAt},
      'characters': [
        for (final c in columns) {'id': c, 'label': traitLabels[c] ?? c},
        for (final e in reproductionLabels.entries)
          {
            'id': e.key,
            'label': e.value,
            'origin': 'local_reproductive_strategy',
          },
      ],
      'taxa': [
        for (final t in taxa)
          () {
            final id = t['id'] as int;
            final values = (t['traits'] as List?)?.cast<int?>() ?? noData;
            final cells = <String, int?>{
              for (var i = 0; i < columns.length; i++) columns[i]: values[i],
            };
            final code =
                ((t['ecology'] as Map?)?['reproduction'] as String?) ?? '';
            final documented = repro.containsKey(code);
            cells['reproduction_soredia_or_similar'] =
                documented && (code == 'A.s' || code == 'S-A.s') ? 1 : null;
            cells['reproduction_isidia_or_similar'] =
                documented && code == 'A.i' ? 1 : null;
            return {
              'italicId': id,
              'scientificName': t['name'],
              'apiName': t['name'],
              'cells': cells,
              'warnings': t['traits'] == null ? 'No data' : '',
              'schemaIssues': const [],
              'review': 'api_source_unreviewed',
              'source': {
                'url': 'https://italic.units.it/api/v2/traits-pa/$id',
                'retrievedAt': builtAt,
                'bundle': version,
              },
              'descriptionConflicts': descriptionConflicts(
                (t['description'] as String?) ?? '',
                cells,
              ),
              'reproductionEvidence': {
                'field': 'ecologyCodes.reproductiveStrategy',
                'quoteField': 'reproductiveStrategy',
                'code': code,
                'quote': repro[code] ?? '',
                'sourceUrl': taxonPage(id),
                'sourceName': 'ITALIC · ecology1.REPRO',
                'snapshotImportedAt': builtAt,
                'status': documented ? 'documented' : 'unknown',
              },
            };
          }(),
      ],
    };
  }

  // --------------------------------------------------------- character matrix

  static const _structured = [
    ('growthForm', 'growth_form', 'Forma di crescita / tipo biologico'),
    ('photobiont', 'photobiont', 'Fotobionte'),
    (
      'reproductiveStrategy',
      'reproduction',
      'Strategia riproduttiva prevalente',
    ),
    ('substrata', 'substrata', 'Substrati documentati'),
  ];

  /// Review states of zapp_description_characters, as the matrix names them.
  static String review(String bundleReview) => switch (bundleReview) {
    'confirmed' => 'expert_confirmed',
    'manual' => 'needs_expert_review',
    _ => 'needs_review',
  };

  Map<String, dynamic> characterMatrix() {
    final byTaxon = <int, Map<String, dynamic>>{};
    for (final c in characters) {
      (byTaxon[c['taxon_id'] as int] ??= {})[c['character'] as String] = {
        'status': c['status'],
        'values': c['values'],
        'review': review(c['review'] as String),
        'evidence': c['evidence'],
      };
    }
    final rows =
        [
          for (final t in taxa)
            () {
              final ecology = (t['ecology'] as Map?) ?? const {};
              final cells = <String, dynamic>{};
              for (final (field, code, _) in _structured) {
                final raw = (ecology[code] as String?) ?? '';
                final options = _labels(code);
                final values = field == 'substrata' && raw.isNotEmpty
                    ? raw.split('-')
                    : [raw];
                if (raw.isNotEmpty && values.every(options.containsKey)) {
                  cells[field] = {
                    'status': 'recorded',
                    'values': (values.toSet().toList()..sort()),
                    'review': 'structured_source',
                    'evidence': [
                      {
                        'field': 'ecologyCodes.$field',
                        'quote': raw,
                        'rule': 'structured-code-v1',
                      },
                    ],
                  };
                }
              }
              cells.addAll(byTaxon[t['id']] ?? const {});
              return {
                'italicId': t['id'],
                'scientificName': t['name'],
                'cells': cells,
              };
            }(),
        ]..sort((a, b) {
          final byName = (a['scientificName'] as String)
              .toLowerCase()
              .compareTo((b['scientificName'] as String).toLowerCase());
          return byName != 0
              ? byName
              : (a['italicId'] as int).compareTo(b['italicId'] as int);
        });
    return {
      'schemaVersion': 1,
      'metadata': {
        'builder': 'italic-offline-bundle-v1',
        'bundle': version,
        'unknown_semantics': 'An omitted cell is unknown, never absent.',
        'review_policy':
            'Description extractions and the curated pilot require expert review unless confirmed in ITALIC. Only the four structured columns feed the preliminary guided key; no extraction feeds automatic exclusion.',
      },
      'characters': [
        for (final (field, code, label) in _structured)
          {
            'id': field,
            'label': label,
            'group': 'Dati strutturati',
            'states': _labels(code),
            'description':
                'Codice originale ITALIC. Una strategia prevalente non documenta l’assenza di altre strutture.',
          },
        ...(vocab['description_characters'] as List).cast<Map>(),
      ],
      'taxa': rows,
    };
  }

  // -------------------------------------------------------------- general key

  static const _accented =
      'àáâãäåāăąçćčďèéêëēėęěìíîïīįıñńňòóôõöøōőŕřśšşťùúûüūůűųýÿźżž';
  static const _plain =
      'aaaaaaaaacccdeeeeeeeeiiiiiiinnnoooooooorrssstuuuuuuuuyyzzz';

  /// Same name up to case, spacing and diacritics (Vězda = Vezda).
  static String normalizedName(String value) {
    final folded = StringBuffer();
    for (final c in value.toLowerCase().split('')) {
      final i = _accented.indexOf(c);
      folded.write(i < 0 ? c : _plain[i]);
    }
    return folded
        .toString()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .join(' ');
  }

  /// The ITALIC general key (key 1692) as a tree of nodes, without inventing branches.
  /// Port of the former tools/build_general_key.py.
  Map<String, dynamic> generalKey() {
    final rows = <int, Map>{};
    final duplicates = <int>{};
    for (final row in (key['keyData'] as List).cast<Map>()) {
      final id = row['leadId'] as int;
      if (rows.containsKey(id)) {
        if (jsonEncode(rows[id]) != jsonEncode(row)) {
          throw const FormatException('Conflicting duplicate lead');
        }
        duplicates.add(id);
      }
      rows[id] = row;
    }
    final children = <int, List<int>>{};
    final roots = <int>[];
    for (final e in rows.entries) {
      final parent = e.value['parentId'] as int?;
      if (parent == null) {
        roots.add(e.key);
      } else if (!rows.containsKey(parent)) {
        throw const FormatException('Orphan source lead');
      } else {
        (children[parent] ??= []).add(e.key);
      }
    }
    if (roots.length != 1 || children.values.any((c) => c.length != 2)) {
      throw const FormatException(
        'Source must have one root and binary branches',
      );
    }
    for (final c in children.values) {
      c.sort();
    }
    final local = {for (final t in taxa) t['id'] as int: t['name'] as String};
    final covered = <int, String>{}, extra = <int, String>{};
    final aliases = <Map>[], unresolved = <Map>[], nodes = <Map>[];
    final seen = <int>{};
    var ordinal = 0, paths = 0;

    // iterative depth-first visit, same order as the recursive original
    final stack = <int>[roots.single];
    while (stack.isNotEmpty) {
      final id = stack.removeLast();
      if (!seen.add(id)) {
        throw const FormatException('Cycle or repeated source edge');
      }
      final row = rows[id]!;
      final identity = 'lead_$id';
      final cs = children[id] ?? const <int>[];
      final node = <String, dynamic>{
        'id': identity,
        'sourceLeadIds': [id],
        'choices': [],
      };
      // the official client numbers all non-species nodes
      if (row['leadSpeciesId'] == null) node['officialNode'] = ++ordinal;
      if (cs.isNotEmpty) {
        if (row['leadSpecies'] != null) {
          throw const FormatException('Species node cannot have children');
        }
        for (final child in cs) {
          final label = (rows[child]!['leadText'] as String?)?.trim() ?? '';
          if (label.isEmpty)
            throw const FormatException('Missing branch condition');
          (node['choices'] as List).add({
            'target': 'lead_$child',
            'sourceLeadId': child,
            'label': label,
            'bindings': <String, String>{},
          });
        }
      } else if (row['italicId'] != null) {
        final taxonId = row['italicId'] as int;
        final name = row['leadSpecies'] as String?;
        if (name == null || name.isEmpty)
          throw const FormatException('Taxon without name');
        if (local[taxonId] case final canonical?) {
          if (normalizedName(canonical) != normalizedName(name)) {
            throw FormatException('Identity conflict for $taxonId');
          }
          covered[taxonId] = canonical;
          if (canonical != name) {
            aliases.add({
              'italicId': taxonId,
              'localName': canonical,
              'sourceName': name,
              'resolution': 'same_id_orthographic_variant',
            });
          }
        } else {
          if (extra[taxonId] case final other? when other != name) {
            throw const FormatException('Conflicting extra taxon name');
          }
          extra[taxonId] = name;
        }
        node
          ..['taxonId'] = taxonId
          ..['scientificName'] = name
          ..['recordId'] = row['leadRecordId']?.toString();
        paths++;
      } else {
        final group = row['leadSpecies'] as String?;
        final label =
            group ?? 'Continuazione non disponibile nella risposta della fonte';
        node
          ..['unresolvedLabel'] = label
          ..['unresolvedKind'] = group != null
              ? 'group'
              : 'missing_continuation';
        unresolved.add({
          'node': identity,
          'label': label,
          'kind': node['unresolvedKind'],
          'legacyTo': row['leadTo'],
        });
      }
      nodes.add(node);
      stack.addAll(cs.reversed);
    }
    if (seen.length != rows.length) {
      throw const FormatException('Disconnected source nodes');
    }
    final byId = {for (final t in taxa) t['id'] as int: t};
    final missing = [
      for (final id
          in (local.keys.toSet().difference(covered.keys.toSet()).toList()
            ..sort()))
        {
          'italicId': id,
          'scientificName': local[id],
          'associatedKeys': [
            for (final k
                in (byId[id]!['keys'] as List? ?? const []).cast<Map>())
              {
                'url':
                    'https://dryades.units.it/home/index.php?procedure=ext_key_home&key_type=lic&key_id=${k['key_id']}',
                'title': k['title'],
              },
          ],
          'auditUrl': 'https://italic.units.it/api/v2/keys/$id',
        },
    ];
    List<Map> sortedTaxa(Map<int, String> m) => [
      for (final id in (m.keys.toList()..sort()))
        {'italicId': id, 'scientificName': m[id]},
    ];
    return {
      'schemaVersion': 1,
      'id': 'italic-general-reconstructed-v1',
      'genus': null,
      'title': 'Chiave generale ITALIC',
      'root': 'lead_${roots.single}',
      'status': 'reconstructed_key_conditions',
      'language': 'en',
      'source': {
        'keyId': 'full',
        'keyUrl': 'https://italic.units.it/key-maker/full/nodes/1/interactive',
        'fullKeyUrl': 'https://italic.units.it/api/v1/full-key',
        'bundle': version,
        'accessedOn': builtAt.substring(0, 10),
        'citation':
            'Nimis P.L. (2026), The lichens of Italy – An interactive guide; Conti M., Martellos S., Nimis P.L. (2026), ITALIC Keymaker.',
      },
      'referenceCount': taxa.length,
      'taxa': sortedTaxa(covered),
      'additionalSourceTaxa': sortedTaxa(extra),
      'unrepresentedTaxa': missing,
      'identityAliases': aliases,
      'diagnostics': {
        'duplicateImageVariants': (duplicates.toList()..sort()),
        'unavailableRecords': const [],
        'unresolvedTerminals': unresolved,
      },
      'nodes': nodes,
      'pathCount': paths,
    };
  }

  // --------------------------------------------------------------- genus keys

  Map<String, dynamic> genusKeys() {
    final sorted = [...genera]
      ..sort((a, b) => (a['genus'] as String).compareTo(b['genus'] as String));
    final keys = [
      for (final g in sorted)
        if (g['key_id'] != null)
          {
            'id': g['id'],
            'genus': g['genus'],
            'name': g['name'],
            'url':
                'https://italic.units.it/flora/index.php?procedure=ext_key_home&key_id=${g['key_id']}',
          },
    ];
    return {
      'metadata': {
        'source': 'ITALIC · Generi_note',
        'count': keys.length,
        'content': 'Links only; external keys require an internet connection',
      },
      'keys': keys,
    };
  }

  // ------------------------------------------------------------ original keys

  static String keyPage(int id) =>
      'https://italic.units.it/flora/index.php?procedure=ext_key_home&key_id=$id';

  /// Short Italian names of the local keys in the app's catalogue.
  static const localKeyTitles = {
    51: 'Carso classico',
    241: 'Italia settentrionale',
    1611: 'Alpi · fascia alpina',
    9707: 'Lituania',
  };

  List<Map> get _originalKeys => (originalKeys['keys'] as List).cast<Map>();

  /// original_keys_v1.json: couplets with two leads, each to a couplet or a species.
  Map<String, dynamic> originalKeyArchive() {
    final descriptions = (originalKeys['descriptions'] as List).cast<String>();
    final accessed = builtAt.substring(0, 10);
    final keys = <Map<String, dynamic>>[];
    for (final k in _originalKeys) {
      final couplets = <int, List<Map<String, dynamic>>>{};
      for (final row in (k['keyData'] as List).cast<Map>()) {
        couplets.putIfAbsent(row['coupletNumber'] as int, () => []).add({
          'label': row['leadText'] ?? '',
          if (row['leadTo'] case final int target)
            'target': target
          else ...{
            'name': row['leadSpecies'],
            'italicId': row['italicId'],
            'description': row['description'] == null
                ? ''
                : descriptions[row['description'] as int],
          },
        });
      }
      final numbers = couplets.keys.toSet();
      final reached = <int>{1}, missing = <int>{};
      final queue = [1];
      while (queue.isNotEmpty) {
        for (final lead in couplets[queue.removeLast()] ?? const <Map>[]) {
          if (lead['target'] case final int t) {
            if (!numbers.contains(t)) {
              missing.add(t);
            } else if (reached.add(t)) {
              queue.add(t);
            }
          }
        }
      }
      for (final n in numbers.difference(reached)) {
        for (final lead in couplets[n]!) {
          if (lead['target'] case final int t when !numbers.contains(t)) {
            missing.add(t);
          }
        }
      }
      final licence = k['licence'] as String;
      final key = <String, dynamic>{
        'id': k['key_id'],
        'status': 'available',
        'title': k['title'],
        'credits': [
          k['authors'],
          k['credits'],
        ].whereType<String>().where((s) => s.isNotEmpty).join(' '),
        'introduction': k['introduction'] ?? '',
        'sourceUrl': keyPage(k['key_id'] as int),
        'license': licence.contains('CC BY-SA 4.0') ? 'CC BY-SA 4.0' : licence,
        'licenseSource': 'https://italic.units.it/?c=62&procedure=base&t=61',
        'accessedOn': accessed,
        'nodes': [
          for (final n in couplets.keys.toList()..sort())
            {'number': n, 'choices': couplets[n]},
        ],
        'missingTargets': missing.toList()..sort(),
        'unreachableCouplets': numbers.difference(reached).toList()..sort(),
      };
      key['sha256'] = sha256.convert(utf8.encode(jsonEncode(key))).toString();
      keys.add(key);
    }
    // genus keys linked by ITALIC whose text is not in the bundle (e.g. not yet published)
    final bundled = keys.map((k) => k['id']).toSet();
    for (final g in genera) {
      final id = g['key_id'];
      if (id is int && bundled.add(id)) {
        keys.add({
          'id': id,
          'status': 'unavailable',
          'reason': 'Not in ITALIC $version',
        });
      }
    }
    return {
      'schemaVersion': 1,
      'source': 'Published ITALIC/FRIDA original textual keys',
      'accessedOn': accessed,
      'scope':
          'ITALIC $version: texts and numbered routes; online illustrations are not included',
      'keys': keys,
    };
  }

  /// original_key_catalog_v1.json: local keys first, then the keys of Italy by title.
  Map<String, dynamic> originalKeyCatalog() {
    final local = _originalKeys.where((k) => k['category'] == 'local');
    final italy = _originalKeys.where((k) => k['category'] != 'local').toList()
      ..sort((a, b) => (a['title'] as String).compareTo(b['title'] as String));
    return {
      'schemaVersion': 1,
      'sourceUrl': 'https://italic.units.it/?procedure=idkeys',
      'accessedOn': builtAt.substring(0, 10),
      'keys': [
        for (final k in [...local, ...italy])
          {
            'id': k['key_id'],
            'category': k['category'] == 'local' ? 'local' : 'italy',
            'shortTitle': localKeyTitles[k['key_id']] ?? k['title'],
            'name': k['title'],
            'url': keyPage(k['key_id'] as int),
          },
      ],
    };
  }
}
