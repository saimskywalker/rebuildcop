import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop/scenarios.dart';

import '../support/environment_app.dart';

const _de = Locale('de');

/// The app's own texts: here just the language they are in.
class _Texts {
  const _Texts(this.language);

  final String language;

  static String of(BuildContext context) =>
      Localizations.of<_Texts>(context, _Texts)!.language;
}

class _TextsDelegate extends LocalizationsDelegate<_Texts> {
  const _TextsDelegate({required this.async});

  final bool async;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_Texts> load(Locale locale) {
    final texts = _Texts(locale.languageCode);
    return async ? Future.value(texts) : SynchronousFuture(texts);
  }

  @override
  bool shouldReload(_TextsDelegate old) => false;
}

void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    bool async = false,
    List<Locale> supported = const [Locale('en'), _de],
    Locale? locale,
  }) async {
    await tester.pumpWidget(
      EnvironmentApp(
        supportedLocales: supported,
        locale: locale,
        delegates: [
          _TextsDelegate(async: async),
          DefaultWidgetsLocalizations.delegate,
        ],
        child: const Column(children: [Reader<String>(_Texts.of), Bystander()]),
      ),
    );
    await tester.pump();
  }

  for (final async in [false, true]) {
    final kind = async ? 'asynchronously' : 'synchronously';
    testWidgets('rebuilds what reads texts that load $kind', (tester) async {
      await pumpApp(tester, async: async);
      expect(find.text('en'), findsOneWidget);

      final window = await RebuildScenarios.localeChanges(
        tester,
        to: _de,
        reaches: find.byType(Bystander),
      );

      expect(find.text('de'), findsOneWidget);
      expect(window.label, 'locale changes to de');
      expect(window.isOpen, isFalse);
      expect(window, interactionHappened(rebuilt: Reader<String>));
      expect(window, rebuiltAtMost(0, of: Bystander));
    });
  }

  testWidgets('leaves the default behind for the next test', (tester) async {
    await pumpApp(tester);

    expect(find.text('en'), findsOneWidget);
  });

  testWidgets('checks the outermost Localizations without a target', (
    tester,
  ) async {
    await pumpApp(tester);

    final window = await RebuildScenarios.localeChanges(tester, to: _de);

    expect(window.countOf(Reader<String>), 1);
  });

  void rejects(String what, {List<Locale>? supported, Locale? fixed}) {
    testWidgets('throws when $what', (tester) async {
      await pumpApp(
        tester,
        supported: supported ?? const [Locale('en'), _de],
        locale: fixed,
      );

      expect(
        await stateErrorOf(RebuildScenarios.localeChanges(tester, to: _de)),
        allOf(
          contains('locale changes to de'),
          contains('is in en, not de'),
          contains('supportedLocales'),
        ),
      );
    });
  }

  rejects(
    'the app does not support the locale',
    supported: const [Locale('en')],
  );
  rejects('the app sets its locale itself', fixed: const Locale('en'));

  testWidgets('throws when the app already was in that language', (
    tester,
  ) async {
    await pumpApp(tester, locale: _de);

    expect(
      await stateErrorOf(RebuildScenarios.localeChanges(tester, to: _de)),
      contains('that was the value already'),
    );
  });
}
