import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../counting/rebuild_window.dart';
import 'environment_reading.dart';

/// Opens a [RebuildWindow] around one change of the device's settings.
///
/// Every helper applies the change, pumps one frame (one per step for the
/// keyboard) and returns the closed window. The test value it sets is reset
/// when the test ends, also when the test fails, so helpers can be chained
/// inside a test and never leak into the next one.
///
/// A helper throws a [StateError] when the app did not see the change,
/// because a budget of zero would then pass for nothing. Without `reaches`
/// it looks at the outermost [MediaQuery] (or [Localizations]), which only
/// proves that the app was told. Pass `reaches: find.byType(MyWidget)` to
/// check what that widget sees instead; the check adds no dependency, so it
/// does not change any count.
abstract final class RebuildScenarios {
  /// The system text size changes to [to] (1.0 is the default size).
  static Future<RebuildWindow> textScaleChanges(
    WidgetTester tester, {
    required double to,
    String? label,
    Finder? reaches,
  }) {
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
    return _recordMediaChange(
      tester,
      scenario: 'text scale changes to $to',
      label: label,
      reaches: reaches,
      what: 'MediaQueryData.textScaler',
      read: (media) => media.textScaler,
      change: () {
        dispatcher.textScaleFactorTestValue = to;
        return tester.pump();
      },
    );
  }

  /// The system switches between light and dark mode.
  ///
  /// `MaterialApp` fades from its theme to its `darkTheme`, and every frame
  /// of the fade can rebuild the widgets that read the theme. Only the first
  /// one is pumped, which still shows the old theme. Pass the length of the
  /// fade as [settle] (200 ms unless the app changes it) to pump one more
  /// frame at its end, with the new theme on screen.
  static Future<RebuildWindow> brightnessChanges(
    WidgetTester tester, {
    required ui.Brightness to,
    Duration? settle,
    String? label,
    Finder? reaches,
  }) {
    final dispatcher = tester.platformDispatcher;
    addTearDown(dispatcher.clearPlatformBrightnessTestValue);
    return _recordMediaChange(
      tester,
      scenario: 'brightness changes to ${to.name}',
      label: label,
      reaches: reaches,
      what: 'MediaQueryData.platformBrightness',
      read: (media) => media.platformBrightness,
      change: () async {
        dispatcher.platformBrightnessTestValue = to;
        await tester.pump();
        if (settle != null) {
          await tester.pump(settle);
        }
      },
    );
  }

  /// The on-screen keyboard opens and covers [height] logical pixels at the
  /// bottom of the screen.
  ///
  /// With [steps], the keyboard slides in over that many frames, one pump
  /// each, the way a real one does. The default is a single frame.
  ///
  /// This changes the view's insets and nothing else: no text field gets
  /// focus and `MediaQueryData.padding` stays as it is. A `Scaffold` that
  /// resizes for the keyboard hides the insets from its body, so a widget
  /// in there is not a useful target for [reaches].
  static Future<RebuildWindow> keyboardOpens(
    WidgetTester tester, {
    double height = 300,
    int steps = 1,
    String? label,
    Finder? reaches,
  }) {
    if (!(height > 0 && height.isFinite)) {
      throw ArgumentError.value(height, 'height', 'must be more than zero');
    }
    return _moveKeyboard(
      tester,
      scenario: 'keyboard opens',
      height: height,
      steps: steps,
      label: label,
      reaches: reaches,
    );
  }

  /// The on-screen keyboard closes; [keyboardOpens] opened it before.
  ///
  /// With [steps], it slides out over that many frames, one pump each.
  static Future<RebuildWindow> keyboardCloses(
    WidgetTester tester, {
    int steps = 1,
    String? label,
    Finder? reaches,
  }) =>
      _moveKeyboard(
        tester,
        scenario: 'keyboard closes',
        height: 0,
        steps: steps,
        label: label,
        reaches: reaches,
      );

  /// The screen, or the app's window, becomes [to] logical pixels large.
  static Future<RebuildWindow> screenResizes(
    WidgetTester tester, {
    required Size to,
    String? label,
    Finder? reaches,
  }) =>
      _resize(
        tester,
        scenario: 'screen resizes to ${to.width} x ${to.height}',
        to: to,
        label: label,
        reaches: reaches,
      );

