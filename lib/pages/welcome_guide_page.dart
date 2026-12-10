import 'package:flutter/material.dart';
import '../services/photo_atlas.dart';
import '../theme/app_theme.dart';
import 'photo_atlas_page.dart';
import '../widgets/welcome_video.dart';

/// The bundled guide plays without a connection; exercises remain an accessible fallback.
class WelcomeGuidePage extends StatelessWidget {
  const WelcomeGuidePage({super.key, required this.onFinish, this.atlas});
  final VoidCallback onFinish;
  final PhotoAtlas? atlas;

  @override
  Widget build(BuildContext context) => WelcomeVideo(
    onFinish: onFinish,
    onAtlas: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => PhotoAtlasPage(atlas: atlas)),
    ),
    onTextGuide: () => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => InteractiveWelcomeGuidePage(
          atlas: atlas,
          onFinish: () => Navigator.pop(context),
        ),
      ),
    ),
  );
}

class InteractiveWelcomeGuidePage extends StatefulWidget {
  const InteractiveWelcomeGuidePage({
    super.key,
    required this.onFinish,
    this.atlas,
  });

  final VoidCallback onFinish;
  final PhotoAtlas? atlas;

  @override
  State<InteractiveWelcomeGuidePage> createState() => _WelcomeGuidePageState();
}

class _WelcomeGuidePageState extends State<InteractiveWelcomeGuidePage> {
  final controller = PageController();
  int index = 0;
  static const cards = [
    (
      title: 'Porta le foto sul campo',
      detail: 'Scegli quando scaricare le immagini da usare senza connessione.',
      icon: Icons.photo_library_outlined,
    ),
    (
      title: 'Identifica con le chiavi',
      detail:
          'Tocca un percorso per capire quando usarlo. Li trovi tutti in ITALIC.',
      icon: Icons.account_tree_outlined,
    ),
    (
      title: 'Dal diario al plot',
      detail: 'Prova a costruire un ritrovamento o una lista di specie.',
      icon: Icons.auto_stories_outlined,
    ),
    (
      title: 'Ritrova i campioni sulla mappa',
      detail: 'Tocca un segnalino per vedere il ritrovamento associato.',
      icon: Icons.map_outlined,
    ),
    (
      title: 'Condividi con iNaturalist',
      detail: 'Scegli i dati e controlla l’anteprima prima della condivisione.',
      icon: Icons.ios_share,
    ),
  ];

