/// A zero-dependency gamepad library with a platform-neutral state engine.
///
/// It offers before/on/after hooks for 17 buttons and two analog sticks, deadzone filtering, custom button
/// and axis remapping, an external input bridge, a hardware-free virtual simulator and a key-code driven
/// keyboard simulator. This library is pure Dart and works in Flutter on every platform, including the web.
/// Operating system adapters live in `package:dart_gamecontroller/adapters/linux.dart` and
/// `package:dart_gamecontroller/adapters/xinput.dart` because they need `dart:io` and `dart:ffi`.
library;

export 'src/gamepad.dart' show Gamepad;
export 'src/keyboard.dart' show KeyboardSimulator;
export 'src/manager.dart'
    show
        AdapterConnected,
        AdapterDisconnected,
        AdapterEvent,
        GamepadListener,
        GamepadManager,
        PlatformAdapter;
export 'src/types.dart'
    show
        AxisMap,
        Button,
        GamepadInfo,
        GamepadSource,
        Input,
        Mapping,
        NamedState,
        Snapshot,
        Stick,
        StickValue,
        VibrationHandler;
