# The text-reading plugin can use Chinese, Japanese and Korean readers too.
# The app ships only the Hindi (Devanagari) one, so those classes are absent.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit creates its registrars by reflection. R8 full mode keeps the
# classes but drops their constructors, and reading a photo then crashes.
-keep class * implements com.google.firebase.components.ComponentRegistrar { <init>(); }
