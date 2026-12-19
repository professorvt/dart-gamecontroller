import 'dart:developer' as developer;

import 'types.dart';

class _Hooks {
  final List<void Function()> before = <void Function()>[];
  final List<void Function()> onButton = <void Function()>[];
  final List<void Function(StickValue)> onStick = <void Function(StickValue)>[];
  final List<void Function()> after = <void Function()>[];
}

/// The platform-neutral engine of one controller.
///
/// Hooks run synchronously inside [update]. An exception thrown by a hook is caught, reported through
/// [onError] and never stops the other hooks.
final class Gamepad {
  /// Creates a gamepad that is fed through [update] with raw snapshots.
  Gamepad(this.id, this.index, {this.source = GamepadSource.hardware});

  /// The display name.
  final String id;

  /// The unique index.
  final int index;

  /// The input source of this gamepad.
  final GamepadSource source;

  /// Receives exceptions thrown by hooks. The default logs through `dart:developer`.
  void Function(Object error, StackTrace stackTrace) onError =
      (Object error, StackTrace stackTrace) {
    developer.log(
      'A callback threw an exception',
      name: 'dart_gamecontroller',
      error: error,
      stackTrace: stackTrace,
    );
  };

  double _deadzone = 0.1;
  final List<int> _buttonMap = List<int>.generate(
    Button.values.length,
    (int i) => i,
  );
  AxisMap _axisMap = const AxisMap();
  final Map<Input, _Hooks> _hooks = <Input, _Hooks>{};
  final List<bool> _buttonStates = List<bool>.filled(
    Button.values.length,
    false,
  );
  final List<bool> _stickActive = <bool>[false, false];
  final List<bool> _virtualButtons = List<bool>.filled(
    Button.values.length,
    false,
  );
  final List<StickValue> _virtualSticks = <StickValue>[
    const StickValue(0, 0),
    const StickValue(0, 0),
  ];
  VibrationHandler? _vibration;

  /// Whether the virtual simulator drives this gamepad.
  bool get isSimulated => source == GamepadSource.simulated;

  /// Whether the host application feeds this gamepad.
  bool get isExternal => source == GamepadSource.external;

  bool get _usesNamedState => source != GamepadSource.hardware;

  @override
  String toString() => 'Gamepad(index: $index, id: $id)';

  /// Applies a custom button, axis and deadzone mapping.
  Gamepad setMapping(Mapping mapping) {
    mapping.buttons.forEach(
      (Button button, int rawIndex) => _buttonMap[button.index] = rawIndex,
    );
    if (mapping.axes != null) _axisMap = mapping.axes!;
    if (mapping.deadzone != null) _deadzone = mapping.deadzone!;
    return this;
  }

  /// Sets the function that performs vibration for this gamepad.
  Gamepad setVibrationHandler(VibrationHandler? handler) {
    _vibration = handler;
    return this;
  }

  /// Vibrates through the handler. Does nothing without one.
  Gamepad vibrate([double intensity = 0.5, int durationMs = 300]) {
    final VibrationHandler? handler = _vibration;
    if (handler != null) _safely(() => handler(intensity, durationMs));
    return this;
  }

  _Hooks _hooksFor(Input input) => _hooks.putIfAbsent(input, _Hooks.new);

  /// Registers a hook that fires once when the input becomes active.
  Gamepad before(Input input, void Function() callback) {
    _hooksFor(input).before.add(callback);
    return this;
  }

  /// Registers a hook that fires once when the input is released.
  Gamepad after(Input input, void Function() callback) {
    _hooksFor(input).after.add(callback);
    return this;
  }

  /// Registers a hook that fires on every update while the button is held.
  Gamepad onButton(Button button, void Function() callback) {
    _hooksFor(button).onButton.add(callback);
    return this;
  }

  /// Registers a hook that fires on every update while the stick is outside the deadzone.
  Gamepad onStick(Stick stick, void Function(StickValue value) callback) {
    _hooksFor(stick).onStick.add(callback);
    return this;
  }

