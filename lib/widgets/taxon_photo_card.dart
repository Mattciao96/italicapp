import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';
import '../data/italic_reference_repository.dart';
import '../services/photo_atlas.dart';
import '../pages/photo_atlas_page.dart';

/// Main ITALIC photo of a taxon: the downloaded copy, else the online one.
class TaxonPhotoCard extends StatefulWidget {
  const TaxonPhotoCard({super.key, required this.taxon, this.atlas});
  final ItalicTaxon taxon;
  final PhotoAtlas? atlas;

  @override
  State<TaxonPhotoCard> createState() => _TaxonPhotoCardState();
}

class _TaxonPhotoCardState extends State<TaxonPhotoCard> {
  late PhotoAtlas atlas;
  late int revision;
  Future<Uint8List?>? photoBytes;

  @override
  void initState() {
    super.initState();
    atlas = widget.atlas ?? PhotoAtlas.shared;
    revision = atlas.revision;
    atlas.addListener(atlasChanged);
  }

  void atlasChanged() {
    if (atlas.revision == revision) return;
    setState(() {
      revision = atlas.revision;
      photoBytes = null;
    });
  }

  @override
  void didUpdateWidget(TaxonPhotoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taxon.italicId != widget.taxon.italicId) photoBytes = null;
    if (oldWidget.atlas != widget.atlas) {
      atlas.removeListener(atlasChanged);
      atlas = widget.atlas ?? PhotoAtlas.shared;
      revision = atlas.revision;
      atlas.addListener(atlasChanged);
      photoBytes = null;
    }
  }

  @override
  void dispose() {
    atlas.removeListener(atlasChanged);
    super.dispose();
  }

  Future<Uint8List?> localPhoto() =>
      photoBytes ??= atlas.image(widget.taxon.italicId!);

  Uri get source => Uri.https('italic.units.it', '/dolichens/index.php', {
    'procedure': 'taxonpage',
    'num': '${widget.taxon.italicId}',
  });

  Widget sourceLink() => Link(
    uri: source,
    target: LinkTarget.blank,
    builder: (context, follow) => TextButton.icon(
      key: const ValueKey('taxon-photo-source'),
      onPressed: follow,
      icon: const Icon(Icons.open_in_new, size: 18),
      label: const Text('Scheda DoLichens · online'),
    ),
  );

  String get credit => widget.taxon.photo?.credit ?? '';

  void enlarge(Widget picture) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(widget.taxon.scientificName)),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(child: picture),
                ),
              ),
              if (credit.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    credit,
                    style: const TextStyle(
                      fontFamilyFallback: ['NotoSansArmenian'],
                    ),
                  ),
                ),
              sourceLink(),
            ],
          ),
        ),
      ),
    ),
  );

  String get label => 'Foto dimostrativa di ${widget.taxon.scientificName}';

  Widget missing(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Foto non disponibile senza connessione.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('taxon-photo-atlas'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => PhotoAtlasPage(atlas: atlas),
              ),
            ),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Scarica l’atlante fotografico'),
          ),
        ],
      ),
    ),
  );

  Widget frame(Widget picture, Widget enlarged) => Semantics(
    button: true,
    label: 'Ingrandisci foto di ${widget.taxon.scientificName}',
    child: InkWell(
      key: const ValueKey('taxon-photo-enlarge'),
      onTap: () => enlarge(enlarged),
      child: SizedBox(width: double.infinity, height: 260, child: picture),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final photo = widget.taxon.photo;
    if (widget.taxon.italicId == null) return const SizedBox.shrink();
    return Card(
      key: const ValueKey('taxon-photo-card'),
      margin: const EdgeInsets.symmetric(vertical: 12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (photo == null)
              const Text('Nessuna foto in ITALIC per questa scheda.')
            else
              FutureBuilder<Uint8List?>(
                future: localPhoto(),
                builder: (context, local) {
                  if (local.connectionState != ConnectionState.done) {
                    return const SizedBox(height: 260);
                  }
                  if (local.data case final bytes?) {
                    Widget image() => Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      semanticLabel: label,
                      errorBuilder: (_, _, _) => const Center(
                        child: Text('Immagine offline non disponibile.'),
                      ),
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        frame(image(), image()),
                        const SizedBox(height: 8),
                        const Text('Foto offline · tocca per ingrandire'),
                      ],
                    );
                  }
                  Widget online() => Image.network(
                    photo.url.toString(),
                    fit: BoxFit.contain,
                    semanticLabel: label,
                    loadingBuilder: (c, child, progress) => progress == null
                        ? child
                        : const Center(child: CircularProgressIndicator()),
                    errorBuilder: (c, _, _) => missing(c),
                  );
                  return frame(online(), online());
                },
              ),
            if (credit.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                credit,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFamilyFallback: const ['NotoSansArmenian'],
                ),
              ),
            ],
            sourceLink(),
          ],
        ),
      ),
    );
  }
}
