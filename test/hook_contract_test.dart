// The Flutter behaviour every rebuild count rests on, one test per
// assumption, checked on the raw hook so that a failure points at the
// framework and not at RebuildWindow. When one of these fails on a new
// Flutter version, counts in users' suites change too: update
// https://github.com/saimskywalker/rebuildcop/issues/25 before anything else.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/environment_app.dart' show Bystander;

const _issue = 'https://github.com/saimskywalker/rebuildcop/issues/25';

String _broken(String assumption) =>
    'Flutter no longer keeps an assumption rebuildcop counts on: '
    '$assumption. Rebuild counts change on this Flutter version. See $_issue.';

/// The widget type of every call of the hook while [act] runs.
Future<List<Type>> _calls(Future<void> Function() act) async {
  final calls = <Type>[];
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget =
      (element, _) => calls.add(element.widget.runtimeType);
  try {
    await act();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return calls;
}

int _count(List<Type> calls, Type type) =>
    calls.where((call) => call == type).length;

void main() {
  testWidgets('the first build of an element calls the hook', (tester) async {
    final calls = await _calls(() => tester.pumpWidget(const Bystander()));

    expect(_count(calls, Bystander), 1,
        reason: _broken('a first build calls debugOnRebuildDirtyWidget once'));
  });

  testWidgets('setState calls the hook once per frame', (tester) async {
    late StateSetter setState;
    await tester.pumpWidget(StatefulBuilder(builder: (_, setter) {
      setState = setter;
      return const SizedBox();
    }));

    final calls = await _calls(() async {
      setState(() {});
      setState(() {});
      await tester.pump();
    });

    expect(_count(calls, StatefulBuilder), 1,
        reason: _broken('setState calls debugOnRebuildDirtyWidget once for '
            'the frame it dirties'));
  });

  testWidgets('a change of an inherited dependency calls the hook',
      (tester) async {
    const child = Column(children: [_Dependent(), Bystander()]);
    await tester.pumpWidget(const _Value(1, child: child));

    final calls = await _calls(
      () => tester.pumpWidget(const _Value(2, child: child)),
    );

    expect(_count(calls, _Dependent), 1,
        reason: _broken('a widget that depends on an InheritedWidget rebuilds '
            'through debugOnRebuildDirtyWidget when that changes'));
    expect(_count(calls, Bystander), 0,
        reason: _broken('a widget that does not depend on an InheritedWidget '
            'is left alone when that changes'));
  });

  testWidgets('a new instance of a StatelessWidget calls the hook',
      (tester) async {
    await tester.pumpWidget(Bystander(key: GlobalObjectKey(tester)));

    final calls = await _calls(
      () => tester.pumpWidget(Bystander(key: GlobalObjectKey(tester))),
    );

    expect(_count(calls, Bystander), 1,
        reason: _broken('a StatelessWidget handed a new, equal instance '
            'rebuilds through debugOnRebuildDirtyWidget'));
  });

  testWidgets('an identical const widget does not call the hook',
      (tester) async {
    late StateSetter setState;
    await tester.pumpWidget(StatefulBuilder(builder: (_, setter) {
      setState = setter;
      return const Bystander();
    }));

    final calls = await _calls(() async {
      setState(() {});
      await tester.pump();
    });

    expect(_count(calls, Bystander), 0,
        reason: _broken('an identical (const) child is skipped when its '
            'parent rebuilds'));
  });

  testWidgets('an update of a render-object widget does not call the hook',
      (tester) async {
    await tester.pumpWidget(const Padding(padding: EdgeInsets.all(1)));

    final calls = await _calls(
      () => tester.pumpWidget(const Padding(padding: EdgeInsets.all(2))),
    );

    expect(
      tester.renderObject<RenderPadding>(find.byType(Padding)).padding,
      const EdgeInsets.all(2),
    );
    expect(_count(calls, Padding), 0,
        reason: 'RenderObjectElement.update now calls '
            'debugOnRebuildDirtyWidget: https://github.com/flutter/flutter/'
            'issues/71626 looks fixed. Good news, but every total and subtree '
            'count goes up on this Flutter version. See '
            'https://github.com/saimskywalker/rebuildcop/issues/10 and '
            '$_issue.');
  });
}

class _Value extends InheritedWidget {
  const _Value(this.value, {required super.child});

  final int value;

  @override
  bool updateShouldNotify(_Value oldWidget) => value != oldWidget.value;
}

class _Dependent extends StatelessWidget {
  const _Dependent();

  @override
  Widget build(BuildContext context) {
    final value = context.dependOnInheritedWidgetOfExactType<_Value>()!.value;
    return SizedBox(width: value.toDouble());
  }
}
