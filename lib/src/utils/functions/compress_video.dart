part of '../../../on_process_camera.dart';

/// Shrinks a recorded video on the device with the phone's own encoder
/// (Android Media3 Transformer, iOS AVAssetWriter): H.264, no audio, the
/// short side scaled down to [compress]'s `shortSide`, at a bit rate worked
/// out from the size limit. No FFmpeg, so the app stays small.
class OnVideoCompressor {
  OnVideoCompressor._();

  static const MethodChannel _channel = MethodChannel(
    'on_process_camera/video',
  );

  /// Returns a video of at most [maxBytes]: [path] itself when it already
  /// fits, otherwise a new MP4 in the app's cache. Tries up to [maxPasses]
  /// times, each at a quarter lower bit rate. Returns `null` when it can't
  /// get under [maxBytes] or compressing fails (or on an unsupported
  /// platform), so the caller can fall back to the original.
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

      //? 80%: the encoder's average can run over its target.
      double bitrate = maxBytes * 8 / (durationMs / 1000) * 0.8;
      for (int pass = 1; pass <= maxPasses; pass++) {
        final Stopwatch watch = Stopwatch()..start();
        final String? output = await _channel.invokeMethod<String>(
          'compress',
          <String, dynamic>{
            'path': path,
            'bitrate': max(bitrate, 64000).round(),
            'shortSide': shortSide,
          },
        );
        if (output == null) return null;

        final File file = File(output);
        final int bytes = await file.length();
        _devPrint(
          'Compress video - pass $pass: ${inputBytes ~/ 1024} KB -> '
          '${bytes ~/ 1024} KB at ${bitrate ~/ 1000} kbps in '
          '${watch.elapsedMilliseconds} ms',
          color: _DevPrintColorEnum.green,
        );
        if (bytes <= maxBytes) return XFile(output);

        await file.delete();
        bitrate *= 0.75;
      }
    } catch (e) {
      _devPrint('Compress video - $e', color: _DevPrintColorEnum.red);
    }
    return null;
  }
}
