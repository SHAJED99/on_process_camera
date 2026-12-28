package com.onprocess.camera;

import android.content.Context;
import android.media.MediaCodecInfo;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.Build;

import androidx.annotation.NonNull;
import androidx.annotation.OptIn;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.Effect;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.effect.FrameDropEffect;
import androidx.media3.effect.Presentation;
import androidx.media3.transformer.Composition;
import androidx.media3.transformer.DefaultEncoderFactory;
import androidx.media3.transformer.EditedMediaItem;
import androidx.media3.transformer.Effects;
import androidx.media3.transformer.EncoderUtil;
import androidx.media3.transformer.ExportException;
import androidx.media3.transformer.ExportResult;
import androidx.media3.transformer.FrameworkMuxer;
import androidx.media3.transformer.Transformer;
import androidx.media3.transformer.VideoEncoderSettings;

import com.google.common.collect.ImmutableList;

import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Video compression for {@code OnVideoCompressor} (channel
 * {@code on_process_camera/video}): {@code duration} and {@code compress},
 * with Media3 Transformer. The phone's software H.264 encoder goes first:
 * hardware ones may raise a low bit rate to their own floor (Qualcomm's
 * "VQApply" did, 188 kbps to 1.47 Mbps). The module also
 * carries {@code consumer-rules.pro}.
 */
@OptIn(markerClass = UnstableApi.class)
public class OnProcessCameraPlugin
        implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private Context context;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(
                binding.getBinaryMessenger(), "on_process_camera/video");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
    }

    @Override
    public void onMethodCall(
            @NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        final String path = call.argument("path");
        if (path == null) {
            result.error("bad_args", "path is missing", null);
            return;
        }
        switch (call.method) {
            case "duration":
                duration(path, result);
                break;
            case "compress":
                final Integer bitrate = call.argument("bitrate");
                final Integer shortSide = call.argument("shortSide");
                final Integer fps = call.argument("fps");
                compress(
                        path,
                        bitrate == null ? 400000 : bitrate,
                        shortSide == null ? 480 : shortSide,
                        fps == null ? 0 : fps,
                        result);
                break;
            default:
                result.notImplemented();
        }
    }

    // ---------------------------------------------------------- Duration
    private void duration(String path, MethodChannel.Result result) {
        final MediaMetadataRetriever retriever = new MediaMetadataRetriever();
        try {
            retriever.setDataSource(path);
            final String value = retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_DURATION);
            result.success(value == null ? null : Integer.parseInt(value));
        } catch (Exception e) {
            result.error("duration_failed", e.getMessage(), null);
        } finally {
            release(retriever);
        }
    }

    // ---------------------------------------------------------- Compress
    // H.264 at a constant [bitrate], no audio, the short side scaled to
    // [shortSide] (never up), at most [fps] frames a second (0: as
    // recorded). Started on the main thread's looper; the result comes back
    // from the listener.
    private void compress(
            String path,
            int bitrate,
            int shortSide,
            int fps,
            MethodChannel.Result result) {
        final int[] size;
        try {
            size = outputSize(path, shortSide);
        } catch (Exception e) {
            result.error("compress_failed", e.getMessage(), null);
            return;
        }

        final File output = new File(
                context.getCacheDir(),
                "on_process_camera_" + System.currentTimeMillis() + ".mp4");

        final List<Effect> effects = new ArrayList<>();
        if (fps > 0) {
            effects.add(FrameDropEffect.createDefaultFrameDropEffect(fps));
        }
        effects.add(Presentation.createForWidthAndHeight(
                size[0], size[1], Presentation.LAYOUT_SCALE_TO_FIT));

        final EditedMediaItem item = new EditedMediaItem.Builder(
                MediaItem.fromUri(Uri.fromFile(new File(path))))
                .setRemoveAudio(true)
                .setEffects(new Effects(Collections.emptyList(), effects))
                .build();

        final Transformer transformer = new Transformer.Builder(context)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                // Android's MediaMuxer: Media3's own one reserves ~400 KB
                // of empty space at the front for its index.
                .setMuxerFactory(new FrameworkMuxer.Factory())
                .setEncoderFactory(new DefaultEncoderFactory.Builder(context)
                        .setVideoEncoderSelector(
                                OnProcessCameraPlugin::softwareFirst)
                        .setRequestedVideoEncoderSettings(
                                new VideoEncoderSettings.Builder()
                                        .setBitrate(bitrate)
                                        .setBitrateMode(
                                                MediaCodecInfo
                                                        .EncoderCapabilities
                                                        .BITRATE_MODE_CBR)
                                        // Few key frames: they cost the
                                        // most bits at a low bit rate.
                                        .setiFrameIntervalSeconds(5)
                                        .build())
                        .build())
                .addListener(new Transformer.Listener() {
                    @Override
                    public void onCompleted(
                            @NonNull Composition composition,
                            @NonNull ExportResult exportResult) {
                        result.success(output.getAbsolutePath());
                    }

                    @Override
                    public void onError(
                            @NonNull Composition composition,
                            @NonNull ExportResult exportResult,
                            @NonNull ExportException exception) {
                        //noinspection ResultOfMethodCallIgnored
                        output.delete();
                        result.error(
                                "compress_failed",
                                exception.getMessage(),
                                null);
                    }
                })
                .build();

        transformer.start(item, output.getAbsolutePath());
    }

    // The phone's encoders for [mimeType], software ones first (they keep
    // to the bit rate asked for); hardware ones stay as a fallback.
    private static ImmutableList<MediaCodecInfo> softwareFirst(
            String mimeType) {
        final List<MediaCodecInfo> software = new ArrayList<>();
        final List<MediaCodecInfo> hardware = new ArrayList<>();
        for (MediaCodecInfo info : EncoderUtil.getSupportedEncoders(mimeType)) {
            (isSoftware(info) ? software : hardware).add(info);
        }
        return new ImmutableList.Builder<MediaCodecInfo>()
                .addAll(software)
                .addAll(hardware)
                .build();
    }

    private static boolean isSoftware(MediaCodecInfo info) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return info.isSoftwareOnly();
        }
        final String name = info.getName().toLowerCase();
        return name.startsWith("omx.google.") || name.startsWith("c2.android.");
    }

    // The upright size with the short side at most [shortSide], in even
    // numbers (encoders need them).
    private static int[] outputSize(String path, int shortSide) {
        final MediaMetadataRetriever retriever = new MediaMetadataRetriever();
        try {
            retriever.setDataSource(path);
            int width = parse(retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH));
            int height = parse(retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT));
            final int rotation = parse(retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION));
            if (width <= 0 || height <= 0) {
                throw new IllegalStateException("No video track");
            }
            if (rotation == 90 || rotation == 270) {
                final int swap = width;
                width = height;
                height = swap;
            }

            final double scale = Math.min(
                    1.0, (double) shortSide / Math.min(width, height));
            return new int[]{even(width * scale), even(height * scale)};
        } finally {
            release(retriever);
        }
    }

    private static void release(MediaMetadataRetriever retriever) {
        try {
            retriever.release();
        } catch (Exception ignored) {
            // Already released
        }
    }

    private static int parse(String value) {
        if (value == null) return 0;
        try {
            return Integer.parseInt(value);
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    private static int even(double value) {
        final int rounded = (int) Math.round(value);
        return Math.max(2, rounded - rounded % 2);
    }
}
