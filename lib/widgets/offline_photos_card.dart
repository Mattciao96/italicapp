import 'package:flutter/material.dart';
import '../data/photo_store.dart';
import '../services/data_updates.dart';

/// Settings: download the photos of all taxa for use in the field without a network.
class OfflinePhotosCard extends StatefulWidget {
  const OfflinePhotosCard({super.key, this.updates});
  final DataUpdates? updates;
  @override
  State<OfflinePhotosCard> createState() => _OfflinePhotosCardState();
}

class _OfflinePhotosCardState extends State<OfflinePhotosCard> {
  late final updates = widget.updates ?? DataUpdates();
  PhotoPackInfo? installed;
  String? message;
  bool busy = false, loaded = false;
  double? progress;

  @override
  void initState() {
    super.initState();
    PhotoStore.info().then((info) {
      if (mounted) {
        setState(() {
          installed = info;
          loaded = true;
        });
      }
    });
  }

  @override
  void dispose() {
    if (widget.updates == null) updates.close();
    super.dispose();
  }

  static String mb(int bytes) => (bytes / 1024 / 1024).toStringAsFixed(0);

  Future<void> download() async {
    setState(() {
      busy = true;
      message = null;
      progress = null;
    });
    try {
      final release = await updates.check();
      final pack = release?.photos;
      if (release == null || pack == null) {
        message = 'ITALIC non ha ancora pubblicato le foto per l’app.';
      } else if (installed != null && installed!.revision >= release.revision) {
        message = 'Le foto offline sono già aggiornate.';
      } else {
        if (mounted) {
          setState(
            () => message =
                'Download di ${pack.count} foto · ${mb(pack.bytes)} MB…',
          );
        }
        installed = await updates.installPhotos(
          release,
          progress: (p) {
            if (mounted) setState(() => progress = p);
          },
        );
        message = 'Foto disponibili senza connessione.';
      }
    } catch (_) {
      message =
          'Download delle foto non completato. Le foto precedenti restano disponibili. Controlla la connessione e riprova.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  Future<void> delete() async {
    await PhotoStore.clear();
    if (mounted) {
      setState(() {
        installed = null;
        message =
            'Foto offline eliminate. Le schede mostrano le foto con una connessione.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Foto offline', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            installed == null
                ? 'Le foto delle schede ITALIC si vedono con una connessione. Scaricale per averle anche sul campo, senza rete (circa 50 MB, meglio con Wi-Fi).'
                : '${installed!.count} foto sul dispositivo · ${installed!.version} · ${mb(installed!.bytes)} MB.',
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(message!),
            ),
          if (busy) LinearProgressIndicator(value: progress),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const ValueKey('download-photos'),
                onPressed: busy || !loaded ? null : download,
                icon: const Icon(Icons.download_for_offline_outlined),
                label: Text(
                  installed == null ? 'Scarica foto' : 'Aggiorna foto',
                ),
              ),
              if (installed != null)
                TextButton(
                  key: const ValueKey('delete-photos'),
                  onPressed: busy ? null : delete,
                  child: const Text('Elimina foto'),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
