import AVFoundation
import Flutter

/// Video compression for `OnVideoCompressor` (channel
/// `on_process_camera/video`): `duration` and `compress`, with
/// AVAssetReader + AVAssetWriter (it keeps to the bit rate asked for).
public class OnProcessCameraPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "on_process_camera/video",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(OnProcessCameraPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    guard let path = args["path"] as? String else {
      result(FlutterError(code: "bad_args", message: "path is missing", details: nil))
      return
    }
    switch call.method {
    case "duration":
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      let seconds = CMTimeGetSeconds(asset.duration)
      result(seconds.isFinite ? Int(seconds * 1000) : nil)
    case "compress":
      compress(
        path: path,
        bitrate: args["bitrate"] as? Int ?? 400_000,
        shortSide: args["shortSide"] as? Int ?? 480,
        fps: args["fps"] as? Int ?? 0,
        result: result
      )
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // H.264 at `bitrate`, no audio, the short side scaled to `shortSide`
  // (never up), at most `fps` frames a second (0: as recorded). The
  // track's rotation is kept as the output's transform.
  private func compress(
    path: String,
    bitrate: Int,
    shortSide: Int,
    fps: Int,
    result: @escaping FlutterResult
  ) {
    let fail: (String) -> Void = { message in
      DispatchQueue.main.async {
        result(FlutterError(code: "compress_failed", message: message, details: nil))
      }
    }

    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .video).first else {
      fail("No video track")
      return
    }

    let natural = track.naturalSize
    let shortest = min(abs(natural.width), abs(natural.height))
    guard shortest > 0 else {
      fail("Empty video")
      return
    }
    let scale = min(1, CGFloat(shortSide) / shortest)
    let width = even(abs(natural.width) * scale)
    let height = even(abs(natural.height) * scale)

    let output = URL(fileURLWithPath: NSTemporaryDirectory())
      .appendingPathComponent("on_process_camera_\(Int(Date().timeIntervalSince1970 * 1000)).mp4")

    let reader: AVAssetReader
    let writer: AVAssetWriter
    do {
      reader = try AVAssetReader(asset: asset)
      writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    } catch {
      fail(error.localizedDescription)
      return
    }

    let readerOutput = AVAssetReaderTrackOutput(
      track: track,
      outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String:
          kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
      ]
    )
    readerOutput.alwaysCopiesSampleData = false
    guard reader.canAdd(readerOutput) else {
      fail("Can't read the video")
      return
    }
    reader.add(readerOutput)

    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoScalingModeKey: AVVideoScalingModeResizeAspectFill,
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: bitrate,
          AVVideoExpectedSourceFrameRateKey: fps > 0 ? fps : 30,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264MainAutoLevel,
        ],
      ]
    )
    input.expectsMediaDataInRealTime = false
    input.transform = track.preferredTransform
    guard writer.canAdd(input) else {
      fail("Can't write the video")
      return
    }
    writer.add(input)
    writer.shouldOptimizeForNetworkUse = true

    guard reader.startReading(), writer.startWriting() else {
      fail(reader.error?.localizedDescription
        ?? writer.error?.localizedDescription ?? "Can't start")
      return
    }

    var isStarted = false
    //? Frames closer than this to the last kept one are dropped.
    let gap = fps > 0 ? 1.0 / Double(fps) - 0.002 : 0
    var lastKept = -Double.infinity
    var isFinished = false
    let queue = DispatchQueue(label: "on_process_camera.compress")
    input.requestMediaDataWhenReady(on: queue) {
      while input.isReadyForMoreMediaData && !isFinished {
        guard let buffer = readerOutput.copyNextSampleBuffer() else {
          isFinished = true
          input.markAsFinished()
          if reader.status == .failed {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: output)
            fail(reader.error?.localizedDescription ?? "Reading failed")
            return
          }
          writer.finishWriting {
            if writer.status == .completed {
              DispatchQueue.main.async { result(output.path) }
            } else {
              try? FileManager.default.removeItem(at: output)
              fail(writer.error?.localizedDescription ?? "Writing failed")
            }
          }
          return
        }
        let time = CMSampleBufferGetPresentationTimeStamp(buffer)
        if CMTimeGetSeconds(time) - lastKept < gap { continue }
        lastKept = CMTimeGetSeconds(time)
        if !isStarted {
          isStarted = true
          writer.startSession(atSourceTime: time)
        }
        if !input.append(buffer) {
          isFinished = true
          reader.cancelReading()
          writer.cancelWriting()
          try? FileManager.default.removeItem(at: output)
          fail(writer.error?.localizedDescription ?? "Writing failed")
          return
        }
      }
    }
  }

  // Encoders need even sizes.
  private func even(_ value: CGFloat) -> Int {
    let rounded = Int(value.rounded())
    return max(2, rounded - rounded % 2)
  }
}
