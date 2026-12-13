import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:listen_it/listen_it.dart';
import 'package:listen_it/src/functional_value_notifiers.dart';
import 'package:watch_it/watch_it.dart';

int _totalMapChainsCreated = 0;

class _TrackedMapValueNotifier<TIn, TOut> extends MapValueNotifier<TIn, TOut> {
  _TrackedMapValueNotifier(
    super.initialValue,
    super.previousInChain,
    super.transformation,
  ) {
    _totalMapChainsCreated++;
  }
}

class _ChainModel extends ChangeNotifier {
  final ValueListenable<int> chain;
  _ChainModel(this.chain);
}

class _TestWatchValueWidget extends WatchingWidget {
  final void Function(int identity, int value) onBuild;

  const _TestWatchValueWidget({required this.onBuild});

  @override
  Widget build(BuildContext context) {
    final model = watchIt<_ChainModel>();
    final chainIdentity = identityHashCode(model.chain);
    final value = watchValue((_ChainModel m) => m.chain);

    onBuild(chainIdentity, value);
    return Text('Value: $value');
  }
}

class _TestInlineChainWidget extends WatchingWidget {
  final void Function(int identity) onBuild;

  const _TestInlineChainWidget({required this.onBuild});

  @override
  Widget build(BuildContext context) {
    final source = watchIt<ValueNotifier<int>>();
    final chain = source.map((x) => x * 2);
    onBuild(identityHashCode(chain));

    return Text('Value: ${chain.value}');
  }
}

class _TestValueListenableBuilderInlineWidget extends StatefulWidget {
  final ValueNotifier<int> source;
  final void Function(int identity) onBuild;

  const _TestValueListenableBuilderInlineWidget({
    required this.source,
    required this.onBuild,
  });

  @override
  State<_TestValueListenableBuilderInlineWidget> createState() =>
      _TestValueListenableBuilderInlineWidgetState();
}

class _TestValueListenableBuilderInlineWidgetState
    extends State<_TestValueListenableBuilderInlineWidget> {
  @override
  void initState() {
    super.initState();
    widget.source.addListener(_onSourceChanged);
  }

  @override
  void dispose() {
    widget.source.removeListener(_onSourceChanged);
    super.dispose();
  }

  void _onSourceChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    widget.onBuild(identityHashCode(widget.source.map((x) => x * 2)));

    return ValueListenableBuilder<int>(
      valueListenable: widget.source.map((x) => x * 2),
      builder: (context, value, child) {
        return Text('Value: $value');
      },
    );
  }
}

class _TestWatchValueInlineWidget extends WatchingWidget {
  final ValueNotifier<int> source;
  final void Function(int value) onBuild;
  final bool allowObservableChange;

  const _TestWatchValueInlineWidget({
    required this.source,
    required this.onBuild,
    this.allowObservableChange = false,
  });

  @override
  Widget build(BuildContext context) {
    final value = watchValue(
      (_ChainModel m) => _TrackedMapValueNotifier<int, int>(
        source.value * 2,
        source,
        (x) => x * 2,
      ),
      allowObservableChange: allowObservableChange,
    );
    onBuild(value);
    return Text('Value: $value');
  }
}

class _RegisterHandlerTestWidget extends WatchingWidget {
  final VoidCallback onBuild;
  final void Function(int value) onHandler;

  const _RegisterHandlerTestWidget({
    required this.onBuild,
    required this.onHandler,
  });

  @override
  Widget build(BuildContext context) {
    onBuild();
    registerHandler(
      select: (_ChainModel model) => model.chain,
      handler: (context, value, cancel) {
        onHandler(value);
      },
    );
    return Text('Build: $hashCode');
  }
}

class _TestRegisterHandlerInlineWidget extends WatchingWidget {
  final ValueNotifier<int> source;
  final ValueNotifier<int> rebuildTrigger;
  final VoidCallback onBuild;
  final void Function(int value) onHandler;
  final bool allowObservableChange;

  const _TestRegisterHandlerInlineWidget({
    required this.source,
    required this.rebuildTrigger,
    required this.onBuild,
    required this.onHandler,
    this.allowObservableChange = false,
  });

  @override
  Widget build(BuildContext context) {
    final rebuildCount = watchValue((_ChainModel m) => rebuildTrigger);

    onBuild();
    registerHandler(
      select: (_ChainModel m) => _TrackedMapValueNotifier<int, int>(
        source.value * 2,
        source,
        (x) => x * 2,
      ),
      handler: (context, value, cancel) {
        onHandler(value);
      },
      allowObservableChange: allowObservableChange,
    );
    return Text('Build: $rebuildCount');
  }
}

