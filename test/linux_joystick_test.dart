import 'dart:io';
import 'dart:typed_data';

import 'package:dart_gamecontroller/adapters/linux.dart';
import 'package:dart_gamecontroller/dart_gamecontroller.dart';
import 'package:test/test.dart';

Uint8List js(int value, int type, int number, {int time = 0}) {
  final ByteData data = ByteData(8)
    ..setUint32(0, time, Endian.little)
    ..setInt16(4, value, Endian.little)
    ..setUint8(6, type)
    ..setUint8(7, number);
  return data.buffer.asUint8List();
}

Future<void> eventually(bool Function() condition, String what) async {
  final DateTime deadline = DateTime.now().add(const Duration(seconds: 3));
  while (DateTime.now().isBefore(deadline)) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  throw StateError('timed out waiting for $what');
}

void main() {
  test('parseJsEvents keeps a partial remainder', () {
    final List<int> data = <int>[
      ...js(-5, 0x02, 3, time: 7),
      ...js(1, 0x01, 2),
      1,
      2,
      3,
    ];

    final (List<JsEvent> events, Uint8List rest) = parseJsEvents(data);

    expect(events.length, equals(2));
    expect(rest, equals(<int>[1, 2, 3]));
    expect(<int>[
      events[0].time,
      events[0].value,
      events[0].type,
      events[0].number,
    ], equals(<int>[7, -5, 0x02, 3]));
  });

  test('the Xbox layout maps to the standard layout', () {
    final JoystickState state = JoystickState();
    const List<(int, int, int)> input = <(int, int, int)>[
      (0x01, 0, 1), // A
      (0x01, 7, 1), // Start
      (0x01, 6, 1), // Back -> select
      (0x81, 9, 1), // L3, delivered as an init event
      (0x02, 0, 32767), // LX
      (0x02, 4, -32767), // RY
      (0x02, 2, 32767), // LT fully pressed
      (0x02, 5, -32767), // RT released
      (0x02, 7, -32767), // hat up
      (0x02, 6, 32767), // hat right
    ];
    for (final (int type, int number, int value) in input) {
      state.apply(JsEvent(time: 0, value: value, type: type, number: number));
    }

    final Snapshot snapshot = state.snapshot();
    bool pressed(Button b) => snapshot.buttons[b.index];
    for (final Button b in <Button>[
      Button.a,
      Button.start,
      Button.select,
      Button.l3,
      Button.l2,
      Button.up,
      Button.right,
    ]) {
      expect(pressed(b), isTrue, reason: '${b.name} should be pressed');
    }
    for (final Button b in <Button>[
      Button.b,
      Button.r2,
      Button.down,
      Button.left,
      Button.menu,
    ]) {
      expect(pressed(b), isFalse, reason: '${b.name} should not be pressed');
    }
    expect(snapshot.axes, equals(<double>[1, 0, 0, -1]));
  }, skip: false);

  test(
    'the adapter reads a FIFO device, names it and detects its removal',
    () async {
      final Directory root = Directory.systemTemp.createTempSync('dart-gc-');
      try {
        final Directory devices = Directory('${root.path}/input')..createSync();
        Directory('${root.path}/sys/js0/device').createSync(recursive: true);
        File('${root.path}/sys/js0/device/name')
            .writeAsStringSync('Fake Xbox Pad\n');
        final String fifo = '${devices.path}/js0';
        expect(Process.runSync('mkfifo', <String>[fifo]).exitCode, equals(0));

        final GamepadManager manager = GamepadManager(
          adapter: LinuxJoystickAdapter(
            deviceDir: devices.path,
            sysClassDir: '${root.path}/sys',
            rescanEvery: 1,
          ),
        );
        final Gamepad pad = manager.gamepad(0)!;
        expect(pad.id, equals('Fake Xbox Pad'));
        int pressed = 0;
        int moved = 0;
        pad
          ..before(Button.a, () => pressed++)
          ..onStick(Stick.left, (StickValue _) => moved++);

        final RandomAccessFile writer =
            await File(fifo).open(mode: FileMode.writeOnly);
        try {
          // A FIFO has no buffer to flush: the bytes are available to the reader as soon as they are written.
          await writer.writeFrom(<int>[
            ...js(1, 0x01, 0),
            ...js(32767, 0x02, 0),
          ]);
          await eventually(() {
            manager.poll();
            return pressed == 1 && moved > 0;
          }, 'the joystick events');
        } finally {
          await writer.close(); // end of stream means the device is gone
        }
        File(fifo).deleteSync();
        await eventually(() {
          manager.poll();
          return manager.gamepad(0) == null;
        }, 'the disconnect');
        manager.close();
      } finally {
        root.deleteSync(recursive: true);
      }
    },
    skip: !Platform.isLinux,
  );

  test('the adapter ignores a missing directory', () {
    final LinuxJoystickAdapter adapter = LinuxJoystickAdapter(
      deviceDir: '/nonexistent/dir',
    );
    final GamepadManager manager = GamepadManager(adapter: adapter)..poll();

    expect(manager.gamepads, isEmpty);
    expect(adapter.readSnapshot(0), isNull);
    adapter.vibrate(0, 1, 1);
    manager.close();
  });
}
