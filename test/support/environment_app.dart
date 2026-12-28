import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';

/// An app root without Material: a [MediaQuery] and [Localizations] from
/// [WidgetsApp] around [child].
class EnvironmentApp extends StatelessWidget {
  const EnvironmentApp({
    super.key,
    required this.child,
    this.supportedLocales = const [Locale('en'), Locale('de')],
    this.locale,
    this.delegates,
  });

  final Widget child;
  final List<Locale> supportedLocales;
  final Locale? locale;
  final List<LocalizationsDelegate<dynamic>>? delegates;

  @override
  Widget build(BuildContext context) => WidgetsApp(
        color: const Color(0xFFFFFFFF),
        supportedLocales: supportedLocales,
        locale: locale,
        localizationsDelegates: delegates,
        builder: (_, __) => child,
      );
}

/// A widget that reads one value of the environment, and so depends on it.
class Reader<T> extends StatelessWidget {
  const Reader(this.read, {super.key});

  final T Function(BuildContext context) read;

  @override
  Widget build(BuildContext context) => Text('${read(context)}');
}

/// A widget that reads nothing from the environment.
class Bystander extends StatelessWidget {
  const Bystander({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(width: 4, height: 4);
}

/// A [Reader] next to a const [Bystander] inside an [EnvironmentApp].
Widget appReading<T>(T Function(BuildContext context) read) => EnvironmentApp(
      child: Column(children: [Reader<T>(read), const Bystander()]),
    );

/// A [Bystander] whose own [MediaQuery] hides the device's from it.
const Widget shieldedApp = EnvironmentApp(
  child: MediaQuery(data: MediaQueryData(), child: Bystander()),
);

/// The message of the [StateError] that [scenario] throws, failing the test
/// if it completes.
Future<String> stateErrorOf(Future<RebuildWindow> scenario) async {
  try {
    await scenario;
  } on StateError catch (error) {
    return error.message;
  }
  fail('expected the scenario to throw a StateError');
}