  /// Removes one callback from an input, or every hook of the input when no callback is given.
  Gamepad off(Input input, [Object? callback]) {
    if (callback == null) {
      _hooks.remove(input);
      return this;
    }
    final _Hooks? hooks = _hooks[input];
    if (hooks != null) {
      hooks.before.removeWhere((void Function() hook) => hook == callback);
      hooks.onButton.removeWhere((void Function() hook) => hook == callback);
      hooks.onStick.removeWhere(
        (void Function(StickValue) hook) => hook == callback,
      );
      hooks.after.removeWhere((void Function() hook) => hook == callback);
    }
    return this;
  }

  void _safely(void Function() call) {
    try {
      call();
    } on Object catch (error, stackTrace) {
      onError(error, stackTrace);
    }
  }

  /// Sets a button of a simulated or external gamepad.
  Gamepad pressVirtualButton(Button button, {bool pressed = true}) {
    _virtualButtons[button.index] = pressed;
    return this;
  }

  /// Sets a stick of a simulated or external gamepad.
  Gamepad moveVirtualStick(Stick stick, double x, double y) {
    _virtualSticks[stick.index] = StickValue(x, y);
    return this;
  }

  /// Merges logical input into a simulated or external gamepad.
  Gamepad setNamedState(NamedState state) {
    state.buttons.forEach(
      (Button button, bool pressed) => _virtualButtons[button.index] = pressed,
    );
    if (state.leftStick != null)
      _virtualSticks[Stick.left.index] = state.leftStick!;
    if (state.rightStick != null)
      _virtualSticks[Stick.right.index] = state.rightStick!;
    return this;
  }

  /// Processes one frame. Hardware gamepads need a [snapshot]; simulated and external ones ignore it.
  void update([Snapshot? snapshot]) {
    for (final Button button in Button.values) {
      final int i = button.index;
      final bool pressed;
      if (_usesNamedState) {
        pressed = _virtualButtons[i];
      } else {
        final int raw = _buttonMap[i];
        pressed = snapshot != null &&
            raw >= 0 &&
            raw < snapshot.buttons.length &&
            snapshot.buttons[raw];
      }
      final bool was = _buttonStates[i];
      _buttonStates[i] = pressed;
      final _Hooks? hooks = _hooks[button];
      if (hooks == null) continue;
      if (pressed && !was) hooks.before.toList().forEach(_safely);
      if (pressed) hooks.onButton.toList().forEach(_safely);
      if (!pressed && was) hooks.after.toList().forEach(_safely);
    }

    double axis(int index) =>
        snapshot != null && index >= 0 && index < snapshot.axes.length
            ? snapshot.axes[index]
            : 0;
    if (_usesNamedState) {
      final StickValue left = _virtualSticks[0];
      final StickValue right = _virtualSticks[1];
      _processStick(Stick.left, left.x, left.y);
      _processStick(Stick.right, right.x, right.y);
    } else {
      _processStick(Stick.left, axis(_axisMap.leftX), axis(_axisMap.leftY));
      _processStick(Stick.right, axis(_axisMap.rightX), axis(_axisMap.rightY));
    }
  }

  double _filter(double value) =>
      value.abs() > _deadzone ? (value * 1000).roundToDouble() / 1000 : 0;

  void _processStick(Stick stick, double rawX, double rawY) {
    final StickValue value = StickValue(_filter(rawX), _filter(rawY));
    final bool moving = value.x != 0 || value.y != 0;
    final bool was = _stickActive[stick.index];
    _stickActive[stick.index] = moving;
    final _Hooks? hooks = _hooks[stick];
    if (hooks == null) return;
    if (moving && !was) hooks.before.toList().forEach(_safely);
    if (moving) {
      for (final void Function(StickValue) hook in hooks.onStick.toList()) {
        _safely(() => hook(value));
      }
    }
    if (!moving && was) hooks.after.toList().forEach(_safely);
  }

  /// Fires `after` hooks for every held button and active stick, then resets the input state.
  void releaseAll() {
    for (final Button button in Button.values) {
      if (!_buttonStates[button.index]) continue;
      _buttonStates[button.index] = false;
      _hooks[button]?.after.toList().forEach(_safely);
    }
    for (final Stick stick in Stick.values) {
      if (!_stickActive[stick.index]) continue;
      _stickActive[stick.index] = false;
      _hooks[stick]?.after.toList().forEach(_safely);
    }
    _virtualButtons.fillRange(0, _virtualButtons.length, false);
    _virtualSticks
      ..[0] = const StickValue(0, 0)
      ..[1] = const StickValue(0, 0);
  }
}
