part of './../../../on_process_camera.dart';

extension NativeDeviceOrientationExtension on NativeDeviceOrientation {
  DeviceOrientation get _deviceOrientation {
    Map<NativeDeviceOrientation, DeviceOrientation>
    map = <NativeDeviceOrientation, DeviceOrientation>{
      NativeDeviceOrientation.portraitUp: DeviceOrientation.portraitUp,
      NativeDeviceOrientation.portraitDown: DeviceOrientation.portraitDown,
      NativeDeviceOrientation.landscapeLeft: DeviceOrientation.landscapeLeft,
      NativeDeviceOrientation.landscapeRight: DeviceOrientation.landscapeRight,
    };
    return map[this] ?? DeviceOrientation.portraitUp;
  }

  bool get _isPortrait =>
      this == NativeDeviceOrientation.portraitUp ||
      this == NativeDeviceOrientation.portraitDown;

  bool get _isLandscape =>
      this == NativeDeviceOrientation.landscapeLeft ||
      this == NativeDeviceOrientation.landscapeRight;

  // int get _sensorOrientation {
  //   Map<NativeDeviceOrientation, int> map = <NativeDeviceOrientation, int>{
  //     NativeDeviceOrientation.portraitUp: 270,
  //     NativeDeviceOrientation.portraitDown: 180,
  //     NativeDeviceOrientation.landscapeLeft: 90,
  //     NativeDeviceOrientation.landscapeRight: 270,
  //   };
  //   return map[this] ?? 0;
  // }

  /// Frame rotation for ML Kit, derived from the camera's sensor orientation
  /// (as in the google_mlkit examples) rather than assuming 270° front / 90°
  /// back, which is wrong on devices with unusually mounted sensors.
  InputImageRotation _inputImageRotation(CameraDescription camera) {
    final int sensor = camera.sensorOrientation;
    if (Platform.isIOS) {
      return InputImageRotationValue.fromRawValue(sensor) ??
          InputImageRotation.rotation0deg;
    }

    final Map<NativeDeviceOrientation, int> deviceRotation =
        <NativeDeviceOrientation, int>{
          NativeDeviceOrientation.portraitUp: 0,
          NativeDeviceOrientation.landscapeLeft: 90,
          NativeDeviceOrientation.portraitDown: 180,
          NativeDeviceOrientation.landscapeRight: 270,
        };
    final int device = deviceRotation[this] ?? 0;
    final bool isFront = camera.lensDirection == CameraLensDirection.front;
    final int degrees = isFront
        ? (sensor + device) % 360
        : (sensor - device + 360) % 360;
    return InputImageRotationValue.fromRawValue(degrees) ??
        InputImageRotation.rotation0deg;
  }
}

extension DeviceOrientationExtension on DeviceOrientation {
  NativeDeviceOrientation get _nativeDeviceOrientation => switch (this) {
    DeviceOrientation.portraitUp => NativeDeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown => NativeDeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft => NativeDeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight => NativeDeviceOrientation.landscapeRight,
  };
}

/// Orientation the camera should use.
///
/// [locked] wins. Otherwise the camera follows the [screen] Flutter lays out;
/// the [native] report (which can be wrong for a moment, e.g. landscape while
/// the app is locked to portrait) only picks the side, and only when it agrees
/// with the screen. If it doesn't: keep [current] if it fits the screen, else
/// portrait up / landscape left.
NativeDeviceOrientation _resolveOrientation({
  required NativeDeviceOrientation native,
  required Orientation screen,
  required NativeDeviceOrientation current,
  DeviceOrientation? locked,
}) {
  if (locked != null) return locked._nativeDeviceOrientation;
  if (screen == Orientation.portrait) {
    if (native._isPortrait) return native;
    if (current._isPortrait) return current;
    return NativeDeviceOrientation.portraitUp;
  }
  if (native._isLandscape) return native;
  if (current._isLandscape) return current;
  return NativeDeviceOrientation.landscapeLeft;
}
