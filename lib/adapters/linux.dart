/// The Linux joystick API adapter (`/dev/input/js*`). Requires `dart:io`, so it is not available on the web.
library;

export '../src/adapters/linux_joystick.dart'
    show JoystickState, JsEvent, LinuxJoystickAdapter, parseJsEvents;