  void go(int page) {
    controller.animateToPage(
      page,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      title: const Text('Guida rapida'),
      actions: [
        TextButton(onPressed: widget.onFinish, child: const Text('Salta')),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  key: const ValueKey('welcome-pages'),
                  controller: controller,
                  onPageChanged: (value) => setState(() => index = value),
                  itemCount: cards.length,
                  itemBuilder: (_, page) {
                    final card = cards[page];
                    return ListView(
                      key: PageStorageKey('welcome-step-$page'),
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: AppTheme.forest,
                            borderRadius: BorderRadius.circular(26),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                card.icon,
                                size: 30,
                                color: const Color(0xFFD8E9BB),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                card.title,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                card.detail,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _GuideExercise(
                          key: ValueKey('welcome-exercise-$page'),
                          page: page,
                          atlas: widget.atlas,
                        ),
                      ],
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                child: Column(
                  children: [
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (var i = 0; i < cards.length; i++)
                          Semantics(
                            label: 'Scheda ${i + 1} di ${cards.length}',
                            selected: i == index,
                            button: true,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => go(i),
                              child: SizedBox(
                                width: 30,
                                height: 44,
                                child: Center(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: i == index ? 20 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      color: i == index
                                          ? AppTheme.forest
                                          : AppTheme.sage,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        Text(
                          '${index + 1} di ${cards.length}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        if (index > 0) ...[
                          IconButton.outlined(
                            tooltip: 'Indietro',
                            onPressed: () => go(index - 1),
                            icon: const Icon(Icons.arrow_back),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: FilledButton(
                            onPressed: index == cards.length - 1
                                ? widget.onFinish
                                : () => go(index + 1),
                            child: Text(
                              index == cards.length - 1
                                  ? 'Apri il diario'
                                  : 'Continua',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GuideExercise extends StatefulWidget {
  const _GuideExercise({super.key, required this.page, this.atlas});
  final int page;
  final PhotoAtlas? atlas;

  @override
  State<_GuideExercise> createState() => _GuideExerciseState();
}

class _GuideExerciseState extends State<_GuideExercise>
    with AutomaticKeepAliveClientMixin {
  bool downloadLater = false, plot = false, includePosition = false;
  int? selectedKey, selectedMarker;
  final selectedFields = <String>{};
  final selectedSpecies = <String>{};

  static const species = [
    'Physcia aipolia',
    'Xanthoria parietina',
    'Peltigera canina',
  ];
  static const keyOptions = [
    (
      Icons.tune,
      'Chiavi di determinazione',
      'Ho un campione da identificare',
      'È il punto di partenza se non conosci il genere. Scegli i caratteri che riconosci, poi segui i bivi.',
    ),
    (
      Icons.menu_book_outlined,
      'Chiavi per genere',
      'Conosco già il genere',
      'Cerca il genere già riconosciuto e apri la chiave originale corrispondente.',
    ),
    (
      Icons.landscape_outlined,
      'Flore locali',
      'Sto studiando un’area',
      'Scegli la flora che copre la tua area di studio e confronta i caratteri del campione.',
    ),
    (
      Icons.public_outlined,
      'Chiavi dei licheni d’Italia',
      'Cerco la serie originale',
      'Esplora le 149 chiavi pubblicate da ITALIC, organizzate per gruppi di licheni.',
    ),
  ];

  @override
  bool get wantKeepAlive => true;

  Widget panel(Widget child) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(padding: const EdgeInsets.all(16), child: child),
  );

  Widget feedback(String text) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFE7EEDC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(text, style: const TextStyle(height: 1.4)),
    ),
  );

  void toggle(Set<String> values, String value, bool selected) => setState(() {
    if (selected) {
      values.add(value);
    } else {
      values.remove(value);
    }
  });

  Widget photos() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Come vuoi iniziare?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Scarico le foto'),
                  selected: !downloadLater,
                  onSelected: (_) => setState(() => downloadLater = false),
                ),
                ChoiceChip(
                  label: const Text('Più tardi'),
                  selected: downloadLater,
                  onSelected: (_) => setState(() => downloadLater = true),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (downloadLater)
              const Text(
                'Puoi già usare chiavi e diario. Ritrovi il download in Impostazioni → Atlante fotografico offline.',
              )
            else
              const Text(
                '3.414 foto · circa 50 MB\nScaricale con il Wi-Fi prima di uscire sul campo.',
              ),
          ],
        ),
      ),
      if (!downloadLater)
        FilledButton.icon(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => PhotoAtlasPage(atlas: widget.atlas),
            ),
          ),
          icon: const Icon(Icons.download_outlined),
          label: const Text('Apri l’atlante fotografico'),
        ),
      const SizedBox(height: 12),
      feedback(
        downloadLater
            ? 'Potrai scaricare le immagini quando avrai una connessione.'
            : 'Il download è reale e puoi metterlo in pausa. Dopo averlo avviato, torna qui per continuare la guida.',
      ),
    ],
  );

  Widget keys() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, option) in keyOptions.indexed)
        Card(
          color: selectedKey == i ? const Color(0xFFE7EEDC) : null,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            key: ValueKey('welcome-key-$i'),
            leading: Icon(option.$1, color: AppTheme.forest),
            title: Text(
              option.$2,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(option.$3),
            trailing: Icon(
              selectedKey == i ? Icons.check_circle : Icons.chevron_right,
              color: AppTheme.forest,
            ),
            onTap: () => setState(() => selectedKey = i),
          ),
        ),
      if (selectedKey case final selected?) ...[
        const SizedBox(height: 4),
        feedback(keyOptions[selected].$4),
      ],
    ],
  );

