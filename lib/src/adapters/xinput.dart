import 'dart:async';
import 'dart:ffi';
import 'dart:io' show Platform;
import 'dart:typed_data';

import '../manager.dart';
import '../types.dart';

/// D-Pad up.
const int xinputDpadUp = 0x0001;

/// D-Pad down.
const int xinputDpadDown = 0x0002;

/// D-Pad left.
const int xinputDpadLeft = 0x0004;

/// D-Pad right.
const int xinputDpadRight = 0x0008;

/// Start.
const int xinputStart = 0x0010;

/// Back.
const int xinputBack = 0x0020;

/// Left stick click.
const int xinputLeftThumb = 0x0040;

/// Right stick click.
const int xinputRightThumb = 0x0080;

/// Left shoulder.
const int xinputLeftShoulder = 0x0100;

/// Right shoulder.
const int xinputRightShoulder = 0x0200;

/// A.
const int xinputA = 0x1000;

/// B.
const int xinputB = 0x2000;

/// X.
const int xinputX = 0x4000;

/// Y.
const int xinputY = 0x8000;

/// `XINPUT_GAMEPAD_TRIGGER_THRESHOLD` from `xinput.h`.
const int xinputTriggerThreshold = 30;

const int _maxControllers = 4;

/// Mirrors the `XINPUT_GAMEPAD` structure of Windows.
final class XInputGamepadState {
  /// Creates a state.
  const XInputGamepadState({
    this.buttons = 0,
    this.leftTrigger = 0,
    this.rightTrigger = 0,
    this.thumbLX = 0,
    this.thumbLY = 0,
    this.thumbRX = 0,
    this.thumbRY = 0,
  });

  /// Button bit mask.
  final int buttons;

  /// Left trigger, 0 to 255.
  final int leftTrigger;

  /// Right trigger, 0 to 255.
  final int rightTrigger;

  /// Left stick X.
  final int thumbLX;

  /// Left stick Y (positive is up).
  final int thumbLY;

  /// Right stick X.
  final int thumbRX;

  /// Right stick Y (positive is up).
  final int thumbRY;
}

double _thumb(int value) => value / 32767 < -1 ? -1 : value / 32767;

/// Converts an XInput state to the standard layout. XInput reports up as positive Y, so the Y axes are inverted
/// to match the W3C convention (up is negative).
Snapshot xinputToSnapshot(XInputGamepadState pad) {
  bool has(int mask) => pad.buttons & mask != 0;
  return Snapshot(
    buttons: <bool>[
      has(xinputA),
      has(xinputB),
      has(xinputX),
      has(xinputY),
      has(xinputLeftShoulder),
      has(xinputRightShoulder),
      pad.leftTrigger >= xinputTriggerThreshold,
      pad.rightTrigger >= xinputTriggerThreshold,
      has(xinputBack),
      has(xinputStart),
      has(xinputLeftThumb),
      has(xinputRightThumb),
      has(xinputDpadUp),
      has(xinputDpadDown),
      has(xinputDpadLeft),
      has(xinputDpadRight),
      false, // XInputGetState does not report the Guide button.
    ],
    axes: <double>[
      _thumb(pad.thumbLX),
      -_thumb(pad.thumbLY),
      _thumb(pad.thumbRX),
      -_thumb(pad.thumbRY),
    ],
  );
}

/// Decodes the 16 bytes of an `XINPUT_STATE` (packet number, then the gamepad).
XInputGamepadState decodeXInputState(Uint8List bytes) {
  final ByteData view = ByteData.sublistView(bytes);
  return XInputGamepadState(
    buttons: view.getUint16(4, Endian.little),
    leftTrigger: bytes[6],
    rightTrigger: bytes[7],
    thumbLX: view.getInt16(8, Endian.little),
    thumbLY: view.getInt16(10, Endian.little),
    thumbRX: view.getInt16(12, Endian.little),
    thumbRY: view.getInt16(14, Endian.little),
  );
}

typedef _GetStateNative = Uint32 Function(Uint32, Pointer<Uint8>);
typedef _GetState = int Function(int, Pointer<Uint8>);
typedef _AllocNative = Pointer<Uint8> Function(Uint32, IntPtr);
typedef _Alloc = Pointer<Uint8> Function(int, int);
typedef _FreeNative = Pointer<Void> Function(Pointer<Uint8>);
typedef _Free = Pointer<Void> Function(Pointer<Uint8>);

/// Reads up to four Xbox-compatible controllers through `xinput1_4.dll`. Only available on Windows.
final class XInputAdapter implements PlatformAdapter {
  /// Loads `xinput1_4.dll`. Throws [UnsupportedError] off Windows and an [ArgumentError] when the library is
  /// not available.
  XInputAdapter() {
    if (!Platform.isWindows)
      throw UnsupportedError('XInput is only available on Windows.');
    final DynamicLibrary xinput = DynamicLibrary.open('xinput1_4.dll');
    final DynamicLibrary kernel = DynamicLibrary.open('kernel32.dll');
    _getState = xinput.lookupFunction<_GetStateNative, _GetState>(
      'XInputGetState',
    );
    _setState = xinput.lookupFunction<_GetStateNative, _GetState>(
      'XInputSetState',
    );
    _free = kernel.lookupFunction<_FreeNative, _Free>('LocalFree');
    final _Alloc alloc = kernel.lookupFunction<_AllocNative, _Alloc>(
      'LocalAlloc',
    );
    _stateBuffer = alloc(0x40, 16); // LPTR: fixed and zero-initialised
    _vibrationBuffer = alloc(0x40, 4);
  }

  late final _GetState _getState;
  late final _GetState _setState;
  late final _Free _free;
  late final Pointer<Uint8> _stateBuffer;
  late final Pointer<Uint8> _vibrationBuffer;
  final List<bool> _connected = List<bool>.filled(_maxControllers, false);
  final List<Snapshot?> _snapshots = List<Snapshot?>.filled(
    _maxControllers,
    null,
  );

  @override
  List<AdapterEvent> attach() => poll();

  @override
  List<AdapterEvent> poll() {
    final List<AdapterEvent> events = <AdapterEvent>[];
    for (int index = 0; index < _maxControllers; index++) {
      final bool ok = _getState(index, _stateBuffer) == 0;
      if (ok) {
        _snapshots[index] = xinputToSnapshot(
          decodeXInputState(Uint8List.fromList(_stateBuffer.asTypedList(16))),
        );
      }
      if (ok != _connected[index]) {
        _connected[index] = ok;
        events.add(
          ok
              ? AdapterConnected(GamepadInfo('XInput Controller', index))
              : AdapterDisconnected(index),
        );
      }
    }
    return events;
  }

  @override
  Snapshot? readSnapshot(int index) =>
      index >= 0 && index < _maxControllers && _connected[index]
          ? _snapshots[index]
          : null;

  @override
  void vibrate(int index, double intensity, int durationMs) {
    if (index < 0 || index >= _maxControllers) return;
    final int speed = (intensity.clamp(0.0, 1.0) * 65535).toInt();
    void apply(int value) {
      _vibrationBuffer
          .asTypedList(4)
          .buffer
          .asByteData(_vibrationBuffer.asTypedList(4).offsetInBytes, 4)
        ..setUint16(0, value, Endian.little)
        ..setUint16(2, value, Endian.little);
      _setState(index, _vibrationBuffer);
    }

    apply(speed);
    Timer(Duration(milliseconds: durationMs), () => apply(0));
  }

  @override
  void detach() {
    _free(_stateBuffer);
    _free(_vibrationBuffer);
  }
}
