# Preserve Firebase / ML Kit ComponentRegistrar implementations and their no-arg
# constructors under AGP 8+ R8 full mode (required by MlKitComponentDiscoveryService).
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
    public java.util.List getComponents();
}

# Preserve ML Kit Translate JNI entrypoints, native methods, and JNI callbacks.
-keep class com.google.mlkit.nl.translate.internal.TranslateJni { *; }
-keepclasseswithmembernames class * {
    native <methods>;
}

# Preserve Flutter ML Kit plugin handlers and model manager classes.
-keep class com.google_mlkit_translation.** { *; }
-keep class com.google_mlkit_commons.** { *; }
