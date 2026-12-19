import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:dart_gamecontroller/adapters/xinput.dart';
import 'package:dart_gamecontroller/dart_gamecontroller.dart';
import 'package:test/test.dart';

void main() {
  group('every XInput button maps to exactly one standard button', () {
    final Map<int, Button> cases = <int, Button>{
      xinputA: Button.a,
      xinputB: Button.b,
      xinputX: Button.x,
      xinputY: Button.y,
      xinputLeftShoulder: Button.l1,
      xinputRightShoulder: Button.r1,
      xinputBack: Button.select,
      xinputStart: Button.start,
      xinputLeftThumb: Button.l3,
      xinputRightThumb: Button.r3,
      xinputDpadUp: Button.up,
      xinputDpadDown: Button.down,
      xinputDpadLeft: Button.left,
      xinputDpadRight: Button.right,
    };
    cases.forEach((int mask, Button expected) {
      test(expected.name, () {
        final Snapshot snapshot = xinputToSnapshot(
          XInputGamepadState(buttons: mask),
        );
        final List<Button> pressed = Button.values
            .where((Button b) => snapshot.buttons[b.index])
            .toList();
        expect(pressed, equals(<Button>[expected]));
      });
    });
  });

  test('triggers, thumbs and the guide button', () {
    final Snapshot snapshot = xinputToSnapshot(
      const XInputGamepadState(
        leftTrigger: 30,
        rightTrigger: 29,
        thumbLX: 32767,
        thumbLY: 32767,
        thumbRX: -32768,
        thumbRY: -32768,
      ),
    );
    expect(snapshot.buttons[Button.l2.index], isTrue);
    expect(snapshot.buttons[Button.r2.index], isFalse);
    expect(
      snapshot.buttons[Button.menu.index],
      isFalse,
      reason: 'XInputGetState does not report Guide',
    );
    expect(snapshot.axes, equals(<double>[1, -1, -1, 1]));
  });

  test('decodeXInputState reads the 16-byte XINPUT_STATE layout', () {
    final ByteData data = ByteData(16)
      ..setUint32(0, 7, Endian.little)
      ..setUint16(4, xinputA | xinputDpadUp, Endian.little)
      ..setUint8(6, 200)
      ..setUint8(7, 10)
      ..setInt16(8, -1234, Endian.little)
      ..setInt16(10, 4321, Endian.little)
      ..setInt16(12, 32767, Endian.little)
      ..setInt16(14, -32768, Endian.little);

    final XInputGamepadState state = decodeXInputState(
      data.buffer.asUint8List(),
    );

    expect(state.buttons, equals(xinputA | xinputDpadUp));
    expect(<int>[
      state.leftTrigger,
      state.rightTrigger,
    ], equals(<int>[200, 10]));
    expect(<int>[
      state.thumbLX,
      state.thumbLY,
      state.thumbRX,
      state.thumbRY,
    ], equals(<int>[-1234, 4321, 32767, -32768]));
  });

  test('the adapter is unavailable off Windows', () {
    expect(XInputAdapter.new, throwsA(isA<UnsupportedError>()));
  }, skip: Platform.isWindows);

  test('the adapter loads and polls on Windows', () {
    final XInputAdapter adapter = XInputAdapter();
    final GamepadManager manager = GamepadManager(adapter: adapter)..poll();
    adapter.vibrate(0, 0.5, 10);
    expect(adapter.readSnapshot(7), isNull);
    manager.close();
  }, skip: !Platform.isWindows);
}
