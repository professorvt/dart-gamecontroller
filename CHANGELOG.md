# CHANGELOG

Versions use the `MAJOR.MINOR.PATCH` format (the monorepo release tag is `dart-vMAJOR.MINOR.PATCH`).

## 0.1.0

- Platform-neutral engine with `before`, `onButton`, `onStick` and `after` hooks for 17 buttons and two sticks.
- Deadzone filtering and custom button and axis remapping (PS2 and PS3 adapters).
- External input bridge, virtual simulator and key-code driven keyboard simulator.
- Linux joystick API adapter and Windows XInput adapter (`dart:ffi`) in separate libraries.
- Polling through `GamepadManager.poll` or a timer (`start` and `stop`).
