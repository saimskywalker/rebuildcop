import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../domain/workflow_commands.dart';

/// Reads one value of the environment the way a widget would see it, before
/// and after a scenario, without making that widget depend on it.
class EnvironmentReading<T extends Object> {
  EnvironmentReading._(
    this._scenario,
    this._reaches,
    this._what,
    this._provider,
    this._read,
  );

  /// Reads [read] from the [MediaQuery] around the widget [reaches] finds,
  /// or from the outermost one.
  factory EnvironmentReading.media({
    required String scenario,
    required Finder? reaches,
    required String what,
    required T Function(MediaQueryData media) read,
  }) =>
      EnvironmentReading._(scenario, reaches, what, MediaQuery, (element) {
        final widget = element.widget;
        final media = widget is MediaQuery
            ? widget
            : element.getInheritedWidgetOfExactType<MediaQuery>();
        return media == null ? null : read(media.data);
      });

  /// Reads the locale of the [Localizations] around the widget [reaches]
  /// finds, or of the outermost one.
  static EnvironmentReading<Locale> locale({
    required String scenario,
    required Finder? reaches,
  }) =>
      EnvironmentReading._(
        scenario,
        reaches,
        'Localizations.localeOf',
        Localizations,
        _localeSeenBy,
      );

  final String _scenario;
  final Finder? _reaches;
  final String _what;
  final Type _provider;
  final T? Function(Element element) _read;

  /// What is read, for messages.
  String get target {
    final reaches = _reaches;
    return reaches == null
        ? 'the outermost $_provider'
        : 'the ${_describe(reaches, Plurality.one)}';
  }

  /// The value right now.
  ///
  /// Throws a [StateError] when there is nothing to read it from.
  T now() {
    final reaches = _reaches;
    final finder = reaches ?? find.byType(_provider, skipOffstage: false);
    final found = finder.evaluate();
    if (found.isEmpty) {
      throw StateError(
        reaches == null
            ? '$_lead there is no $_provider in the tree. Pump the app '
                'first.'
            : '$_lead reaches: found no '
                '${_describe(reaches, Plurality.many)}. It must be in '
                'the tree before and after the change.',
      );
    }
    final value = _read(found.first);
    if (value == null) {
      throw StateError('$_lead there is no $_provider around $target.');
    }
    return value;
  }

  /// Throws a [StateError] when [before] and [after] are the same.
  void requireChange(T before, T after) {
    if (before != after) {
      return;
    }
    throw StateError(
      '$_lead the change did not reach $target: $_what is $after before and '
      'after it, so a rebuild budget would prove nothing. Either that was '
      'the value already, or a $_provider above the widget overrides the change.',
    );
  }

  String get _lead => 'RebuildScenarios, $_scenario:';
}

String _describe(Finder finder, Plurality plurality) =>
    withoutWorkflowCommands(finder.describeMatch(plurality));

/// The locale [element] sees, or for a [Localizations] the one it provides.
Locale? _localeSeenBy(Element element) {
  if (element.widget is! Localizations) {
    return Localizations.maybeLocaleOf(_Onlooker(element));
  }
  // The scope is a private widget inside Localizations: walk down to the
  // first element that can see it.
  Locale? locale;
  void visit(Element child) {
    locale ??= Localizations.maybeLocaleOf(_Onlooker(child));
    if (locale == null) {
      child.visitChildren(visit);
    }
  }

  element.visitChildren(visit);
  return locale;
}

/// A [BuildContext] that looks inherited widgets up without depending on
/// them, for lookups Flutter only offers in the depending form.
class _Onlooker implements BuildContext {
  _Onlooker(this._element);

  final Element _element;

  @override
  T? dependOnInheritedWidgetOfExactType<T extends InheritedWidget>({
    Object? aspect,
  }) =>
      _element.getInheritedWidgetOfExactType<T>();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
