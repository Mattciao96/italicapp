import 'package:flutter/material.dart';
import '../services/photo_atlas.dart';

class PhotoAtlasPage extends StatefulWidget {
  const PhotoAtlasPage({super.key, this.atlas});

  final PhotoAtlas? atlas;

  @override
  State<PhotoAtlasPage> createState() => _PhotoAtlasPageState();
}

class _PhotoAtlasPageState extends State<PhotoAtlasPage> {
  late final atlas = widget.atlas ?? PhotoAtlas.shared;
  String? loadError;

  static String mb(int bytes) =>
      (bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      await atlas.initialize();
      // size of the download, or a newer edition of the photos
      if (atlas.pack == null) await atlas.check();
    } catch (_) {
      if (mounted) {
        setState(() => loadError = 'Archivio fotografico non disponibile.');
      }
    }
  }

  Future<void> remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rimuovere l’atlante?'),
        content: const Text(
          'Verranno rimosse solo le immagini di riferimento scaricate. Le foto del diario resteranno disponibili. Con una connessione le schede mostrano comunque le foto online.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rimuovi'),
          ),
        ],
      ),
    );
    if (confirmed == true) await atlas.remove();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Atlante fotografico')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListenableBuilder(
          listenable: atlas,
          builder: (context, _) {
            final pack = atlas.pack;
            final installed = atlas.installed;
            final downloadBytes = pack?.bytes ?? 0;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.photo_library_outlined, size: 52),
                const SizedBox(height: 20),
                Text(
                  'Foto nelle schede delle specie',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Scarica le immagini di riferimento di ITALIC per confrontarle con il tuo campione anche senza rete. Puoi usare l’app mentre il download è in corso; meglio con Wi-Fi.',
                ),
                const SizedBox(height: 18),
                if (loadError != null) ...[
                  Text(
                    loadError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => loadError = null);
                      load();
                    },
                    child: const Text('Riprova'),
                  ),
                ],
                if (installed != null)
                  ListTile(
                    key: const ValueKey('atlas-ready'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.offline_pin_outlined),
                    title: const Text('Atlante pronto per l’uso offline'),
                    subtitle: Text(
                      '${installed.count} immagini · ${mb(installed.bytes)} MB · ${installed.version}',
                    ),
                  )
                else if (pack != null)
                  Text('${pack.count} immagini · ${mb(pack.bytes)} MB'),
                if (atlas.updateAvailable)
                  Text(
                    'Nuova edizione delle foto: ${atlas.release!.version} · ${mb(downloadBytes)} MB',
                  ),
                if (installed != null &&
                    atlas.release != null &&
                    !atlas.updateAvailable &&
                    !atlas.checking)
                  const Text('Le foto sono aggiornate all’ultima edizione.'),
                if (atlas.checking) const LinearProgressIndicator(),
                if (atlas.downloading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: downloadBytes > 0
                        ? atlas.transferred / downloadBytes
                        : null,
                  ),
                  const SizedBox(height: 6),
                  Text('${mb(atlas.transferred)} di ${mb(downloadBytes)} MB'),
                ],
                if (atlas.error case final message?)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                if (atlas.downloading)
                  OutlinedButton.icon(
                    key: const ValueKey('atlas-stop'),
                    onPressed: atlas.pause,
                    icon: const Icon(Icons.stop),
                    label: const Text('Interrompi'),
                  )
                else if (installed == null || atlas.updateAvailable)
                  FilledButton.icon(
                    key: const ValueKey('atlas-download'),
                    onPressed: atlas.removing || atlas.checking
                        ? null
                        : atlas.download,
                    icon: const Icon(Icons.download),
                    label: Text(
                      installed == null
                          ? 'Scarica per l’uso offline'
                          : 'Aggiorna le foto',
                    ),
                  )
                else
                  OutlinedButton.icon(
                    key: const ValueKey('atlas-check'),
                    onPressed: atlas.checking ? null : atlas.check,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Controlla nuove foto'),
                  ),
                if (installed != null && !atlas.downloading)
                  TextButton(
                    key: const ValueKey('atlas-remove'),
                    onPressed: atlas.removing ? null : remove,
                    child: Text(
                      atlas.removing
                          ? 'Rimozione in corso…'
                          : 'Rimuovi immagini scaricate',
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