  Widget diary() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Esempio guidato',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (mode, icon, label) in const [
            (false, Icons.add_a_photo_outlined, 'Osservazione'),
            (true, Icons.grid_on, 'Plot'),
          ])
            ChoiceChip(
              showCheckmark: false,
              avatar: Icon(icon, size: 18),
              label: Text(label),
              selected: plot == mode,
              onSelected: (_) => setState(() => plot = mode),
            ),
        ],
      ),
      const SizedBox(height: 14),
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              plot
                  ? 'Aggiungi specie al plot di esempio'
                  : 'Tocca ciò che vuoi aggiungere',
            ),
            const SizedBox(height: 12),
            if (plot)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in species)
                    FilterChip(
                      label: Text(
                        name,
                        style: const TextStyle(fontStyle: FontStyle.italic),
                      ),
                      selected: selectedSpecies.contains(name),
                      onSelected: (value) =>
                          toggle(selectedSpecies, name, value),
                    ),
                ],
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (icon, name) in const [
                    (Icons.photo_camera_outlined, 'Foto'),
                    (Icons.location_on_outlined, 'Posizione'),
                    (Icons.eco_outlined, 'Specie'),
                  ])
                    FilterChip(
                      avatar: Icon(icon, size: 18),
                      label: Text(name),
                      selected: selectedFields.contains(name),
                      onSelected: (value) =>
                          toggle(selectedFields, name, value),
                    ),
                ],
              ),
          ],
        ),
      ),
      feedback(
        plot
            ? '${selectedSpecies.length} specie nella lista di esempio. Nel tuo plot puoi associare anche foto, data e note.'
            : selectedFields.isEmpty
            ? 'Un ritrovamento raccoglie foto, posizione e note. Puoi scegliere il nome oppure usare una chiave.'
            : 'Hai aggiunto ${selectedFields.join(', ').toLowerCase()} all’esempio. Nel diario potrai completare il ritrovamento anche in seguito.',
      ),
    ],
  );

  Widget map() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: 215,
          child: Stack(
            children: [
              const Positioned.fill(
                child: CustomPaint(painter: _GuideMapPainter()),
              ),
              const Positioned(
                top: 12,
                left: 12,
                child: Text(
                  'Mappa di esempio',
                  style: TextStyle(
                    color: AppTheme.forest,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final (i, alignment) in const [
                Alignment(-.65, .25),
                Alignment(.02, -.3),
                Alignment(.68, .5),
              ].indexed)
                Align(
                  alignment: alignment,
                  child: IconButton.filled(
                    key: ValueKey('welcome-marker-$i'),
                    tooltip: 'Apri ritrovamento ${i + 1}',
                    style: IconButton.styleFrom(
                      backgroundColor: i == 2
                          ? const Color(0xFFA32938)
                          : AppTheme.forest,
                      side: selectedMarker == i
                          ? const BorderSide(color: Colors.white, width: 3)
                          : null,
                    ),
                    onPressed: () => setState(() => selectedMarker = i),
                    icon: const Icon(Icons.location_on, size: 28),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (selectedMarker case final selected?)
        panel(
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              selected == 2 ? Icons.help_outline : Icons.eco_outlined,
            ),
            title: Text(
              selected == 2 ? 'Specie da determinare' : species[selected],
            ),
            subtitle: Text(
              selected == 2
                  ? 'Esempio · foto da identificare'
                  : 'Esempio · specie identificata',
            ),
            trailing: IconButton(
              tooltip: 'Chiudi dettaglio',
              onPressed: () => setState(() => selectedMarker = null),
              icon: const Icon(Icons.close),
            ),
          ),
        )
      else
        feedback(
          'Tocca un punto verde o rosso. Nella mappa reale i segnalini aprono i tuoi ritrovamenti.',
        ),
      const SizedBox(height: 4),
      const Text(
        'La mappa reale e la ricerca delle località richiedono internet.',
      ),
    ],
  );

  void sharePreview() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Anteprima di esempio',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const CloseButton(),
            ],
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.eco_outlined),
            title: Text('Physcia aipolia'),
            subtitle: Text('Foto del campione · data del ritrovamento'),
          ),
          Text(
            includePosition
                ? 'Posizione inclusa nell’esempio'
                : 'Posizione esclusa dall’esempio',
          ),
          const SizedBox(height: 16),
          const Text(
            'Quando condividi un ritrovamento reale, controlla il nome, la data e le coordinate in iNaturalist prima di pubblicarlo.',
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ho capito'),
          ),
        ],
      ),
    ),
  );

  Widget sharing() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ritrovamento di esempio',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.photo_outlined, color: AppTheme.forest),
              title: Text(
                'Physcia aipolia',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
              subtitle: Text('Foto e data del campione'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Includi la posizione'),
              value: includePosition,
              onChanged: (value) => setState(() => includePosition = value),
            ),
          ],
        ),
      ),
      FilledButton.icon(
        key: const ValueKey('welcome-share-preview'),
        onPressed: sharePreview,
        icon: const Icon(Icons.visibility_outlined),
        label: const Text('Prova l’anteprima'),
      ),
      const SizedBox(height: 12),
      const Text(
        'Per i tuoi ritrovamenti apri Impostazioni → Condividi risultati → iNaturalist. Verifica sempre i dati prima della pubblicazione.',
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return switch (widget.page) {
      0 => photos(),
      1 => keys(),
      2 => diary(),
      3 => map(),
      _ => sharing(),
    };
  }
}

