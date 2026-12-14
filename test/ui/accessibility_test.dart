import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'ui_test_helpers.dart';

void main() {
  group('Objetivos táctiles y etiquetas', () {
    testWidgets('PC', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRemi(tester, onLock: () {});
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('Celular', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRemi(tester, size: phoneSize, onLock: () {});
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('Editor', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpRemi(tester, size: phoneSize);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('Texto escalado a 1,3x sin romperse', () {
    for (final (name, size) in [('PC', desktopSize), ('PC justa', const Size(1000, 700)), ('Celular', phoneSize), ('Celular chico', const Size(360, 740))]) {
      testWidgets(name, (tester) async {
        await pumpRemi(tester, size: size, textScale: 1.3, onLock: () {});
        expect(tester.takeException(), isNull);
        if (size.width < 1000) {
          for (final tab in ['Calendario', 'Dinero', 'Ajustes']) {
            await tester.tap(find.bySemanticsLabel(tab).last);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: tab);
          }
        } else {
          await tester.tap(find.bySemanticsLabel(RegExp(r'^Deudas: ')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('Editor a 1,3x', (tester) async {
      await pumpRemi(tester, size: const Size(360, 740), textScale: 1.3);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Factura'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
