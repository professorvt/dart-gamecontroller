import 'package:dart_gamecontroller/dart_gamecontroller.dart';
import 'package:test/test.dart';

Gamepad simulated() => Gamepad('sim', 99, source: GamepadSource.simulated);

void main() {
  test('there are seventeen buttons with consecutive indexes', () {
    expect(Button.values.length, equals(17));
    for (int i = 0; i < Button.values.length; i++) {
      expect(Button.values[i].index, equals(i));
    }
  });

  group('every button fires before, on and after', () {
    for (final Button button in Button.values) {
      test(button.name, () {
        final Gamepad pad = simulated();
        final List<String> log = <String>[];
        pad
          ..before(button, () => log.add('before'))
          ..onButton(button, () => log.add('on'))
          ..after(button, () => log.add('after'));

        for (final bool pressed in <bool>[true, true, false, false]) {
          pad
            ..pressVirtualButton(button, pressed: pressed)
            ..update();
        }

        expect(log, equals(<String>['before', 'on', 'on', 'after']));
      });
    }
  });

  test('stick deadzone and rounding', () {
    final Gamepad pad = simulated();
    final List<StickValue> values = <StickValue>[];
    final List<String> phases = <String>[];
    pad
      ..before(Stick.left, () => phases.add('before'))
      ..onStick(Stick.left, values.add)
      ..after(Stick.left, () => phases.add('after'))
      ..moveVirtualStick(Stick.left, 0.05, -0.09)
      ..update();
    expect(values, isEmpty);

    pad
      ..moveVirtualStick(Stick.left, 0.123456, -0.9)
      ..update()
      ..moveVirtualStick(Stick.left, 0, 0)
      ..update();

    expect(values, equals(<StickValue>[const StickValue(0.123, -0.9)]));
    expect(phases, equals(<String>['before', 'after']));
  });

  test('deadzone boundary is exclusive', () {
    final Gamepad pad = simulated()..setMapping(const Mapping(deadzone: 0.5));
    final List<StickValue> values = <StickValue>[];
    pad
      ..onStick(Stick.left, values.add)
      ..moveVirtualStick(Stick.left, 0.5, -0.5)
      ..update();
    expect(values, isEmpty);

    pad
      ..moveVirtualStick(Stick.left, 0.5001, 0)
      ..update();
    expect(values, equals(<StickValue>[const StickValue(0.5, 0)]));
  });

  test('hardware mapping and deadzone', () {
    final Gamepad pad = Gamepad('ps2 adapter', 0)
      ..setMapping(
        const Mapping(
          buttons: <Button, int>{Button.a: 5},
          axes: AxisMap(leftX: 3, leftY: 4, rightX: 0, rightY: 1),
          deadzone: 0.5,
        ),
      );
    int pressed = 0;
    final List<StickValue> left = <StickValue>[];
    pad
      ..before(Button.a, () => pressed++)
      ..onStick(Stick.left, left.add);
    final List<bool> buttons = List<bool>.filled(17, false)..[5] = true;

    pad.update(Snapshot(buttons: buttons, axes: <double>[0, 0, 0, 0.4, 0.3]));
    expect(pressed, equals(1));
    expect(left, isEmpty, reason: '0.4 is inside the 0.5 deadzone');

    pad.update(Snapshot(buttons: buttons, axes: <double>[0, 0, 0, 0.8, 0.3]));
    expect(left, equals(<StickValue>[const StickValue(0.8, 0)]));
  });

  test('hardware update without a snapshot releases', () {
    final Gamepad pad = Gamepad('hw', 0);
    int after = 0;
    pad.after(Button.b, () => after++);

    pad
      ..update(Snapshot(buttons: List<bool>.filled(17, false)..[1] = true))
      ..update();

    expect(after, equals(1));
  });

  test('a throwing hook is isolated and reported', () {
    final Gamepad pad = simulated();
    final List<Object> errors = <Object>[];
    pad.onError = (Object error, StackTrace stackTrace) => errors.add(error);
    int second = 0;
    pad
      ..before(Button.a, () => throw StateError('boom'))
      ..before(Button.a, () => second++)
      ..pressVirtualButton(Button.a)
      ..update();

    expect(second, equals(1));
    expect(errors.length, equals(1));
    expect(errors.first, isA<StateError>());
  });

  test('off removes one callback or every hook of an input', () {
    final Gamepad pad = simulated();
    int removed = 0;
    int kept = 0;
    int gone = 0;
    void removeMe() => removed++;
    pad
      ..onButton(Button.a, removeMe)
      ..onButton(Button.a, () => kept++)
      ..onButton(Button.b, () => gone++)
      ..off(Button.a, removeMe)
      ..off(Button.b)
      ..pressVirtualButton(Button.a)
      ..pressVirtualButton(Button.b)
      ..update();

    expect(<int>[removed, kept, gone], equals(<int>[0, 1, 0]));
  });

  test('a hook may remove itself while dispatching', () {
    final Gamepad pad = simulated();
    int first = 0;
    int second = 0;
    late void Function() once;
    once = () {
      first++;
      pad.off(Button.a, once);
    };
    pad
      ..onButton(Button.a, once)
      ..onButton(Button.a, () => second++)
      ..pressVirtualButton(Button.a)
      ..update()
      ..update();

    expect(<int>[first, second], equals(<int>[1, 2]));
  });

  test('releaseAll fires after hooks itself and resets the state', () {
    final Gamepad pad = simulated();
    int buttonAfter = 0;
    int stickAfter = 0;
    pad
      ..after(Button.x, () => buttonAfter++)
      ..after(Stick.right, () => stickAfter++)
      ..pressVirtualButton(Button.x)
      ..moveVirtualStick(Stick.right, 0.9, 0.9)
      ..update()
      ..releaseAll();
    expect(<int>[buttonAfter, stickAfter], equals(<int>[1, 1]));

    pad.update();
    expect(
      <int>[buttonAfter, stickAfter],
      equals(<int>[1, 1]),
      reason: 'nothing may fire twice',
    );
  });

  test('named state merges partial updates', () {
    final Gamepad pad = Gamepad('ext', 100, source: GamepadSource.external);
    int a = 0;
    int b = 0;
    final List<StickValue> stick = <StickValue>[];
    pad
      ..onButton(Button.a, () => a++)
      ..onButton(Button.b, () => b++)
      ..onStick(Stick.left, stick.add)
      ..setNamedState(const NamedState(buttons: <Button, bool>{Button.a: true}))
      ..setNamedState(
        const NamedState(
          buttons: <Button, bool>{Button.b: true},
          leftStick: StickValue(0.5, -0.5),
        ),
      )
      ..update();

    expect(<int>[a, b], equals(<int>[1, 1]));
    expect(stick, equals(<StickValue>[const StickValue(0.5, -0.5)]));
  });

  test('vibrate uses the handler and isolates errors', () {
    final Gamepad pad = Gamepad('hw', 0)..vibrate();
    final List<(double, int)> calls = <(double, int)>[];
    pad
      ..setVibrationHandler(
        (double intensity, int durationMs) =>
            calls.add((intensity, durationMs)),
      )
      ..vibrate(0.7, 120);
    expect(calls, equals(<(double, int)>[(0.7, 120)]));

    final List<Object> errors = <Object>[];
    pad.onError = (Object error, StackTrace stackTrace) => errors.add(error);
    pad
      ..setVibrationHandler(
        (double intensity, int durationMs) => throw StateError('haptics'),
      )
      ..vibrate();
    expect(errors.length, equals(1));
  });
}
