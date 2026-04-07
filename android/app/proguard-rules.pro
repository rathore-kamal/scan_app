##############################
# Flutter Core
##############################
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

##############################
# Pigeon (CRITICAL - fixes your crash)
##############################
-keep class dev.flutter.pigeon.** { *; }
-keepclassmembers class dev.flutter.pigeon.** { *; }
-keepnames class dev.flutter.pigeon.** { *; }

##############################
# Camera Plugin (CameraX)
##############################
-keep class io.flutter.plugins.camera.** { *; }
-keepclassmembers class io.flutter.plugins.camera.** { *; }

# CameraX internal
-keep class androidx.camera.** { *; }
-dontwarn androidx.camera.**

##############################
# ML Kit
##############################
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**

##############################
# TensorFlow Lite
##############################
-keep class org.tensorflow.lite.** { *; }
-keep class org.tensorflow.** { *; }
-dontwarn org.tensorflow.**

##############################
# Kotlin / Coroutines (safe)
##############################
-keep class kotlin.** { *; }
-dontwarn kotlin.**

##############################
# Prevent stripping of annotations
##############################
-keepattributes *Annotation*

##############################
# Keep native methods (important for JNI)
##############################
-keepclasseswithmembernames class * {
    native <methods>;
}