/// A button or an analog stick.
abstract interface class Input {}

/// The 17 buttons. The declaration order is the evaluation order and the default raw index
/// (W3C standard layout).
enum Button implements Input {
  /// Bottom face button (Cross).
  a,

  /// Right face button (Circle).
  b,

  /// Left face button (Square).
  x,

  /// Top face button (Triangle).
  y,

  /// Left shoulder.
  l1,

  /// Right shoulder.
  r1,

  /// Left trigger.
  l2,

  /// Right trigger.
  r2,

  /// Select, Back or Share.
  select,

  /// Start or Options.
  start,

  /// Left stick click.
  l3,

  /// Right stick click.
  r3,

  /// D-Pad up.
  up,

  /// D-Pad down.
  down,

  /// D-Pad left.
  left,

  /// D-Pad right.
  right,

  /// Guide, Home or PS button.
  menu,
}

/// An analog stick.
enum Stick implements Input {
  /// The left stick.
  left,

  /// The right stick.
  right,
}

/// The filtered position of a stick. Up is negative [y], like the W3C Gamepad API.
final class StickValue {
  /// Creates a stick position.
  const StickValue(this.x, this.y);

  /// Horizontal position, -1.0 to 1.0.
  final double x;

  /// Vertical position, -1.0 to 1.0.
  final double y;

  @override
  bool operator ==(Object other) =>
      other is StickValue && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'StickValue($x, $y)';
}

/// A platform-neutral raw input frame. Indexes follow the gamepad's button and axis mapping.
final class Snapshot {
  /// Creates a snapshot.
  const Snapshot({this.buttons = const <bool>[], this.axes = const <double>[]});

  /// Pressed states.
  final List<bool> buttons;

  /// Axis values.
  final List<double> axes;
}

/// Maps the logical sticks to raw axis indexes.
final class AxisMap {
  /// Creates an axis map. The defaults follow the W3C standard layout.
  const AxisMap({
    this.leftX = 0,
    this.leftY = 1,
    this.rightX = 2,
    this.rightY = 3,
  });

  /// Raw index of the left stick X axis.
  final int leftX;

  /// Raw index of the left stick Y axis.
  final int leftY;

  /// Raw index of the right stick X axis.
  final int rightX;

  /// Raw index of the right stick Y axis.
  final int rightY;
}

/// Customizes how raw snapshots are interpreted (for example PS2 and PS3 USB adapters).
final class Mapping {
  /// Creates a mapping.
  const Mapping({
    this.buttons = const <Button, int>{},
    this.axes,
    this.deadzone,
  });

  /// Overrides the raw index of logical buttons.
  final Map<Button, int> buttons;

  /// Replaces the axis map.
  final AxisMap? axes;

  /// Replaces the per-axis deadzone.
  final double? deadzone;
}

/// Logical input for simulated and external gamepads. Omitted values keep their previous state.
final class NamedState {
  /// Creates a state update.
  const NamedState({
    this.buttons = const <Button, bool>{},
    this.leftStick,
    this.rightStick,
  });

  /// Button states to change.
  final Map<Button, bool> buttons;

  /// New left stick position.
  final StickValue? leftStick;

  /// New right stick position.
  final StickValue? rightStick;
}

/// The identity an adapter reports for a connected gamepad.
final class GamepadInfo {
  /// Creates an identity.
  const GamepadInfo(this.id, this.index);

  /// Display name.
  final String id;

  /// Unique index.
  final int index;
}

/// Performs the actual vibration of a gamepad.
typedef VibrationHandler = void Function(double intensity, int durationMs);

/// Which input source feeds a gamepad.
enum GamepadSource {
  /// Raw snapshots from a platform adapter.
  hardware,

  /// The virtual simulator.
  simulated,

  /// The host application through the external bridge.
  external,
}
