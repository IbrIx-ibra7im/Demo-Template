# Flutter Wrapper & Engine
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Optional Play Core classes referenced by Flutter's deferred component loader
-dontwarn com.google.android.play.core.**

# Keep app entry point & JobService referenced by AndroidManifest
-keep class com.ibrix.app.MainActivity { *; }
-keep class com.ibrix.app.NotificationCheckJobService { *; }

# Keep WebView JavaScript interfaces
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Remove verbose debug logs in release builds
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
