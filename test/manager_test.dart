import 'dart:async';

import 'package:dart_gamecontroller/dart_gamecontroller.dart';
import 'package:test/test.dart';

final class FakeAdapter implements PlatformAdapter {
  final List<AdapterEvent> attachEvents = <AdapterEvent>[];
  final List<AdapterEvent> pending = <AdapterEvent>[];
  final Map<int, Snapshot> snapshots = <int, Snapshot>{};
  final List<(int, double, int)> vibrated = <(int, double, int)>[];
  int polls = 0;
  bool detached = false;

  @override
  List<AdapterEvent> attach() => attachEvents.toList();

  @override
  List<AdapterEvent> poll() {
    polls++;
    final List<AdapterEvent> events = pending.toList();
    pending.clear();
    return events;
  }

  @override
  Snapshot? readSnapshot(int index) => snapshots[index];

  @override
  void vibrate(int index, double intensity, int durationMs) =>
      vibrated.add((index, intensity, durationMs));

  @override
  void detach() => detached = true;
}

NamedState press(Button button, {required bool pressed}) =>
    NamedState(buttons: <Button, bool>{button: pressed});

void main() {
  test('external gamepad indexes and errors', () {
    final GamepadManager manager = GamepadManager();
    final Gamepad first = manager.createExternalGamepad();
    final Gamepad second = manager.createExternalGamepad(id: 'Second');
    final Gamepad custom = manager.createExternalGamepad(index: 5);

    expect(<int>[
      first.index,
      second.index,
      custom.index,
    ], equals(<int>[100, 101, 5]));
    expect(first.id, equals('External Gamepad 100'));
    expect(second.id, equals('Second'));
    expect(first.isExternal, isTrue);
    expect(first.isSimulated, isFalse);
    expect(
      () => manager.createExternalGamepad(index: 5),
      throwsA(isA<StateError>()),
    );
    expect(
      () => manager.createExternalGamepad(index: -1),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      manager.gamepads.map((Gamepad p) => p.index).toList(),
      equals(<int>[5, 100, 101]),
    );
  });

  test('a push fires immediately without the timer', () {
    final GamepadManager manager = GamepadManager();
    final Gamepad pad = manager.createExternalGamepad(deadzone: 0.3);
    int before = 0;
    int on = 0;
    int after = 0;
    final List<StickValue> stick = <StickValue>[];
    pad
      ..before(Button.a, () => before++)
      ..onButton(Button.a, () => on++)
      ..after(Button.a, () => after++)
      ..onStick(Stick.left, stick.add);

    expect(
      manager.pushExternalState(pad, press(Button.a, pressed: true)),
      isTrue,
    );
    manager
      ..pushExternalState(
        pad,
        const NamedState(leftStick: StickValue(0.2, 0.1)),
      )
      ..pushExternalState(
        pad,
        const NamedState(leftStick: StickValue(0.9, -0.4)),
      )
      ..pushExternalState(pad, press(Button.a, pressed: false));

    expect(<int>[before, on, after], equals(<int>[1, 3, 1]));
    expect(
      stick,
      equals(<StickValue>[
        const StickValue(0.9, -0.4),
        const StickValue(0.9, -0.4),
      ]),
    );
  });

  test('a push is deferred to the timer while it runs', () async {
    final GamepadManager manager = GamepadManager();
    final Gamepad pad = manager.createExternalGamepad();
    final Completer<void> fired = Completer<void>();
    pad.before(Button.b, fired.complete);

    manager
      ..start(interval: const Duration(milliseconds: 5))
      ..pushExternalState(pad, press(Button.b, pressed: true));
    expect(fired.isCompleted, isFalse);
    await fired.future.timeout(const Duration(seconds: 3));
    manager
      ..stop()
      ..stop();
    expect(
      () => manager.start(interval: Duration.zero),
      throwsA(isA<ArgumentError>()),
    );
    manager.close();
  });

  test('a push is rejected for unknown and non-external gamepads', () {
    final GamepadManager manager = GamepadManager();
    final Gamepad sim = manager.simulateConnect('Sim');
    final Gamepad external = manager.createExternalGamepad();
    final Gamepad stranger = Gamepad('x', 300, source: GamepadSource.external);

    expect(manager.pushExternalState(sim, const NamedState()), isFalse);
    expect(manager.pushExternalState(stranger, const NamedState()), isFalse);
    expect(manager.removeExternalGamepad(external), isTrue);
    expect(manager.removeExternalGamepad(external), isFalse);
    expect(manager.pushExternalState(external, const NamedState()), isFalse);
  });

  test('removing an external gamepad releases and notifies', () {
    final GamepadManager manager = GamepadManager();
    final List<Gamepad> disconnected = <Gamepad>[];
    manager.onDisconnect(disconnected.add);
    final Gamepad pad = manager.createExternalGamepad();
    int after = 0;
    pad.after(Button.x, () => after++);
    manager
      ..pushExternalState(pad, press(Button.x, pressed: true))
      ..removeExternalGamepad(pad);

    expect(after, equals(1));
    expect(disconnected.length, equals(1));
    expect(manager.gamepad(pad.index), isNull);
  });

  test('onConnect replays for existing gamepads and can be removed', () {
    final GamepadManager manager = GamepadManager();
    final Gamepad pad = manager.createExternalGamepad();
    final List<Gamepad> seen = <Gamepad>[];
    final void Function() off = manager.onConnect(seen.add);
    expect(seen.length, equals(1));
    expect(identical(seen.first, pad), isTrue);

    off();
    manager.simulateConnect('later');
    expect(seen.length, equals(1));
  });

  test('a throwing listener does not break registration', () {
    final GamepadManager manager = GamepadManager()
      ..onConnect((Gamepad pad) => throw StateError('listener'));
    int reported = 0;
    final Gamepad pad = manager.createExternalGamepad();
    pad.onError = (Object error, StackTrace stackTrace) => reported++;

    expect(manager.gamepad(pad.index), isNotNull);
    expect(
      reported,
      equals(0),
      reason: 'the listener threw before the error handler was installed',
    );
  });

  test('simulator connect, replace and disconnect', () {
    final GamepadManager manager = GamepadManager();
    final List<String> events = <String>[];
    manager
      ..onConnect((Gamepad pad) => events.add('connect'))
      ..onDisconnect((Gamepad pad) => events.add('disconnect'));

    final Gamepad first = manager.simulateConnect();
    int after = 0;
    first
      ..after(Button.a, () => after++)
      ..pressVirtualButton(Button.a);
    manager.poll();
    final Gamepad second = manager.simulateConnect('Second');

    expect(identical(first, second), isFalse);
    expect(events, equals(<String>['connect', 'disconnect', 'connect']));
    expect(after, equals(1));
    manager
      ..simulateDisconnect()
      ..simulateDisconnect();
    expect(manager.gamepad(99), isNull);
  });

  test('the manager reads snapshots through an adapter', () {
    final FakeAdapter adapter = FakeAdapter();
    adapter.attachEvents.add(const AdapterConnected(GamepadInfo('Fake', 2)));
    final GamepadManager manager = GamepadManager(adapter: adapter);
    final Gamepad pad = manager.gamepad(2)!;
    expect(pad.id, equals('Fake'));

    int pressed = 0;
    pad.before(Button.a, () => pressed++);
    adapter.snapshots[2] = Snapshot(
      buttons: List<bool>.filled(17, false)..[0] = true,
    );
    adapter.pending.add(const AdapterConnected(GamepadInfo('Duplicate', 2)));
    manager.poll();
    expect(pressed, equals(1));
    expect(
      manager.gamepad(2)!.id,
      equals('Fake'),
      reason: 'a duplicate connect is ignored',
    );

    pad.vibrate(0.4, 250);
    expect(adapter.vibrated, equals(<(int, double, int)>[(2, 0.4, 250)]));

    int released = 0;
    pad.after(Button.a, () => released++);
    adapter.pending
      ..add(const AdapterDisconnected(2))
      ..add(const AdapterDisconnected(7));
    manager.poll();
    expect(released, equals(1));
    expect(manager.gamepad(2), isNull);

    manager.close();
    expect(adapter.detached, isTrue);
  });

  test('start polls on a timer', () async {
    final FakeAdapter adapter = FakeAdapter();
    final GamepadManager manager = GamepadManager(adapter: adapter)
      ..start(interval: const Duration(milliseconds: 2));
    expect(manager.isRunning, isTrue);
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 3));
    while (adapter.polls < 3 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    manager.close();
    expect(adapter.polls >= 3, isTrue);
    expect(manager.isRunning, isFalse);
  });
}
