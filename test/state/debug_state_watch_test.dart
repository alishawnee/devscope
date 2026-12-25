import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:devscope/devscope.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  late DebugStateLog stateLog;

  setUp(() => stateLog = DebugStateLog());

  DebugStateEntry entryNamed(String label) =>
      stateLog.entries.singleWhere((entry) => entry.label == label);

  group('watch follows a Bloc or a Cubit', () {
    test('should record the first state and each change of a cubit', () async {
      // Arrange
      final cubit = _CounterCubit();
      addTearDown(cubit.close);
      stateLog.watch(cubit);

      // Act
      cubit.increment();
      await pumpEventQueue();

      // Assert
      final entry = entryNamed('_CounterCubit');
      expect(entry.latest!.summary, '1');
      expect(entry.updateCount, 2);
    });

    test('should read a state named Loading as loading', () async {
      // Arrange
      final bloc = _ProfileBloc();
      addTearDown(bloc.close);
      stateLog.watch(bloc);

      // Act
      bloc.add(_ProfileRequested());
      await pumpEventQueue();

      // Assert
      expect(
        entryNamed('_ProfileBloc').changes.map((change) => change.status),
        [
          DebugStateStatus.data,
          DebugStateStatus.loading,
          DebugStateStatus.error,
        ],
      );
    });

    test('should mark a cubit disposed when it closes', () async {
      // Arrange
      final cubit = _CounterCubit();
      stateLog.watch(cubit);

      // Act
      await cubit.close();
      await pumpEventQueue();

      // Assert
      expect(entryNamed('_CounterCubit').status, DebugStateStatus.disposed);
    });
  });

  group('watch follows GetX state', () {
    test('should record each value of an Rx value', () async {
      // Arrange
      final count = 0.obs;
      stateLog.watch(count, label: 'count');

      // Act
      count.value = 3;
      await pumpEventQueue();

      // Assert
      expect(entryNamed('count').latest!.summary, '3');
    });

    test('should record a controller after each update', () {
      // Arrange
      final controller = _CartController();
      stateLog.watch(controller, read: () => 'items: ${controller.itemCount}');

      // Act
      controller.addItem();

      // Assert
      expect(entryNamed('_CartController').latest!.summary, 'items: 1');
    });
  });

  group('watch follows notifiers and streams', () {
    test('should record a Provider ChangeNotifier after each notify', () {
      // Arrange
      final cart = _CartModel();
      stateLog.watch(cart, read: () => cart.items);

      // Act
      cart.add('coffee');

      // Assert
      expect(entryNamed('_CartModel').latest!.summary, '[coffee]');
    });

    test('should record each value of a ValueNotifier', () {
      // Arrange
      final selectedTab = ValueNotifier('home');
      stateLog.watch(selectedTab, label: 'selectedTab');

      // Act
      selectedTab.value = 'accounts';

      // Assert
      expect(entryNamed('selectedTab').latest!.summary, 'accounts');
    });

    test('should record the events and errors of a stream', () async {
      // Arrange
      final controller = StreamController<String>.broadcast();
      addTearDown(controller.close);
      stateLog.watch(controller.stream, label: 'connection');

      // Act
      controller.addError(StateError('offline'));
      await pumpEventQueue();

      // Assert
      final entry = entryNamed('connection');
      expect(entry.status, DebugStateStatus.error);
      expect(entry.latest!.summary, contains('offline'));
    });

    test('should mark the source disposed when it stops watching', () {
      // Arrange
      final selectedTab = ValueNotifier('home');
      final stopWatching = stateLog.watch(selectedTab, label: 'selectedTab');

      // Act
      stopWatching();

      // Assert
      expect(entryNamed('selectedTab').status, DebugStateStatus.disposed);
    });

    test('should show a failing read as an error instead of throwing', () {
      // Arrange
      final cart = _CartModel();
      stateLog.watch(cart, read: () => throw StateError('cart closed'));

      // Act
      cart.add('coffee');

      // Assert
      final entry = entryNamed('_CartModel');
      expect(entry.status, DebugStateStatus.error);
      expect(entry.latest!.summary, contains('cart closed'));
    });

    test('should not throw when a source getter throws', () {
      // Arrange
      final source = _NotReadyHolder();
      addTearDown(source.close);

      // Act
      void watchSource() => stateLog.watch(source, label: 'notReady');

      // Assert
      expect(watchSource, returnsNormally);
      expect(entryNamed('notReady').latest!.summary, 'null');
    });

    test('should not throw when a stream getter throws', () {
      // Arrange
      final source = _BrokenStreamNotifier();

      // Act
      void watchSource() => stateLog.watch(source, label: 'broken');

      // Assert
      expect(watchSource, returnsNormally);
      expect(entryNamed('broken').status, DebugStateStatus.data);
    });

    test('should mark a closed cubit disposed only once', () async {
      // Arrange
      final cubit = _CounterCubit();
      final stopWatching = stateLog.watch(cubit);
      await cubit.close();
      await pumpEventQueue();

      // Act
      stopWatching();

      // Assert
      final statuses = entryNamed(
        '_CounterCubit',
      ).changes.map((change) => change.status);
      expect(
        statuses.where((status) => status == DebugStateStatus.disposed),
        hasLength(1),
      );
    });

    test('should refuse a single-subscription stream the app needs', () {
      // Arrange
      // Not closed: an unlistened single-subscription stream never finishes
      // closing.
      final controller = StreamController<String>();

      // Act
      void watchSingleSubscriptionStream() =>
          stateLog.watch(controller.stream, label: 'connection');

      // Assert
      expect(watchSingleSubscriptionStream, throwsArgumentError);
      expect(controller.hasListener, isFalse);
    });

    test('should refuse a controller of a single-subscription stream', () {
      // Arrange
      final controller = StreamController<String>();

      // Act
      void watchController() => stateLog.watch(controller);

      // Assert
      expect(watchController, throwsArgumentError);
      expect(controller.hasListener, isFalse);
    });

    test('should follow a notifier, not its single-subscription stream', () {
      // Arrange
      final notifier = _SingleStreamNotifier();
      addTearDown(notifier.dispose);

      // Act
      final stopWatching = stateLog.watch(notifier);
      addTearDown(stopWatching);

      // Assert
      expect(notifier.controller.hasListener, isFalse);
      expect(entryNamed('_SingleStreamNotifier').changes, isNotEmpty);
    });

    test('should refuse a source it cannot follow', () {
      // Arrange

      // Act
      void watchPlainObject() => stateLog.watch(Object());

      // Assert
      expect(watchPlainObject, throwsArgumentError);
    });
  });

  group('DebugStateTracking follows a setState screen', () {
    tearDown(DebugStateLog.instance.clear);

    testWidgets('should record the screen value after each setState', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(const MaterialApp(home: _CheckoutScreen()));

      // Act
      await tester.tap(find.text('Add'));
      await tester.pump();

      // Assert
      final entry = DebugStateLog.instance.entries.singleWhere(
        (entry) => entry.label == '_CheckoutScreen',
      );
      expect(entry.latest!.summary, 'items: 1');
      expect(entry.updateCount, 2);
    });

    testWidgets('should read a field the screen sets in its initState', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(const MaterialApp(home: _SearchScreen()));

      // Assert
      expect(tester.takeException(), isNull);
      final entry = DebugStateLog.instance.entries.singleWhere(
        (entry) => entry.label == '_SearchScreen',
      );
      expect(entry.latest!.summary, 'query: coffee');
    });

    testWidgets('should mark the screen disposed when it closes', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(const MaterialApp(home: _CheckoutScreen()));

      // Act
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

      // Assert
      final entry = DebugStateLog.instance.entries.singleWhere(
        (entry) => entry.label == '_CheckoutScreen',
      );
      expect(entry.status, DebugStateStatus.disposed);
    });
  });
}

