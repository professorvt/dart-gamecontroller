import 'dart:async';

import 'gamepad.dart';
import 'types.dart';

const int _simulatedIndex = 99;
const int _externalIndexStart = 100;

/// What a [PlatformAdapter] reports to the manager.
sealed class AdapterEvent {
  /// Creates an event.
  const AdapterEvent();
}

/// A hardware gamepad appeared.
final class AdapterConnected extends AdapterEvent {
  /// Creates the event.
  const AdapterConnected(this.info);

  /// The identity of the new gamepad.
  final GamepadInfo info;
}

/// The hardware gamepad with [index] disappeared.
final class AdapterDisconnected extends AdapterEvent {
  /// Creates the event.
  const AdapterDisconnected(this.index);

  /// The index of the removed gamepad.
  final int index;
}

/// Connects the platform-neutral core to a concrete input source.
abstract interface class PlatformAdapter {
  /// Starts discovery and returns the gamepads that are already present.
  List<AdapterEvent> attach();

  /// Refreshes state and returns connects and disconnects. Called on every [GamepadManager.poll].
  List<AdapterEvent> poll();

  /// Returns the latest raw input of a connected hardware gamepad.
  Snapshot? readSnapshot(int index);

  /// Plays a vibration effect on a connected hardware gamepad.
  void vibrate(int index, double intensity, int durationMs);

  /// Stops discovery and releases the devices.
  void detach();
}

/// Receives a connected or disconnected [Gamepad].
typedef GamepadListener = void Function(Gamepad pad);

/// The registry and polling loop of all gamepads.
final class GamepadManager {
  /// Creates a manager. Without an [adapter] only simulated and external gamepads exist.
  GamepadManager({PlatformAdapter? adapter}) : _adapter = adapter {
    _handleEvents(adapter?.attach() ?? const <AdapterEvent>[]);
  }

  final PlatformAdapter? _adapter;
  final Map<int, Gamepad> _pads = <int, Gamepad>{};
  final List<GamepadListener> _connect = <GamepadListener>[];
  final List<GamepadListener> _disconnect = <GamepadListener>[];
  Timer? _timer;

  void _notify(List<GamepadListener> listeners, Gamepad pad) {
    for (final GamepadListener listener in listeners.toList()) {
      try {
        listener(pad);
      } on Object catch (error, stackTrace) {
        pad.onError(error, stackTrace);
      }
    }
  }

  void _handleEvents(List<AdapterEvent> events) {
    for (final AdapterEvent event in events) {
      switch (event) {
        case AdapterConnected(:final GamepadInfo info):
          if (_pads.containsKey(info.index)) continue;
          final Gamepad pad = Gamepad(info.id, info.index);
          final PlatformAdapter? adapter = _adapter;
          if (adapter != null) {
            pad.setVibrationHandler(
              (double intensity, int durationMs) =>
                  adapter.vibrate(info.index, intensity, durationMs),
            );
          }
          _pads[info.index] = pad;
          _notify(_connect, pad);
        case AdapterDisconnected(:final int index):
          _removePad(index);
      }
    }
  }

  bool _removePad(int index) {
    final Gamepad? pad = _pads.remove(index);
    if (pad == null) return false;
    pad.releaseAll();
    _notify(_disconnect, pad);
    return true;
  }

  /// Registers a connect listener. It is also called immediately for gamepads that are already connected.
  /// Returns a function that removes the listener.
  void Function() onConnect(GamepadListener listener) {
    _connect.add(listener);
    for (final Gamepad pad in gamepads) {
      _notify(<GamepadListener>[listener], pad);
    }
    return () => _connect.remove(listener);
  }

  /// Registers a disconnect listener. Returns a function that removes the listener.
  void Function() onDisconnect(GamepadListener listener) {
    _disconnect.add(listener);
    return () => _disconnect.remove(listener);
  }

  /// Returns the gamepad with the given [index], or `null`.
  Gamepad? gamepad(int index) => _pads[index];

  /// All connected gamepads ordered by index.
  List<Gamepad> get gamepads =>
      (_pads.keys.toList()..sort()).map((int i) => _pads[i]!).toList();

  /// Registers a gamepad that your application feeds with [pushExternalState].
  Gamepad createExternalGamepad({
    String? id,
    int? index,
    double? deadzone,
    VibrationHandler? onVibrate,
  }) {
    int slot;
    if (index == null) {
      slot = _externalIndexStart;
      while (_pads.containsKey(slot)) {
        slot++;
      }
    } else if (index < 0) {
      throw ArgumentError.value(index, 'index', 'must not be negative');
    } else if (_pads.containsKey(index)) {
      throw StateError('A gamepad with index $index is already registered.');
    } else {
      slot = index;
    }
    final Gamepad pad = Gamepad(
      id ?? 'External Gamepad $slot',
      slot,
      source: GamepadSource.external,
    );
    if (deadzone != null) pad.setMapping(Mapping(deadzone: deadzone));
    if (onVibrate != null) pad.setVibrationHandler(onVibrate);
    _pads[slot] = pad;
    _notify(_connect, pad);
    return pad;
  }

  /// Merges logical input into an external gamepad. While the polling timer runs the hooks fire on its next
  /// tick; otherwise they fire immediately. Returns `false` when [pad] is not a registered external gamepad.
  bool pushExternalState(Gamepad pad, NamedState state) {
    if (!pad.isExternal || !identical(_pads[pad.index], pad)) return false;
    pad.setNamedState(state);
    if (!isRunning) pad.update();
    return true;
  }

  /// Releases held inputs, disconnects an external gamepad and notifies the listeners.
  bool removeExternalGamepad(Gamepad pad) {
    if (!pad.isExternal || !identical(_pads[pad.index], pad)) return false;
    return _removePad(pad.index);
  }

  /// Connects a virtual gamepad (index 99), replacing a previous one.
  Gamepad simulateConnect([String name = 'Virtual Gamepad']) {
    simulateDisconnect();
    final Gamepad pad = Gamepad(
      name,
      _simulatedIndex,
      source: GamepadSource.simulated,
    );
    _pads[_simulatedIndex] = pad;
    _notify(_connect, pad);
    return pad;
  }

  /// Removes the virtual gamepad.
  void simulateDisconnect() {
    if (_pads[_simulatedIndex]?.isSimulated ?? false)
      _removePad(_simulatedIndex);
  }

  /// Runs one update of every gamepad. Call it from your loop, or use [start].
  void poll() {
    _handleEvents(_adapter?.poll() ?? const <AdapterEvent>[]);
    for (final Gamepad pad in gamepads) {
      if (pad.source == GamepadSource.hardware) {
        final Snapshot? snapshot = _adapter?.readSnapshot(pad.index);
        if (snapshot != null) pad.update(snapshot);
      } else {
        pad.update();
      }
    }
  }

  /// Whether the polling timer is running.
  bool get isRunning => _timer != null;

  /// Runs [poll] on a timer until [stop] or [close].
  void start({Duration interval = const Duration(milliseconds: 16)}) {
    if (interval <= Duration.zero)
      throw ArgumentError.value(interval, 'interval', 'must be positive');
    _timer ??= Timer.periodic(interval, (Timer _) => poll());
  }

  /// Stops the polling timer.
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Stops polling, detaches the adapter and silently drops every gamepad and listener.
  void close() {
    stop();
    _adapter?.detach();
    for (final Gamepad pad in gamepads) {
      pad.releaseAll();
    }
    _pads.clear();
    _connect.clear();
    _disconnect.clear();
  }
}
