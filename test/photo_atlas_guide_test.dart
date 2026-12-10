import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';
import 'package:italicapp/pages/welcome_guide_page.dart';
import 'package:italicapp/services/photo_atlas.dart';

void main() {
  testWidgets(
    'Guide demonstrations react to input and retain their state when going back',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: InteractiveWelcomeGuidePage(onFinish: () {})),
      );
      Future<void> tapText(String text) async {
        final target = find.text(text);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tapText('Più tardi');
      expect(
        find.textContaining('Ritrovi il download in Impostazioni'),
        findsOneWidget,
      );
      expect(find.text('Apri l’atlante fotografico'), findsNothing);
      await tapText('Continua');
      await tester.tap(find.byKey(const ValueKey('welcome-key-1')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Cerca il genere già riconosciuto'),
        findsOneWidget,
      );
      await tapText('Continua');
      await tapText('Plot');
      await tapText('Physcia aipolia');
      await tapText('Peltigera canina');
      expect(
        find.textContaining('2 specie nella lista di esempio'),
        findsOneWidget,
      );
      await tapText('Continua');
      await tester.tap(find.byKey(const ValueKey('welcome-marker-2')));
      await tester.pumpAndSettle();
      expect(find.text('Specie da determinare'), findsOneWidget);
      await tapText('Continua');
      await tapText('Includi la posizione');
      final preview = find.byKey(const ValueKey('welcome-share-preview'));
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(find.text('Anteprima di esempio'), findsOneWidget);
      expect(find.text('Posizione inclusa nell’esempio'), findsOneWidget);
      await tapText('Ho capito');
      await tester.tap(find.byTooltip('Indietro'));
      await tester.pumpAndSettle();
      expect(find.text('Specie da determinare'), findsOneWidget);
      await tester.tap(find.byTooltip('Indietro'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('2 specie nella lista di esempio'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Guide swipes and works on a small phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.7)),
          child: child!,
        ),
        home: InteractiveWelcomeGuidePage(onFinish: () {}),
      ),
    );
    await tester.pumpAndSettle();
    await tester.fling(
      find.byKey(const ValueKey('welcome-pages')),
      const Offset(-300, 0),
      800,
    );
    await tester.pumpAndSettle();
    expect(find.text('2 di 5'), findsOneWidget);
    for (var i = 2; i < 5; i++) {
      await tester.tap(find.text('Continua'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Apri il diario'), findsOneWidget);
  });

  testWidgets('The first run video guide is remembered when dismissed', (
    tester,
  ) async {
    final atlas = PhotoAtlas(factory: newIdbFactoryMemory());
    const diary = Scaffold(body: Text('Diario di prova'));
    await tester.pumpWidget(
      MaterialApp(
        home: FirstRunGuide(atlas: atlas, child: diary),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guida rapida'), findsOneWidget);
    await tester.tap(find.text('Apri il diario'));
    await tester.pumpAndSettle();
    expect(find.text('Diario di prova'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: FirstRunGuide(atlas: atlas, child: diary),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guida rapida'), findsNothing);
    expect(find.text('Diario di prova'), findsOneWidget);
  });
}
