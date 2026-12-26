// Ayudas compartidas de las pruebas de widgets de la UI.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/theme/remi_theme.dart';
import 'package:remi/ui/remi_home.dart';

import 'fake_repository.dart';

/// Sábado 12 de diciembre de 2026, 08:00 (el "hoy" de la maqueta).
final DateTime testNow = DateTime(2026, 12, 12, 8);

const Size desktopSize = Size(1400, 900);
const Size phoneSize = Size(412, 900);

/// Datos como los de la maqueta, vistos desde [testNow]:
/// 2 vencidos, 3 para hoy, 6 próximos y 2 hechos.
List<Reminder> sampleForTests() {
  Reminder r(
    String id,
    ReminderType type,
    String title,
    DateTime due, {
    String list = 'Personal',
    bool allDay = true,
    RepeatRule repeat = RepeatRule.none,
    int? amount,
    ReminderStatus status = ReminderStatus.activo,
    String notes = '',
    String? person,
    String currency = 'ARS',
  }) => Reminder(
    id: id,
    type: type,
    title: title,
    due: due,
    updatedAt: DateTime.utc(2026, 12, 1),
    listName: list,
    allDay: allDay,
    repeat: repeat,
    amountCents: amount,
    status: status,
    notes: notes,
    personId: person,
    currency: currency,
  );
  RepeatRule monthly(int day) => RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: day);
  return [
    r('tel', ReminderType.factura, 'Factura de teléfono', DateTime(2026, 12, 11),
        list: 'Dinero', amount: 2500, repeat: monthly(11)),
    r('carla', ReminderType.meDeben, 'Carla te debe', DateTime(2026, 12, 10),
        list: 'Dinero', amount: 20000, person: 'p-carla'),
    r('mama', ReminderType.fecha, 'Cumpleaños de mamá', DateTime(2026, 12, 12, 8),
        allDay: false, repeat: const RepeatRule(freq: RepeatFreq.anual), notes: 'El regalo ya está comprado.'),
    r('pild', ReminderType.medicina, 'Pastillas', DateTime(2026, 12, 12, 20),
        list: 'Salud', allDay: false, repeat: const RepeatRule(freq: RepeatFreq.diaria)),
    r('dent', ReminderType.tarea, 'Llamar al dentista', DateTime(2026, 12, 12, 10, 30), list: 'Salud', allDay: false),
    r('talad', ReminderType.prestado, 'Taladro prestado a Luis', DateTime(2026, 12, 14)),
    r('alq', ReminderType.factura, 'Alquiler', DateTime(2026, 12, 15), list: 'Casa', amount: 30000, repeat: monthly(15)),
    r('juan', ReminderType.meDeben, 'Juan te debe', DateTime(2026, 12, 18), list: 'Dinero', amount: 15000),
    r('luz', ReminderType.factura, 'Luz', DateTime(2026, 12, 19), list: 'Casa', amount: 4000, repeat: monthly(19)),
    r('marcos', ReminderType.debo, 'Pagarle a Marcos', DateTime(2026, 12, 21),
        list: 'Dinero', amount: 12000, person: 'p-marcos'),
    r('seguro', ReminderType.documento, 'Vence el seguro del auto', DateTime(2027, 1, 5), list: 'Documentos'),
    r('gas', ReminderType.factura, 'Gas', DateTime(2026, 12, 5), list: 'Casa', amount: 1800, status: ReminderStatus.hecho),
    r('regalo', ReminderType.tarea, 'Comprar el regalo de mamá', DateTime(2026, 12, 9), status: ReminderStatus.hecho),
  ];
}

/// Personas de [sampleForTests]: Carla (con teléfono) y Marcos (sin teléfono).
/// "Juan te debe" no nombra a nadie.
List<Person> samplePeople() => const [
  Person(id: 'p-carla', name: 'Carla', phone: '11 2345-6789'),
  Person(id: 'p-marcos', name: 'Marcos', notes: 'Compañero de trabajo'),
];

/// Repositorio falso con [sampleForTests] y [samplePeople].
FakeReminderRepository sampleRepository({Iterable<Payment> payments = const []}) =>
    FakeReminderRepository(sampleForTests(), samplePeople(), payments);

/// Quien abre WhatsApp o SMS en las pruebas: anota la dirección y no abre nada.
class FakeOpener {
  FakeOpener({this.succeed = true});

  bool succeed;
  final List<Uri> opened = [];

  Future<bool> call(Uri uri) async {
    opened.add(uri);
    return succeed;
  }
}

/// App de prueba con el tema, el español y los delegados que usará main.dart.
Widget testApp(Widget home, {double textScale = 1, List<NavigatorObserver> observers = const []}) {
  return MaterialApp(
    theme: remiTheme(),
    locale: remiLocale,
    supportedLocales: remiSupportedLocales,
    localizationsDelegates: remiLocalizationsDelegates,
    debugShowCheckedModeBanner: false,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    navigatorObservers: observers,
    home: home,
  );
}

/// Muestra RemiHome con [repo] en una ventana de [size] y espera los datos.
Future<FakeReminderRepository> pumpRemi(
  WidgetTester tester, {
  FakeReminderRepository? repo,
  Size size = desktopSize,
  double textScale = 1,
  VoidCallback? onLock,
  DateTime? now,
  List<NavigatorObserver> observers = const [],
  bool withMoney = true,
  Stream<String>? openReminder,
  FakeOpener? opener,
  DocumentPhotoSource? documentPhotos,
  SyncController? sync,
  KeepUnlocked? keepUnlocked,
}) async {
  final repository = repo ?? sampleRepository();
  repository.clock = () => now ?? testNow;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final at = now ?? testNow;
  await tester.pumpWidget(
    testApp(
      RemiHome(
        repository: repository,
        money: withMoney ? repository : null,
        settings: withMoney ? repository : null,
        openReminder: openReminder,
        openUrl: (opener ?? FakeOpener()).call,
        onLock: onLock,
        documentPhotos: documentPhotos,
        sync: sync,
        keepUnlocked: keepUnlocked,
        clock: () => at,
      ),
      textScale: textScale,
      observers: observers,
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

/// Desplaza hasta [f] (como haría quien usa la app) y lo toca.
Future<void> tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Toca el círculo de "hecho" de [title].
Future<void> tapCheck(WidgetTester tester, String title) =>
    tapVisible(tester, find.bySemanticsLabel('Marcar como hecho: $title').first);
