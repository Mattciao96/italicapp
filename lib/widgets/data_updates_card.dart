import 'package:flutter/material.dart';
import '../data/scientific_data.dart';
import '../services/data_updates.dart';

class DataUpdatesCard extends StatefulWidget {
  const DataUpdatesCard({super.key, this.updates, this.compact = false});
  final DataUpdates? updates;
  final bool compact;
  @override
  State<DataUpdatesCard> createState() => _DataUpdatesCardState();
}

class _DataUpdatesCardState extends State<DataUpdatesCard> {
  late final updates = widget.updates ?? DataUpdates();
  DataRelease? release;
  String? message;
  bool busy = false;
  double? progress;
  @override
  void dispose() {
    if (widget.updates == null) updates.close();
    super.dispose();
  }

  Future<void> run(bool install) async {
    setState(() {
      busy = true;
      message = null;
      progress = null;
    });
    try {
      if (install) {
        await updates.install(
          release!,
          progress: (p) {
            if (mounted) setState(() => progress = p);
          },
        );
        if (mounted) {
          setState(() {
            release = null;
            message =
                'Dati aggiornati e disponibili offline. Diario, revisioni e percorsi salvati sono conservati.';
          });
        }
      } else {
        final value = await updates.check();
        if (mounted) {
          setState(() {
            release = value;
            message = value == null
                ? 'ITALIC non ha ancora pubblicato pacchetti per l’app. La copia inclusa resta disponibile offline.'
                : value.revision <= ScientificData.currentRevision
                ? 'Hai già questa edizione dei dati.'
                : 'Nuovi dati disponibili: ${value.version} · ${(value.bytes / 1024 / 1024).toStringAsFixed(1)} MB.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => message =
              'Aggiornamento non completato. I dati precedenti restano attivi. Controlla la connessione e riprova.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('check-data-updates'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
            foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
          ),
          onPressed: busy ? null : () => run(false),
          icon: const Icon(Icons.system_update_alt),
          label: Text(busy ? 'Attendi…' : 'Controlla aggiornamenti'),
        ),
        if (busy) LinearProgressIndicator(value: progress),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              message!,
              key: const ValueKey('data-update-result'),
              semanticsLabel: message,
            ),
          ),
        if (release != null &&
            release!.revision > ScientificData.currentRevision &&
            release!.supported)
          FilledButton(
            onPressed: busy ? null : () => run(true),
            child: const Text('Scarica dati offline'),
          ),
        if (release != null && !release!.supported)
          const Text(
            'Prima di installare questi dati occorre aggiornare l’app.',
          ),
      ],
    );
    if (widget.compact) return actions;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Aggiornamenti ITALIC',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(ScientificData.currentVersion),
            const Text(
              'ITALIC pubblica circa due volte l’anno un pacchetto con checklist, ecologia, caratteri e chiavi (circa 6 MB). Il controllo usa internet; i dati installati funzionano anche offline.',
            ),
            const SizedBox(height: 12),
            actions,
          ],
        ),
      ),
    );
  }
}
