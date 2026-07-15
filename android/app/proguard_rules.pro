# Flutter (keep these)
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**

# Firebase (keep these)
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# ===========================================
# ML Kit - REMOVE/IGNORE THESE (SAVES 130MB!)
# ===========================================
# Don't keep any ML Kit classes - we want them removed
# -dontwarn tells ProGuard to ignore missing classes
# -assumenosideeffects removes unused code

# Ignore ALL ML Kit warnings
-dontwarn com.google.mlkit.**
-dontwarn com.google.mlkit.vision.**
-dontwarn com.google.mlkit.vision.text.**
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Remove unused ML Kit code
-assumenosideeffects class com.google.mlkit.** { *; }
-assumenosideeffects class com.google.mlkit.vision.** { *; }
-assumenosideeffects class com.google.mlkit.vision.text.** { *; }

# ===========================================
# General optimization rules
# ===========================================
# Remove logging in release builds
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
    public static *** w(...);
    public static *** e(...);
}

# Keep necessary Android classes
-keep public class * extends android.app.Activity
-keep public class * extends android.app.Application
-keep public class * extends android.app.Service
-keep public class * extends android.content.BroadcastReceiver
-keep public class * extends android.content.ContentProvider

# Keep native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep enum classes
-keepclassmembers enum * {
    public static **[] values();
    public static ** valueOf(java.lang.String);
}

# Parcelable classes
-keep class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}