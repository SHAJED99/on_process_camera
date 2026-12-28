## 0.1.6

- Added `OnVideoCompressor.compress(path, maxBytes: ...)`: shrinks a recorded video on the device to at most `maxBytes`, H.264, no audio. The bit rate comes from the limit and the video's length; the picture size and frame rate are picked from that bit rate (720p 24 fps down to 160p 10 fps), so a smaller limit gives a smaller picture. A pass that is still over is retried one step smaller (up to 3 passes). Returns `null` when it can't get under the limit, so the caller can send the original. Tested on a Xiaomi tablet: a 6.7 s 720p video of 11.5 MB became 222 KB for a 350 KB limit and 36 KB for a 50 KB limit, in one pass of about 3 s.
- Android: Media3 Transformer 1.9 with the phone's software H.264 encoder at a constant bit rate (hardware encoders may raise a low bit rate to their own floor; Qualcomm's raised 188 kbps to 1.47 Mbps) and Android's MediaMuxer (Media3's own muxer reserves about 400 KB at the front of the file). iOS: AVAssetWriter. No FFmpeg: about 1 MB on Android, nothing on iOS.
- Android `minSdkVersion` is now 23 (Media3 1.9 needs it).

## 0.1.5

- Fixed face detection (liveliness) not working in Android release builds. R8 stripped the constructor ML Kit uses to start face detection, so release builds logged "Could not instantiate ...FaceRegistrar" and no face was ever found. The package now has a small Android part that adds the keep rules (`android/consumer-rules.pro`) to every app automatically; apps need no rules of their own. It also carries the OkHttp/Okio `-dontwarn` lines that image_cropper needs.

## 0.1.4

- Fixed the preview showing rotated after a recording when the device was turned during the recording and turned back before it stopped. The camera now re-resolves its orientation from the current screen when the recording ends, instead of applying the orientation saved mid-recording.

## 0.1.3

- Fixed the preview showing rotated (sideways or upside down) on some devices when the app is locked to portrait. The camera now follows the orientation the app's screen is laid out in; the device's native orientation only picks the side, and is ignored when it disagrees with the screen.
- New `lockedOrientation` option: fixes the camera to one orientation, so it never rotates or re-opens when the device turns.

## 0.1.2

- Dependency ranges now also allow the latest majors: camera 0.12, camera_android_camerax 0.7, google_mlkit_face_detection / google_mlkit_commons 1.x, permission_handler 13, image_cropper 14 and native_image_cropper 0.8. Older Flutter versions keep resolving the previous majors.
- With permission_handler 13, Android apps must use `compileSdk` 37.

## 0.1.1

- Raised the `camera` lower bound to 0.11.3, the first version with `enablePersistentRecording`.
- Kept `package:flutter/material.dart` so the package still works on Flutter <3.47.

## 0.1.0

First public release.

- `OnCamera` widget with `OnCameraController`: live preview, lens switching, zoom, focus mode, pause/resume.
- Photo capture, optionally cropped to the visible preview. Front-camera photos are mirrored by default (`frontFlip`). `takePhoto` returns null instead of throwing, and temporary capture files are deleted.
- Video recording. `startVideo` throws when recording can't start. Rotating the device during a recording doesn't end it.
- `fps` option to fix the frame rate from the start, so brightness doesn't jump when recording begins (Android needs camera_android_camerax >=0.6.25). The face exposure point is held for the whole recording.
- `enableAudio` option (on by default). The microphone is optional: it's asked for once, and without it video records with no audio.
- Face liveness analyser on Google ML Kit: face count, inside-frame and face size flags, eyes, smile, head angles and brightness. Frames are delivered when the face status changes, or every `statusCheckDelay`.
- One camera per app: a covered route or a backgrounded app releases the camera, and it re-opens when visible again.
- Error view (tap to retry) when the camera fails to open.
- `OnCamera.imageCropNRotate` native crop & rotate screen.
