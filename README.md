# dart_gamecontroller

Zero-dependency gamepad library for Dart and Flutter with a platform-neutral state engine: chainable `before` / `onButton` / `onStick` / `after` hooks for **17 buttons** and **two analog sticks**, deadzone filtering, PS2 and PS3 remapping, an external input bridge and a hardware-free virtual simulator.

```yaml
dependencies:
  dart_gamecontroller: ^0.1.0
```

Requires Dart 3. There are no dependencies besides the SDK. The core library is pure Dart, so it works in Flutter on Android, iOS, desktop and the web.

## Quick start

```dart
import 'package:dart_gamecontroller/dart_gamecontroller.dart';

void main() {
  final GamepadManager manager = GamepadManager();
  final Gamepad pad = manager.simulateConnect('Test Pad');

  pad
    ..before(Button.a, () => print('A pressed'))
    ..after(Button.a, () => print('A released'))
    ..onStick(Stick.left, (StickValue value) => print('left stick ${value.x} ${value.y}'));

  pad.pressVirtualButton(Button.a);
  manager.poll();
}
```

Call `manager.poll()` from your own loop, or use `manager.start()` to poll on a timer (`stop()` and `close()` end it). Hook order for a button: `before` fires once when it is pressed, `onButton` fires on every update while it is held, and `after` fires once when it is released. A stick behaves the same way, where "pressed" means it moved outside the deadzone. An exception inside a hook is reported through `Gamepad.onError` and never stops the other hooks.

## Flutter: feed input from your own source

Flutter has no built-in gamepad API, so feed the library from your platform channel, a plugin or keyboard events:

```dart
final GamepadManager manager = GamepadManager();
final Gamepad pad = manager.createExternalGamepad(id: 'My Bridge');

pad.before(Button.a, () => print('jump'));

// Called from your platform channel, plugin or key handler:
manager.pushExternalState(pad, const NamedState(buttons: <Button, bool>{Button.a: true}));
```

Omitted buttons and sticks keep their previous value. While `start()` is running, hooks fire on the next tick; otherwise they fire immediately. For web or desktop keyboards, `KeyboardSimulator(pad)` translates DOM-style key codes (`keyDown('KeyZ')`, the `code` of a web keyboard event) into input.

| Key | Control |
| :--- | :--- |
| `W` `A` `S` `D` | Left stick (two keys give a normalized diagonal) |
| Arrow keys | D-Pad |
| `Z` `X` `C` `V` | `a` `b` `x` `y` |
| `Q` `E` | `l1` `r1` |
| `1` `3` | `l2` `r2` |
| `F` `G` | `l3` `r3` |
| Right Shift, Enter, Escape | `select`, `start`, `menu` |

## PS2 and PS3 USB adapters

Adapters in DirectInput mode usually report a non-standard layout. Remap it once:

```dart
pad.setMapping(
  const Mapping(
    buttons: <Button, int>{Button.a: 2, Button.b: 1}, // logical button -> raw index
    axes: AxisMap(leftX: 0, leftY: 1, rightX: 5, rightY: 4),
    deadzone: 0.15,
  ),
);
```

## Platform support

| Platform | Adapter | Notes |
| :--- | :--- | :--- |
| Linux (native Dart) | `package:dart_gamecontroller/adapters/linux.dart`, `LinuxJoystickAdapter` | Xbox (xpad) numbering. Other controllers need `setMapping` or your own adapter. |
| Windows (native Dart) | `package:dart_gamecontroller/adapters/xinput.dart`, `XInputAdapter` | Up to four Xbox-compatible controllers with vibration, through `dart:ffi`. |
| Flutter, web, macOS, others | none built in | Use the external bridge or the simulator, or implement `PlatformAdapter`. |

```dart
import 'package:dart_gamecontroller/adapters/linux.dart';

final GamepadManager manager = GamepadManager(adapter: LinuxJoystickAdapter());
```

The adapters import `dart:io` and `dart:ffi`, which is why they live in separate libraries: the main library stays web-safe. The Linux adapter is tested with synthetic joystick events through a FIFO, and the Windows adapter with pure conversion tests plus a smoke test on a Windows runner. Neither is tested with a physical controller. The connection type (USB, Bluetooth) is invisible to the library: any controller the operating system exposes as a gamepad works.

## API summary

| Class | Members |
| :--- | :--- |
| `GamepadManager` | `onConnect` (also replayed for connected gamepads), `onDisconnect`, `gamepad`, `gamepads`, `createExternalGamepad`, `pushExternalState`, `removeExternalGamepad`, `simulateConnect`, `simulateDisconnect`, `poll`, `start`, `stop`, `close` |
| `Gamepad` | `before`, `onButton`, `onStick`, `after`, `off`, `setMapping`, `vibrate`, `setVibrationHandler`, `pressVirtualButton`, `moveVirtualStick`, `setNamedState`, `releaseAll`, `update`, `onError` |
| `PlatformAdapter` | `attach`, `poll`, `readSnapshot`, `vibrate`, `detach` |

## License

ISC. See the [LICENSE](./LICENSE) file.
