import 'package:dart_gamecontroller/dart_gamecontroller.dart';
import 'package:test/test.dart';

Gamepad simulated() => Gamepad('sim', 99, source: GamepadSource.simulated);

void main() {
  test('a diagonal is normalised and releasing one key keeps the other', () {
    final Gamepad pad = simulated();
    final KeyboardSimulator keyboard = KeyboardSimulator(pad);
    final List<StickValue> values = <StickValue>[];
    pad.onStick(Stick.left, values.add);

    keyboard
      ..keyDown('KeyW')
      ..keyDown('KeyD');
    pad.update();
    expect(values.last.x, closeTo(0.707, 0.0005));
    expect(values.last.y, closeTo(-0.707, 0.0005));

    keyboard.keyUp('KeyW');
    pad.update();
    expect(values.last, equals(const StickValue(1, 0)));
  });

  test('opposite keys cancel', () {
    final Gamepad pad = simulated();
    final KeyboardSimulator keyboard = KeyboardSimulator(pad);
    final List<StickValue> values = <StickValue>[];
    pad.onStick(Stick.left, values.add);

    keyboard
      ..keyDown('KeyA')
      ..keyDown('KeyD');
    pad.update();

    expect(values, isEmpty);
  });

  test('buttons and unmapped keys', () {
    final Gamepad pad = simulated();
    final KeyboardSimulator keyboard = KeyboardSimulator(pad);
    final List<String> log = <String>[];
    pad
      ..before(Button.a, () => log.add('before'))
      ..after(Button.a, () => log.add('after'));

    expect(keyboard.keyDown('KeyZ'), isTrue);
    expect(keyboard.keyDown('KeyP'), isFalse);
    expect(keyboard.keyUp('KeyP'), isFalse);
    pad.update();
    keyboard.keyUp('KeyZ');
    pad.update();

    expect(log, equals(<String>['before', 'after']));
  });

  test('releaseAll releases buttons and the stick', () {
    final Gamepad pad = simulated();
    final KeyboardSimulator keyboard = KeyboardSimulator(pad);
    final List<String> log = <String>[];
    pad
      ..after(Button.a, () => log.add('button'))
      ..after(Stick.left, () => log.add('stick'));
    keyboard
      ..keyDown('KeyZ')
      ..keyDown('KeyW');
    pad.update();

    keyboard.releaseAll();
    pad.update();

    expect(log.length, equals(2));
    expect(log.contains('button'), isTrue);
    expect(log.contains('stick'), isTrue);
  });
}
