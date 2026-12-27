# R8 keep rules, applied to every app that uses on_process_camera.

# ML Kit creates its component registrars by name (MlKitInitProvider), so
# R8 sees no use and strips their constructors. Release builds then log
# "Could not instantiate ...face.internal.FaceRegistrar" and face
# detection never works (liveliness stays stuck).
-keep class com.google.mlkit.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}

# image_cropper bundles uCrop, which references OkHttp/Okio only for its
# optional "load image from URL" feature. They aren't dependencies, so R8
# fails the release build on the missing classes. Local files never use them.
-dontwarn okhttp3.**
-dontwarn okio.**
