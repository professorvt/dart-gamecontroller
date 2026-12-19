import 'dart:math' as math;

import 'gamepad.dart';
import 'types.dart';

const Map<String, Button> _keyMap = <String, Button>{
  'ArrowUp': Button.up,
  'ArrowDown': Button.down,
  'ArrowLeft': Button.left,
  'ArrowRight': Button.right,
  'KeyZ': Button.a,
  'KeyX': Button.b,
  'KeyC': Button.x,
  'KeyV': Button.y,
  'KeyQ': Button.l1,
  'KeyE': Button.r1,
  'Digit1': Button.l2,
  'Digit3': Button.r2,
  'KeyF': Button.l3,
  'KeyG': Button.r3,
  'ShiftRight': Button.select,
  'Enter': Button.start,
  'Escape': Button.menu,
};

const Set<String> _stickKeys = <String>{'KeyW', 'KeyA', 'KeyS', 'KeyD'};

/// Translates DOM-style key codes into input of a simulated or external gamepad.
///
/// Your application delivers the key events (for example the `code` of a web keyboard event); the
/// simulator only translates them.
final class KeyboardSimulator {
  /// Creates a simulator for a simulated or external [pad].
  KeyboardSimulator(this.pad);

  /// The gamepad that is driven.
  final Gamepad pad;

  final Set<String> _held = <String>{};

  /// Handles a key press and reports whether the key is mapped.
  bool keyDown(String code) {
    final Button? button = _keyMap[code];
    if (button != null) {
      pad.pressVirtualButton(button);
      return true;
    }
    if (_stickKeys.contains(code)) {
      _held.add(code);
      _updateStick();
      return true;
    }
    return false;
  }

  /// Handles a key release and reports whether the key is mapped.
  bool keyUp(String code) {
    final Button? button = _keyMap[code];
    if (button != null) {
      pad.pressVirtualButton(button, pressed: false);
      return true;
    }
    if (_stickKeys.contains(code)) {
      _held.remove(code);
      _updateStick();
      return true;
    }
    return false;
  }

  /// Releases every simulated key, for example when your window loses focus.
  void releaseAll() {
    for (final Button button in _keyMap.values) {
      pad.pressVirtualButton(button, pressed: false);
    }
    _held.clear();
    _updateStick();
  }

  void _updateStick() {
    double axis(String positive, String negative) =>
        (_held.contains(positive) ? 1.0 : 0.0) -
        (_held.contains(negative) ? 1.0 : 0.0);
    double x = axis('KeyD', 'KeyA');
    double y = axis('KeyS', 'KeyW');
    if (x != 0 && y != 0) {
      x *= math.sqrt1_2;
      y *= math.sqrt1_2;
    }
    pad.moveVirtualStick(Stick.left, x, y);
  }
}
