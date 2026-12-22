// Atiende lo que piden el widget (+) y el aviso del domingo, cuando ya hay datos.
import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import 'home_request.dart';
import 'quick/quick_actions.dart';
import 'remi_controller.dart';
import 'review/review_screen.dart';

/// Se llama en cada `build` de las pantallas principales; [context] es el de
/// esa pantalla. Abre encima de lo que haya, sin cerrar nada.
void handleHomeRequest(
  BuildContext context,
  RemiController c, {
  required void Function(BuildContext, Reminder) onOpen,
  ValueChanged<Reminder>? onSaved,
}) {
  if (c.pendingRequest == null || !c.loaded) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted || c.isDisposed) return;
    // Se toma aquí: si hubo dos `build` antes, el segundo no encuentra nada.
    switch (c.takeHomeRequest()) {
      case HomeRequest.nuevo:
        showQuickEntry(context, onSaved: onSaved);
      case HomeRequest.revision:
        openReview(context, onOpen);
      case null:
        break;
    }
  });
}
