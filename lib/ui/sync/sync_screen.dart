// "Sincronización y respaldo" en la PC: un cuadro (como Personas) con las dos
// secciones. En el celular las mismas secciones van dentro de Ajustes.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'backup_section.dart';
import 'sync_section.dart';

Future<void> openSyncSettings(BuildContext context) {
  final c = RemiScope.read(context);
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
        child: RemiScope(controller: c, child: const SyncSettingsPanel()),
      ),
    ),
  );
}

class SyncSettingsPanel extends StatelessWidget {
  const SyncSettingsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Material(
      color: RemiColors.panel,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: SectionTitle('Sincronización y respaldo', style: t.headlineSmall)),
                IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const RemiIcon(RemiGlyph.close),
                ),
              ],
            ),
            const SyncSection(),
            const BackupSection(),
          ],
        ),
      ),
    );
  }
}