  /// The device rotates by a quarter turn: width and height are swapped.
  static Future<RebuildWindow> rotates(
    WidgetTester tester, {
    String? label,
    Finder? reaches,
  }) {
    final view = tester.view;
    return _resize(
      tester,
      scenario: 'screen rotates',
      to: (view.physicalSize / view.devicePixelRatio).flipped,
      label: label,
      reaches: reaches,
    );
  }

  /// The system language changes to [to], as the user's only language.
  ///
  /// Throws a [StateError] when the app ends up in another language: it
  /// does not list [to] under `supportedLocales`, or sets its `locale`
  /// itself. A second frame is pumped when a localizations delegate loads
  /// asynchronously, because the new texts only arrive in that frame.
  static Future<RebuildWindow> localeChanges(
    WidgetTester tester, {
    required Locale to,
    String? label,
    Finder? reaches,
  }) async {
    final dispatcher = tester.platformDispatcher;
    addTearDown(() {
      dispatcher.clearLocaleTestValue();
      dispatcher.clearLocalesTestValue();
    });
    final tag = to.toLanguageTag();
    final scenario = 'locale changes to $tag';
    final reading = EnvironmentReading.locale(
      scenario: scenario,
      reaches: reaches,
    );
    final before = reading.now();
    final window = await RebuildWindow.record(() async {
      dispatcher.localeTestValue = to;
      dispatcher.localesTestValue = [to];
      await tester.pump();
      final localizations =
          find.byType(Localizations, skipOffstage: false).evaluate();
      if (localizations.any((element) => element.dirty)) {
        await tester.pump();
      }
    }, label: label ?? scenario);
    final after = reading.now();
    if (after.languageCode != to.languageCode) {
      throw StateError(
        'RebuildScenarios, $scenario: ${reading.target} is in '
        '${after.toLanguageTag()}, not $tag. Add $tag to the '
        'supportedLocales of the app the test pumps, do not pass it a fixed '
        'locale, and load its texts without real I/O.',
      );
    }
    reading.requireChange(before, after);
    return window;
  }

  static Future<RebuildWindow> _moveKeyboard(
    WidgetTester tester, {
    required String scenario,
    required double height,
    required int steps,
    required String? label,
    required Finder? reaches,
  }) {
    if (steps < 1) {
      throw ArgumentError.value(steps, 'steps', 'must be at least 1');
    }
    final view = tester.view;
    addTearDown(view.resetViewInsets);
    final insets = view.viewInsets;
    final from = insets.bottom;
    final to = height * view.devicePixelRatio;
    return _recordMediaChange(
      tester,
      scenario: scenario,
      label: label,
      reaches: reaches,
      what: 'MediaQueryData.viewInsets.bottom',
      read: (media) => media.viewInsets.bottom,
      change: () async {
        for (var step = 1; step <= steps; step++) {
          view.viewInsets = FakeViewPadding(
            left: insets.left,
            top: insets.top,
            right: insets.right,
            bottom: step == steps ? to : from + (to - from) * step / steps,
          );
          await tester.pump();
        }
      },
    );
  }

  static Future<RebuildWindow> _resize(
    WidgetTester tester, {
    required String scenario,
    required Size to,
    required String? label,
    required Finder? reaches,
  }) {
    if (to.isEmpty || !to.isFinite) {
      throw ArgumentError.value(to, 'to', 'must be a finite, non-empty size');
    }
    final view = tester.view;
    addTearDown(view.resetPhysicalSize);
    return _recordMediaChange(
      tester,
      scenario: scenario,
      label: label,
      reaches: reaches,
      what: 'MediaQueryData.size',
      read: (media) => media.size,
      change: () {
        view.physicalSize = to * view.devicePixelRatio;
        return tester.pump();
      },
    );
  }

  static Future<RebuildWindow> _recordMediaChange<T extends Object>(
    WidgetTester tester, {
    required String scenario,
    required String? label,
    required Finder? reaches,
    required String what,
    required T Function(MediaQueryData media) read,
    required Future<void> Function() change,
  }) async {
    final reading = EnvironmentReading<T>.media(
      scenario: scenario,
      reaches: reaches,
      what: what,
      read: read,
    );
    final before = reading.now();
    final window = await RebuildWindow.record(change, label: label ?? scenario);
    reading.requireChange(before, reading.now());
    return window;
  }
}
