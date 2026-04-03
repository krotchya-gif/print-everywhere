# Print Everywhere ProGuard Rules
# =================================

# Flutter
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep native methods
-keepclasseswithmembernames class * {
    native <methods>;
}

# Keep JSON/Gson classes (untuk shared_preferences dan lainnya)
-keep class com.google.gson.** { *; }
-keep class com.google.common.** { *; }

# Keep Parcelable classes
-keep class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# Keep Serializable classes
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    !static !transient <fields>;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}

# ═══════════════════════════════════════════════════════════════════════════════
# BLUETOOTH SERIAL (flutter_bluetooth_serial)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class io.github.edufolly.flutterbluetoothserial.** { *; }
-keep class android.bluetooth.** { *; }
-dontwarn android.bluetooth.**

# Reflection yang digunakan untuk Android 9+ fallback
-keepclassmembers class android.bluetooth.BluetoothDevice {
    *** createRfcommSocket(**);
}
-keepclassmembers class android.bluetooth.BluetoothAdapter {
    *** getBluetoothService(**);
}

# ═══════════════════════════════════════════════════════════════════════════════
# USB SERIAL (usb_serial)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class com.felhr.usbserial.** { *; }
-keep class android.hardware.usb.** { *; }
-dontwarn com.felhr.usbserial.**

# ═══════════════════════════════════════════════════════════════════════════════
# PERMISSION HANDLER (permission_handler)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class com.baseflow.permissionhandler.** { *; }

# ═══════════════════════════════════════════════════════════════════════════════
# IMAGE PICKER (image_picker)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class io.flutter.plugins.imagepicker.** { *; }

# ═══════════════════════════════════════════════════════════════════════════════
# FILE PICKER (file_picker)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class com.mr.flutter.plugin.filepicker.** { *; }
-keep class androidx.lifecycle.** { *; }

# ═══════════════════════════════════════════════════════════════════════════════
# SHARED PREFERENCES (shared_preferences)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class io.flutter.plugins.sharedpreferences.** { *; }

# ═══════════════════════════════════════════════════════════════════════════════
# RECEIVE SHARING INTENT (receive_sharing_intent)
# ═══════════════════════════════════════════════════════════════════════════════
-keep class com.kasem.receive_sharing_intent.** { *; }

# ═══════════════════════════════════════════════════════════════════════════════
# PDFRx (pdfrx) - PDF Rendering
# ═══════════════════════════════════════════════════════════════════════════════
-keep class com.tsumugu.pdfview.** { *; }
-keep class com.github.barteksc.pdfviewer.** { *; }
-dontwarn com.github.barteksc.pdfviewer.**

# ═══════════════════════════════════════════════════════════════════════════════
# Kotlin Coroutines
# ═══════════════════════════════════════════════════════════════════════════════
-keepclassmembernames class kotlinx.** {
    volatile <fields>;
}
-keep class kotlinx.coroutines.** { *; }
-dontwarn kotlinx.coroutines.**

# ═══════════════════════════════════════════════════════════════════════════════
# Google Play Core (untuk deferred components / dynamic features)
# ═══════════════════════════════════════════════════════════════════════════════
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task

# ═══════════════════════════════════════════════════════════════════════════════
# Remove logging in release
# ═══════════════════════════════════════════════════════════════════════════════
-assumenosideeffects class android.util.Log {
    public static *** d(...);
    public static *** v(...);
    public static *** i(...);
    public static *** w(...);
    public static *** e(...);
}

-assumenosideeffects class java.io.PrintStream {
    public *** println(...);
    public *** print(...);
}