void main() {
  group('ValueListenableBuilder Integration Tests', () {
    testWidgets('chain objects remain stable with ValueListenableBuilder',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chain = source.where((x) => x.isEven).map((x) => 'Value: $x');

      final chainIdentity = identityHashCode(chain);
      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<String>(
              valueListenable: chain,
              builder: (context, value, child) {
                buildCount++;
                return Text(value);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(find.text('Value: 0'), findsOneWidget);
      expect(identityHashCode(chain), chainIdentity);

      source.value = 2;
      await tester.pump();
      expect(buildCount, 2);
      expect(find.text('Value: 2'), findsOneWidget);
      expect(identityHashCode(chain), chainIdentity);

      source.value = 4;
      await tester.pump();
      expect(buildCount, 3);
      expect(find.text('Value: 4'), findsOneWidget);

      expect(identityHashCode(chain), chainIdentity);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });

    testWidgets('chain with filter only rebuilds when condition passes',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chain = source.where((x) => x.isEven);

      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: chain,
              builder: (context, value, child) {
                buildCount++;
                return Text('Value: $value');
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(find.text('Value: 0'), findsOneWidget);

      source.value = 1;
      await tester.pump();
      expect(buildCount, 1);
      expect(find.text('Value: 0'), findsOneWidget);

      source.value = 2;
      await tester.pump();
      expect(buildCount, 2);
      expect(find.text('Value: 2'), findsOneWidget);

      source.value = 3;
      await tester.pump();
      expect(buildCount, 2);

      source.value = 4;
      await tester.pump();
      expect(buildCount, 3);
      expect(find.text('Value: 4'), findsOneWidget);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });

    testWidgets(
        'chain created INSIDE builder recreates on each rebuild (anti-pattern)',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chainIdentities = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ValueListenableBuilder<int>(
              valueListenable: source,
              builder: (context, value, child) {
                final chain = source.map((x) => x * 2);
                chainIdentities.add(identityHashCode(chain));
                return Text('Value: ${chain.value}');
              },
            ),
          ),
        ),
      );

      expect(chainIdentities.length, 1);
      final firstIdentity = chainIdentities[0];

      source.value = 1;
      await tester.pump();

      expect(chainIdentities.length, 2);
      expect(chainIdentities[1], isNot(firstIdentity));

      source.value = 2;
      await tester.pump();

      expect(chainIdentities.length, 3);
      expect(chainIdentities[2], isNot(firstIdentity));
      expect(chainIdentities[2], isNot(chainIdentities[1]));
      expect(chainIdentities.toSet().length, 3);

      source.dispose();
    });

    testWidgets(
        'chain created inline in valueListenable parameter (anti-pattern)',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chainIdentities = <int>[];
      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestValueListenableBuilderInlineWidget(
              source: source,
              onBuild: (identity) {
                buildCount++;
                chainIdentities.add(identity);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(chainIdentities.length, 1);
      final firstIdentity = chainIdentities[0];
      expect(find.text('Value: 0'), findsOneWidget);

      source.value = 5;
      await tester.pump();

      expect(buildCount, 2);
      expect(chainIdentities.length, 2);
      expect(chainIdentities[1], isNot(firstIdentity));
      expect(find.text('Value: 10'), findsOneWidget);

      source.value = 7;
      await tester.pump();

      expect(buildCount, 3);
      expect(chainIdentities.length, 3);
      expect(chainIdentities[2], isNot(firstIdentity));
      expect(chainIdentities[2], isNot(chainIdentities[1]));
      expect(find.text('Value: 14'), findsOneWidget);
      expect(chainIdentities.toSet().length, 3);

      source.dispose();
    });
  });

  group('watch_it Integration Tests', () {
    tearDown(() {
      if (di.isRegistered<_ChainModel>()) {
        di.unregister<_ChainModel>();
      }
      if (di.isRegistered<ValueNotifier<int>>()) {
        di.unregister<ValueNotifier<int>>();
      }
    });

    testWidgets('watchValue with chain created outside build',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chain = source.map((x) => x * 2);
      final chainIdentity = identityHashCode(chain);

      final model = _ChainModel(chain);
      di.registerSingleton<_ChainModel>(model);

      int buildCount = 0;
      final capturedIdentities = <int>[];
      final capturedValues = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestWatchValueWidget(
              onBuild: (identity, value) {
                buildCount++;
                capturedIdentities.add(identity);
                capturedValues.add(value);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(capturedIdentities[0], chainIdentity);
      expect(capturedValues[0], 0);

      source.value = 5;
      await tester.pump();
      expect(buildCount, 2);
      expect(capturedIdentities[1], chainIdentity);
      expect(capturedValues[1], 10);

      source.value = 7;
      await tester.pump();
      expect(buildCount, 3);
      expect(capturedIdentities[2], chainIdentity);
      expect(capturedValues[2], 14);

      expect(capturedIdentities.toSet().length, 1);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });

    testWidgets('watchValue with chain created INSIDE build (anti-pattern)',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      di.registerSingleton<ValueNotifier<int>>(source);

      final capturedIdentities = <int>[];
      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestInlineChainWidget(
              onBuild: (identity) {
                buildCount++;
                capturedIdentities.add(identity);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      final firstIdentity = capturedIdentities[0];

      source.value = 5;
      await tester.pump();
      expect(buildCount, 2);
      expect(capturedIdentities[1], isNot(firstIdentity));

      source.value = 7;
      await tester.pump();
      expect(buildCount, 3);
      expect(capturedIdentities[2], isNot(firstIdentity));
      expect(capturedIdentities[2], isNot(capturedIdentities[1]));
      expect(capturedIdentities.toSet().length, 3);

      source.dispose();
    });

    testWidgets(
        'watchValue with chain created inline - default caching prevents leak',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      _totalMapChainsCreated = 0;

      di.registerSingleton<ValueNotifier<int>>(source);
      final model = _ChainModel(source.map((x) => x * 2));
      di.registerSingleton<_ChainModel>(model);

      final capturedValues = <int>[];
      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestWatchValueInlineWidget(
              source: source,
              onBuild: (value) {
                buildCount++;
                capturedValues.add(value);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(capturedValues[0], 0);
      expect(_totalMapChainsCreated, 1);

      source.value = 5;
      await tester.pump();
      expect(buildCount, 2);
      expect(capturedValues[1], 10);
      expect(_totalMapChainsCreated, 1);

      source.value = 7;
      await tester.pump();
      expect(buildCount, 3);
      expect(capturedValues[2], 14);
      expect(_totalMapChainsCreated, 1);

      source.dispose();
    });

    testWidgets(
        'watchValue with chain created inline + allowObservableChange=true - DOES leak',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      _totalMapChainsCreated = 0;

      di.registerSingleton<ValueNotifier<int>>(source);
      final model = _ChainModel(source.map((x) => x * 2));
      di.registerSingleton<_ChainModel>(model);

      final capturedValues = <int>[];
      int buildCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestWatchValueInlineWidget(
              source: source,
              onBuild: (value) {
                buildCount++;
                capturedValues.add(value);
              },
              allowObservableChange: true,
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(capturedValues[0], 0);
      expect(_totalMapChainsCreated, 1);

      source.value = 5;
      await tester.pump();
      expect(buildCount, 2);
      expect(capturedValues[1], 10);
      expect(_totalMapChainsCreated, 2);

      source.value = 7;
      await tester.pump();
      expect(buildCount, 3);
      expect(capturedValues[2], 14);
      expect(_totalMapChainsCreated, 3);

      source.dispose();
    });

    testWidgets('registerHandler with chain created outside',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final chain = source.map((x) => x * 2);
      final chainIdentity = identityHashCode(chain);

      final model = _ChainModel(chain);
      di.registerSingleton<_ChainModel>(model);

      int buildCount = 0;
      final capturedIdentities = <int>[];
      final handlerValues = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _RegisterHandlerTestWidget(
              onBuild: () {
                buildCount++;
                capturedIdentities.add(identityHashCode(chain));
              },
              onHandler: (value) {
                handlerValues.add(value);
              },
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(capturedIdentities[0], chainIdentity);

      source.value = 5;
      await tester.pump();
      expect(handlerValues, [10]);
      expect(buildCount, 1);

      source.value = 7;
      await tester.pump();
      expect(handlerValues, [10, 14]);
      expect(buildCount, 1);

      expect(capturedIdentities.length, 1);
      expect(capturedIdentities[0], chainIdentity);

      if (chain is FunctionalValueNotifier) {
        (chain as FunctionalValueNotifier).dispose();
      }
      source.dispose();
    });

    testWidgets(
        'registerHandler with inline chain + allowObservableChange=true - DOES leak when widget rebuilds',
        (WidgetTester tester) async {
      final source = ValueNotifier<int>(0);
      final rebuildTrigger = ValueNotifier<int>(0);
      _totalMapChainsCreated = 0;

      final model = _ChainModel(rebuildTrigger);
      di.registerSingleton<_ChainModel>(model);

      int buildCount = 0;
      final handlerValues = <int>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _TestRegisterHandlerInlineWidget(
              source: source,
              rebuildTrigger: rebuildTrigger,
              onBuild: () {
                buildCount++;
              },
              onHandler: (value) {
                handlerValues.add(value);
              },
              allowObservableChange: true,
            ),
          ),
        ),
      );

      expect(buildCount, 1);
      expect(_totalMapChainsCreated, 1);

      source.value = 5;
      await tester.pump();
      expect(handlerValues, [10]);
      expect(buildCount, 1);
      expect(_totalMapChainsCreated, 1);

      rebuildTrigger.value = 1;
      await tester.pump();
      expect(buildCount, 2);
      expect(_totalMapChainsCreated, 2);

      rebuildTrigger.value = 2;
      await tester.pump();
      expect(buildCount, 3);
      expect(_totalMapChainsCreated, 3);

      source.value = 7;
      await tester.pump();
      expect(handlerValues, [10, 14]);

      source.dispose();
      rebuildTrigger.dispose();
    });
  });
}
