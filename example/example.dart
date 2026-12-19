// Runs without a controller: connects a virtual gamepad and drives it with the keyboard simulator.
// ignore_for_file: avoid_print
import 'package:dart_gamecontroller/dart_gamecontroller.dart';

void main() {
  final GamepadManager manager = GamepadManager();
  final Gamepad pad = manager.simulateConnect('Test Pad');

  pad
    ..before(Button.a, () => print('A pressed'))
    ..after(Button.a, () => print('A released'))
    ..onStick(
      Stick.left,
      (StickValue value) => print(
        'left stick ${value.x.toStringAsFixed(3)} ${value.y.toStringAsFixed(3)}',
      ),
    );

  final KeyboardSimulator keyboard = KeyboardSimulator(pad);
  keyboard
    ..keyDown('KeyZ')
    ..keyDown('KeyW');
  manager.poll();
  keyboard.releaseAll();
  manager.poll();
  manager.close();
}
