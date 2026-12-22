// Plan de pagos desde una foto (solo Android): cámara o galería, lectura, tabla
// para revisar y crear las cuotas, con "Deshacer".
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import '../widgets/common.dart';
import 'photo_reader.dart';
import 'plan_review_screen.dart';

/// En la PC no aparece.
bool planAvailable(RemiController c) =>
    defaultTargetPlatform == TargetPlatform.android && c.hasMoney && c.photos != null;

Future<void> startPaymentPlan(BuildContext context) async {
  final c = RemiScope.read(context);
  final reader = c.photos;
  if (reader == null) return;
  final navigator = Navigator.of(context);
  final m = ScaffoldMessenger.of(context);
  await reader.discardLost();
  if (c.isDisposed || !context.mounted) return;
  final source = await showModalBottomSheet<PhotoSource>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const SafeArea(child: _SourceSheet()),
  );
  if (source == null || c.isDisposed) return;

  PickedPhoto? photo;
  try {
    // Solo el selector: la cámara y la galería mandan Remi a segundo plano.
    photo = await c.unlocked(() => reader.pick(source));
  } on PhotoReadException catch (e) {
    if (!remiGone(c, m)) showRemiSnack(m, e.message);
    return;
  } catch (_) {
    if (!remiGone(c, m)) showRemiSnack(m, 'No se pudo abrir la foto.');
    return;
  }
  if (photo == null) return;
  // Se bloqueó mientras tanto: la foto se borra igual.
  if (c.isDisposed || !navigator.mounted) {
    await reader.discard(photo);
    return;
  }

  final picked = photo;
  final created = await navigator.push<List<Reminder>>(
    MaterialPageRoute(
      builder: (_) => RemiScope(controller: c, child: PlanReviewScreen(photo: picked)),
    ),
  );
  if (created == null || created.isEmpty || remiGone(c, m)) return;
  showRemiSnack(
    m,
    created.length == 1 ? 'Se creó 1 cuota' : 'Se crearon ${created.length} cuotas',
    onUndo: () => remiGuard(c, m, _deleteAll(c, created)),
  );
}

Future<void> _deleteAll(RemiController c, List<Reminder> reminders) async {
  for (final r in reminders) {
    await c.delete(r);
  }
}

class _SourceSheet extends StatelessWidget {
  const _SourceSheet();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget option(PhotoSource source, RemiGlyph glyph, String label) => ListTile(
      minTileHeight: 56,
      leading: RemiIcon(glyph, size: 22, color: RemiColors.muted),
      title: Text(label, style: t.titleMedium),
      onTap: () => Navigator.of(context).pop(source),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: SectionTitle('Plan de pagos', style: t.headlineSmall),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Foto de la tabla de cuotas, entera y con buena luz. Se lee en el teléfono y la foto no se guarda.',
              style: t.bodyMedium!.copyWith(color: RemiColors.muted),
            ),
          ),
          option(PhotoSource.camera, RemiGlyph.doc, 'Sacar una foto'),
          option(PhotoSource.gallery, RemiGlyph.note, 'Elegir de la galería'),
        ],
      ),
    );
  }
}
