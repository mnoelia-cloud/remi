/// Argumentos con los que se abrió Remi en la PC.
///
/// - `--resumen`: lo abrió la tarea programada de las 00:00.
/// - `--oculto`: lo abrió el inicio de Windows; arranca en la bandeja.
/// - `-ToastActivated` / `-Embedding`: lo abrió Windows al tocar una
///   notificación con Remi cerrado.
class LaunchArgs {
  const LaunchArgs({
    this.summary = false,
    this.hidden = false,
    this.fromNotification = false,
  });

  factory LaunchArgs.parse(List<String> args) {
    final lower = {for (final a in args) a.trim().toLowerCase()};
    return LaunchArgs(
      summary: lower.contains(summaryFlag),
      hidden: lower.contains(hiddenFlag),
      fromNotification:
          lower.contains(toastFlag.toLowerCase()) || lower.contains(embeddingFlag.toLowerCase()),
    );
  }

  static const String summaryFlag = '--resumen';
  static const String hiddenFlag = '--oculto';
  static const String toastFlag = '-ToastActivated';
  static const String embeddingFlag = '-Embedding';

  final bool summary;
  final bool hidden;
  final bool fromNotification;

  /// La ventana arranca escondida (el runner de Windows decide lo mismo en C++).
  bool get startHidden => summary || hidden || fromNotification;

  @override
  String toString() =>
      'LaunchArgs(summary: $summary, hidden: $hidden, fromNotification: $fromNotification)';
}
