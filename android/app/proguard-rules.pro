# kotlinx.serialization: keep the generated serializers of core's models (the day payload JSON).
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.**
-keepclassmembers class com.bismancatholic.cana.** {
    *** Companion;
}
-keepclasseswithmembers class com.bismancatholic.cana.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.bismancatholic.cana.**$$serializer { *; }
