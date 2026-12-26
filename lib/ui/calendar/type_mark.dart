// Marca del calendario: cada tipo tiene color Y forma propios, para que se
// distingan también sin ver los colores (y la leyenda los nombra).
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';

Color typeColor(ReminderType t) => switch (t) {
  ReminderType.fecha => RemiColors.typeFecha,
  ReminderType.meDeben => RemiColors.typeMeDeben,
  ReminderType.debo => RemiColors.typeDebo,
  ReminderType.factura => RemiColors.typeFactura,
  ReminderType.tarea => RemiColors.typeTarea,
  ReminderType.medicina => RemiColors.typeMedicina,
  ReminderType.documento => RemiColors.typeDocumento,
  ReminderType.prestado => RemiColors.typePrestado,
};

class TypeMark extends StatelessWidget {
  const TypeMark(this.type, {super.key, this.size = 8});

  final ReminderType type;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(dimension: size, child: CustomPaint(painter: _MarkPainter(type))),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.type);

  final ReminderType type;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = typeColor(type);
    final stroke = Paint()
      ..color = typeColor(type)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.24;
    Path poly(List<(double, double)> points) =>
        Path()..addPolygon([for (final (x, y) in points) Offset(x * w, y * h)], true);
    switch (type) {
      case ReminderType.fecha:
        canvas.drawCircle(Offset(w / 2, h / 2), w / 2, fill);
      case ReminderType.meDeben:
        canvas.drawPath(poly([(0.5, 0), (1, 1), (0, 1)]), fill);
      case ReminderType.debo:
        canvas.drawPath(poly([(0, 0), (1, 0), (0.5, 1)]), fill);
      case ReminderType.factura:
        canvas.drawRect(Offset.zero & size, fill);
      case ReminderType.tarea:
        canvas.drawCircle(Offset(w / 2, h / 2), w * 0.38, stroke);
      case ReminderType.medicina:
        canvas.drawRect(Rect.fromLTWH(w * 0.33, 0, w * 0.34, h), fill);
        canvas.drawRect(Rect.fromLTWH(0, h * 0.33, w, h * 0.34), fill);
      case ReminderType.documento:
        canvas.drawPath(poly([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)]), fill);
      case ReminderType.prestado:
        canvas.drawRect(Rect.fromLTWH(w * 0.12, h * 0.12, w * 0.76, h * 0.76), stroke);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.type != type;
}
