import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../manager.dart';
import '../types.dart';

const int _jsEventButton = 0x01;
const int _jsEventAxis = 0x02;
const int _jsEventInit = 0x80;
const int _jsEventSize = 8;

/// One event of the Linux joystick API.
final class JsEvent {
  /// Creates an event.
  const JsEvent({
    required this.time,
    required this.value,
    required this.type,
    required this.number,
  });

  /// Event timestamp in milliseconds.
  final int time;

  /// Button state or axis value.
  final int value;

  /// Event type (`0x01` button, `0x02` axis, `0x80` init flag).
  final int type;

  /// Button or axis number.
  final int number;
}

/// Decodes as many complete events as [data] holds and returns them with the unused remainder.
(List<JsEvent>, Uint8List) parseJsEvents(List<int> data) {
  final Uint8List bytes = Uint8List.fromList(data);
  final ByteData view = ByteData.sublistView(bytes);
  final int count = bytes.length ~/ _jsEventSize;
  final List<JsEvent> events = <JsEvent>[
    for (int i = 0; i < count; i++)
      JsEvent(
        time: view.getUint32(i * _jsEventSize, Endian.little),
        value: view.getInt16(i * _jsEventSize + 4, Endian.little),
        type: bytes[i * _jsEventSize + 6],
        number: bytes[i * _jsEventSize + 7],
      ),
  ];
  return (events, Uint8List.sublistView(bytes, count * _jsEventSize));
}

/// Accumulated joystick state in the common xpad (Xbox) numbering.
///
/// Buttons: 0 A, 1 B, 2 X, 3 Y, 4 LB, 5 RB, 6 Back, 7 Start, 8 Guide, 9 L3, 10 R3.
/// Axes: 0 LX, 1 LY, 2 LT, 3 RX, 4 RY, 5 RT, 6 hat X, 7 hat Y. Other controllers report other numbers; remap
/// them with `Gamepad.setMapping` or write your own adapter.
final class JoystickState {
  final List<bool> _buttons = List<bool>.filled(32, false);
  final List<double> _axes = List<double>.filled(16, 0);

  /// Updates the state with one event.
  void apply(JsEvent event) {
    final int kind = event.type & ~_jsEventInit;
    if (kind == _jsEventButton && event.number < _buttons.length) {
      _buttons[event.number] = event.value != 0;
    } else if (kind == _jsEventAxis && event.number < _axes.length) {
      _axes[event.number] = (event.value / 32767).clamp(-1.0, 1.0);
    }
  }

  /// Converts the state to the standard layout (button indexes 0 to 16, axes LX LY RX RY).
  Snapshot snapshot() {
    final List<bool> b = _buttons;
    final List<double> a = _axes;
    return Snapshot(
      buttons: <bool>[
        b[0], b[1], b[2], b[3], b[4], b[5],
        // xpad triggers rest at -1: more than half travel counts as pressed.
        a[2] > 0, a[5] > 0,
        b[6], b[7], b[9], b[10],
        a[7] < -0.5, a[7] > 0.5, a[6] < -0.5, a[6] > 0.5,
        b[8],
      ],
      axes: <double>[a[0], a[1], a[3], a[4]],
    );
  }
}

final class _Device {
  _Device(this.index, String path) {
    _subscription = File(path).openRead().listen(
      (List<int> chunk) {
        final (List<JsEvent> events, Uint8List rest) = parseJsEvents(<int>[
          ...pending,
          ...chunk,
        ]);
        pending = rest;
        events.forEach(state.apply);
      },
      onError: (Object _) => gone = true,
      onDone: () => gone = true,
      cancelOnError: true,
    );
  }

  final int index;
  final JoystickState state = JoystickState();
  Uint8List pending = Uint8List(0);
  bool gone = false;
  late final StreamSubscription<List<int>> _subscription;

  Future<void> close() => _subscription.cancel();
}

/// Reads `/dev/input/js*` devices (the Linux joystick API). Only available on native Linux platforms.
final class LinuxJoystickAdapter implements PlatformAdapter {
  /// Creates an adapter. [deviceDir] and [sysClassDir] can be changed for tests.
  LinuxJoystickAdapter({
    this.deviceDir = '/dev/input',
    this.sysClassDir = '/sys/class/input',
    this.rescanEvery = 60,
  });

  /// The directory that contains the `js*` devices.
  final String deviceDir;

  /// The directory used to look up device names.
  final String sysClassDir;

  /// The number of polls between device directory scans.
  final int rescanEvery;

  final Map<int, _Device> _devices = <int, _Device>{};
  int _polls = 0;
  static final RegExp _name = RegExp(r'^js(\d+)$');

  String _deviceName(int index) {
    try {
      final String name =
          File('$sysClassDir/js$index/device/name').readAsStringSync().trim();
      if (name.isNotEmpty) return name;
    } on FileSystemException {
      // Fall back to a generic name.
    }
    return 'Linux Joystick $index';
  }

  List<AdapterEvent> _scan() {
    final Directory directory = Directory(deviceDir);
    if (!directory.existsSync()) return const <AdapterEvent>[];
    final List<AdapterEvent> events = <AdapterEvent>[];
    final List<FileSystemEntity> entries = directory.listSync()
      ..sort(
        (FileSystemEntity a, FileSystemEntity b) => a.path.compareTo(b.path),
      );
    for (final FileSystemEntity entry in entries) {
      final String name =
          entry.uri.pathSegments.where((String s) => s.isNotEmpty).last;
      final RegExpMatch? match = _name.firstMatch(name);
      if (match == null) continue;
      final int index = int.parse(match.group(1)!);
      if (_devices.containsKey(index)) continue;
      final _Device device = _Device(index, entry.path);
      _devices[index] = device;
      events.add(AdapterConnected(GamepadInfo(_deviceName(index), index)));
    }
    return events;
  }

  @override
  List<AdapterEvent> attach() => _scan();

  @override
  List<AdapterEvent> poll() {
    final List<AdapterEvent> events = <AdapterEvent>[];
    final List<int> gone = _devices.values
        .where((_Device d) => d.gone)
        .map((_Device d) => d.index)
        .toList();
    for (final int index in gone) {
      unawaited(_devices.remove(index)?.close());
      events.add(AdapterDisconnected(index));
    }
    _polls++;
    if (rescanEvery > 0 && _polls % rescanEvery == 0) events.addAll(_scan());
    return events;
  }

  @override
  Snapshot? readSnapshot(int index) => _devices[index]?.state.snapshot();

  @override
  void vibrate(int index, double intensity, int durationMs) {
    // The Linux joystick API has no force feedback.
  }

  @override
  void detach() {
    for (final _Device device in _devices.values) {
      unawaited(device.close());
    }
    _devices.clear();
  }
}
