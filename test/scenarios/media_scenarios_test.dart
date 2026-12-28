import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rebuildcop/rebuildcop.dart';
import 'package:rebuildcop/scenarios.dart';

import '../support/environment_app.dart';

typedef _Scenario = Future<RebuildWindow> Function(
  WidgetTester tester, {
  Finder? reaches,
});

/// Matches a message that contains every one of [parts].
Matcher _says(List<String> parts) =>
    allOf([for (final part in parts) contains(part)]);

void main() {
  /// What every scenario promises. [read] is the value it changes, as a
  /// widget sees it.
  void scenario(
    String name, {
    required String label,
    required Object Function(BuildContext context) read,
    required _Scenario run,
  }) {
    group(name, () {
      late Object untouched;

      testWidgets('rebuilds what depends on the value, and only that', (
        tester,
      ) async {
        await tester.pumpWidget(appReading<Object>(read));
        untouched = read(tester.element(find.byType(Column)));

        final window = await run(tester, reaches: find.byType(Reader<Object>));

        expect(window.isOpen, isFalse);
        expect(window.label, label);
        expect(window.countOf(Reader<Object>), 1);
        expect(window, rebuiltAtMost(0, of: Bystander));
        expect(read(tester.element(find.byType(Column))), isNot(untouched));
      });

      testWidgets('leaves the default behind for the next test', (
        tester,
      ) async {
        await tester.pumpWidget(appReading<Object>(read));

        expect(read(tester.element(find.byType(Column))), untouched);
      });

      testWidgets('the proof adds no dependency to the widget it checks', (
        tester,
      ) async {
        await tester.pumpWidget(appReading<Object>(read));

        final window = await run(tester, reaches: find.byType(Bystander));

        expect(window.countOf(Bystander), 0);
      });

      testWidgets('throws when a MediaQuery in between hides the change', (
        tester,
      ) async {
        await tester.pumpWidget(shieldedApp);

        expect(
          await stateErrorOf(run(tester, reaches: find.byType(Bystander))),
          _says([label, 'a MediaQuery above the widget overrides']),
        );
        // Without a target, only the app as a whole is checked.
        tester.platformDispatcher.clearAllTestValues();
        tester.view.reset();
        await tester.pump();
        await run(tester);
      });

      testWidgets('throws when reaches finds nothing', (tester) async {
        await tester.pumpWidget(shieldedApp);

        expect(
          await stateErrorOf(run(tester, reaches: find.text('nowhere'))),
          _says([label, 'reaches: found no', 'nowhere']),
        );
      });
    });
  }

  scenario(
    'textScaleChanges',
    label: 'text scale changes to 2.0',
    read: MediaQuery.textScalerOf,
    run: (tester, {reaches}) =>
        RebuildScenarios.textScaleChanges(tester, to: 2, reaches: reaches),
  );
  scenario(
    'brightnessChanges',
    label: 'brightness changes to dark',
    read: MediaQuery.platformBrightnessOf,
    run: (tester, {reaches}) => RebuildScenarios.brightnessChanges(
      tester,
      to: ui.Brightness.dark,
      reaches: reaches,
    ),
  );
  scenario(
    'keyboardOpens',
    label: 'keyboard opens',
    read: MediaQuery.viewInsetsOf,
    run: RebuildScenarios.keyboardOpens,
  );
  scenario(
    'screenResizes',
    label: 'screen resizes to 1024.0 x 768.0',
    read: MediaQuery.sizeOf,
    run: (tester, {reaches}) => RebuildScenarios.screenResizes(
      tester,
      to: const Size(1024, 768),
      reaches: reaches,
    ),
  );
  scenario(
    'rotates',
    label: 'screen rotates',
    read: MediaQuery.sizeOf,
    run: RebuildScenarios.rotates,
  );

  testWidgets('a label of your own replaces the default', (tester) async {
    await tester.pumpWidget(shieldedApp);

    final window = await RebuildScenarios.textScaleChanges(
      tester,
      to: 1.3,
      label: 'large text',
    );

    expect(window.label, 'large text');
  });

  testWidgets('throws when the value was already the one asked for', (
    tester,
  ) async {
    await tester.pumpWidget(shieldedApp);

    expect(
      await stateErrorOf(RebuildScenarios.textScaleChanges(tester, to: 1)),
      _says([
        'text scale changes to 1.0',
        'did not reach the outermost MediaQuery',
        'that was the value already',
      ]),
    );
  });

  testWidgets('throws when no app was pumped', (tester) async {
    expect(
      await stateErrorOf(
          RebuildScenarios.localeChanges(tester, to: const Locale('de'))),
      _says(['there is no Localizations in the tree']),
    );
  });

  group('sizes are logical pixels', () {
    testWidgets('on a screen with another pixel ratio', (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(shieldedApp);
      MediaQueryData media() =>
          tester.widgetList<MediaQuery>(find.byType(MediaQuery)).first.data;

      await RebuildScenarios.keyboardOpens(tester, height: 250);
      expect(media().viewInsets.bottom, 250);

      await RebuildScenarios.rotates(tester);
      expect(media().size, const Size(800, 400));

      await RebuildScenarios.screenResizes(tester, to: const Size(600, 500));
      expect(media().size, const Size(600, 500));
    });
  });

  group('the keyboard', () {
    testWidgets('slides in and out over several frames', (tester) async {
      final heights = <double>[];
      await tester.pumpWidget(
        appReading<Object>((context) {
          final inset = MediaQuery.viewInsetsOf(context).bottom;
          heights.add(inset);
          return inset;
        }),
      );
      heights.clear();

      final opening = await RebuildScenarios.keyboardOpens(
        tester,
        height: 200,
        steps: 4,
      );
      expect(opening.countOf(Reader<Object>), 4);
      expect(heights, [50, 100, 150, 200]);

      heights.clear();
      final closing = await RebuildScenarios.keyboardCloses(tester, steps: 2);
      expect(closing.label, 'keyboard closes');
      expect(closing.countOf(Reader<Object>), 2);
      expect(heights, [100, 0]);
    });

    testWidgets('cannot close when it is not open', (tester) async {
      await tester.pumpWidget(shieldedApp);

      expect(
        await stateErrorOf(RebuildScenarios.keyboardCloses(tester)),
        _says(['keyboard closes', 'that was the value already']),
      );
    });

    testWidgets('keeps the insets on the other edges', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(left: 12);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(shieldedApp);

      await RebuildScenarios.keyboardOpens(tester);

      expect(tester.view.viewInsets.left, 12);
    });
  });

  testWidgets('settle reaches widgets that follow an animated theme', (
    tester,
  ) async {
    Widget app() => EnvironmentApp(
          child: Builder(
            builder: (context) => _FadingTheme(
              dark: MediaQuery.platformBrightnessOf(context) ==
                  ui.Brightness.dark,
              child: const Reader<double>(_FadingTheme.of),
            ),
          ),
        );
    await tester.pumpWidget(app());

    // The first frame of the animation still shows the old theme.
    final first = await RebuildScenarios.brightnessChanges(
      tester,
      to: ui.Brightness.dark,
    );
    expect(first.countOf(Reader<double>), 0);
    await tester.pumpAndSettle();

    final settled = await RebuildScenarios.brightnessChanges(
      tester,
      to: ui.Brightness.light,
      settle: const Duration(milliseconds: 200),
    );
    expect(settled.countOf(Reader<double>), 1);
  });

  testWidgets('rejects sizes and steps that make no sense', (tester) async {
    await tester.pumpWidget(shieldedApp);

    for (final height in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        () => RebuildScenarios.keyboardOpens(tester, height: height),
        throwsArgumentError,
      );
    }
    expect(
      () => RebuildScenarios.keyboardOpens(tester, steps: 0),
      throwsArgumentError,
    );
    for (final size in [Size.zero, Size.infinite]) {
      expect(
        () => RebuildScenarios.screenResizes(tester, to: size),
        throwsArgumentError,
      );
    }
  });
}

/// Fades a value for its descendants when [dark] flips, like `MaterialApp`
/// fades its theme.
class _FadingTheme extends ImplicitlyAnimatedWidget {
  const _FadingTheme({required this.dark, required this.child})
      : super(duration: const Duration(milliseconds: 200));

  final bool dark;
  final Widget child;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ThemeValue>()!.value;

  @override
  AnimatedWidgetBaseState<_FadingTheme> createState() => _FadingThemeState();
}

class _FadingThemeState extends AnimatedWidgetBaseState<_FadingTheme> {
  Tween<double>? _value;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _value = visitor(
      _value,
      widget.dark ? 1.0 : 0.0,
      (dynamic value) => Tween<double>(begin: value as double),
    ) as Tween<double>?;
  }

  @override
  Widget build(BuildContext context) =>
      _ThemeValue(value: _value!.evaluate(animation), child: widget.child);
}

class _ThemeValue extends InheritedWidget {
  const _ThemeValue({required this.value, required super.child});

  final double value;

  @override
  bool updateShouldNotify(_ThemeValue oldWidget) => value != oldWidget.value;
}
