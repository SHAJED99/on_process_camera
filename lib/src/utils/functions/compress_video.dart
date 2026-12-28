part of '../../../on_process_camera.dart';

/// Shrinks a recorded video on the device to at most a given size: H.264,
/// no audio. The bit rate comes from the size limit and the length; the
/// picture size and frame rate are picked from that bit rate, so a smaller
/// limit gives a smaller picture. Android uses the phone's software encoder
/// (it keeps to the bit rate; hardware ones may raise it), iOS AVAssetWriter.
/// No FFmpeg, so the app stays small.
class OnVideoCompressor {
  OnVideoCompressor._();

  static const MethodChannel _channel = MethodChannel(
    'on_process_camera/video',
  );

  //? Bits per pixel per frame a face still looks fine at (H.264).
  static const double _bitsPerPixel = 0.04;

  //? Short side and frame rate, largest first.
  static const List<(int, int)> _steps = <(int, int)>[
    (720, 24),
    (480, 24),
    (480, 15),
    (360, 15),
    (240, 15),
    (240, 10),
    (160, 10),
  ];

  /// Returns a video of at most [maxBytes]: [path] itself when it already
  /// fits, otherwise a new MP4 in the app's cache. The short side is at
  /// most [shortSide]. If a pass is still over, it tries again one step
  /// smaller at a lower bit rate, up to [maxPasses] passes. Returns `null`
  /// when it can't get under [maxBytes] or compressing fails (or on an
  /// unsupported platform), so the caller can fall back to the original.
  static Future<XFile?> compress(
    String path, {
    required int maxBytes,
    int shortSide = 480,
    int maxPasses = 3,
  }) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;

    try {
      final int inputBytes = await File(path).length();
      if (inputBytes <= maxBytes) return XFile(path);

      final int? durationMs = await _channel.invokeMethod<int>(
        'duration',
        <String, dynamic>{'path': path},
      );
      if (durationMs == null || durationMs <= 0) return null;

      //? 90%: room for the MP4 header and a small overshoot.
      double bitrate = maxBytes * 8 / (durationMs / 1000) * 0.9;
      int step = _stepFor(bitrate, shortSide);
      for (int pass = 1; pass <= maxPasses; pass++) {
        final (int side, int fps) = _steps[step];
        final Stopwatch watch = Stopwatch()..start();
        final String? output = await _channel.invokeMethod<String>(
          'compress',
          <String, dynamic>{
            'path': path,
            'bitrate': bitrate.round(),
            'shortSide': side,
            'fps': fps,
          },
        );
        if (output == null) return null;

        final File file = File(output);
        final int bytes = await file.length();
        _devPrint(
          'Compress video - pass $pass: ${inputBytes ~/ 1024} KB -> '
          '${bytes ~/ 1024} KB (limit ${maxBytes ~/ 1024} KB) at '
          '${bitrate ~/ 1000} kbps, ${side}p $fps fps in '
          '${watch.elapsedMilliseconds} ms',
          color: bytes <= maxBytes
              ? _DevPrintColorEnum.green
              : _DevPrintColorEnum.yellow,
        );
        if (bytes <= maxBytes) return XFile(output);

        await file.delete();
        bitrate *= 0.85 * maxBytes / bytes;
        step = min(step + 1, _steps.length - 1);
      }
    } catch (e) {
      _devPrint('Compress video - $e', color: _DevPrintColorEnum.red);
    }
    return null;
  }

  //? The largest step (no larger than [maxSide]) whose pixels fit [bitrate].
  static int _stepFor(double bitrate, int maxSide) {
    for (int i = 0; i < _steps.length; i++) {
      final (int side, int fps) = _steps[i];
      if (side > maxSide) continue;
      final double needed = side * side * 16 / 9 * fps * _bitsPerPixel;
      if (needed <= bitrate) return i;
    }
    return _steps.length - 1;
  }
}