class _GuideMapPainter extends CustomPainter {
  const _GuideMapPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFDEE8D6),
    );
    canvas.drawOval(
      Rect.fromLTWH(-30, 60, size.width * .7, 180),
      Paint()..color = const Color(0xFFB5CEA6),
    );
    canvas.drawOval(
      Rect.fromLTWH(size.width * .6, -40, size.width * .6, 170),
      Paint()..color = const Color(0xFFC9DCBE),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-20, size.height * .8)
        ..cubicTo(
          size.width * .3,
          size.height * .3,
          size.width * .6,
          size.height,
          size.width + 20,
          size.height * .1,
        ),
      Paint()
        ..color = const Color(0xFFF9F8EE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width * .4, -10)
        ..quadraticBezierTo(
          size.width * .1,
          size.height * .6,
          size.width * .55,
          size.height + 10,
        ),
      Paint()
        ..color = const Color(0xFFA6C6D2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(_GuideMapPainter oldDelegate) => false;
}

class FirstRunGuide extends StatefulWidget {
  const FirstRunGuide({super.key, required this.child, this.atlas});
  final Widget child;
  final PhotoAtlas? atlas;

  @override
  State<FirstRunGuide> createState() => _FirstRunGuideState();
}

class _FirstRunGuideState extends State<FirstRunGuide> {
  late final atlas = widget.atlas ?? PhotoAtlas.shared;
  late final seen = atlas.guideSeen();
  bool finished = false;

  Future<void> finish() async {
    try {
      await atlas.markGuideSeen();
    } catch (_) {
      // A storage failure should not keep the guide open.
    } finally {
      if (mounted) setState(() => finished = true);
    }
  }

  @override
  Widget build(BuildContext context) => finished
      ? widget.child
      : FutureBuilder<bool>(
          future: seen,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError || snapshot.data == true) return widget.child;
            return WelcomeGuidePage(atlas: atlas, onFinish: finish);
          },
        );
}