class _CounterCubit extends Cubit<int> {
  _CounterCubit() : super(0);

  void increment() => emit(state + 1);
}

class _ProfileRequested {}

sealed class _ProfileState {}

class _ProfileInitial extends _ProfileState {}

class _ProfileLoading extends _ProfileState {}

class _ProfileFailure extends _ProfileState {}

class _ProfileBloc extends Bloc<_ProfileRequested, _ProfileState> {
  _ProfileBloc() : super(_ProfileInitial()) {
    on<_ProfileRequested>((event, emit) {
      emit(_ProfileLoading());
      emit(_ProfileFailure());
    });
  }
}

class _CartController extends GetxController {
  int itemCount = 0;

  void addItem() {
    itemCount++;
    update();
  }
}

class _CartModel extends ChangeNotifier {
  final List<String> items = [];

  void add(String item) {
    items.add(item);
    notifyListeners();
  }
}

class _SearchScreen extends StatefulWidget {
  const _SearchScreen();

  @override
  State<_SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<_SearchScreen> with DebugStateTracking {
  late final TextEditingController queryController;

  @override
  void initState() {
    super.initState();
    queryController = TextEditingController(text: 'coffee');
  }

  @override
  void dispose() {
    queryController.dispose();
    super.dispose();
  }

  @override
  Object? get debugStateValue => 'query: ${queryController.text}';

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _CheckoutScreen extends StatefulWidget {
  const _CheckoutScreen();

  @override
  State<_CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<_CheckoutScreen>
    with DebugStateTracking {
  int itemCount = 0;

  @override
  Object? get debugStateValue => 'items: $itemCount';

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => itemCount++),
    child: const Text('Add'),
  );
}

/// A holder whose `state` throws until its first value, as some do.
class _NotReadyHolder {
  final StreamController<int> _controller = StreamController.broadcast();

  Stream<int> get stream => _controller.stream;

  int get state => throw StateError('no state yet');

  Future<void> close() => _controller.close();
}

/// A notifier with a stream only the app may listen to.
class _SingleStreamNotifier extends ChangeNotifier {
  final StreamController<int> controller = StreamController();

  Stream<int> get stream => controller.stream;
}

/// A notifier whose `stream` getter throws.
class _BrokenStreamNotifier extends ChangeNotifier {
  Stream<int> get stream => throw StateError('stream closed');
}
