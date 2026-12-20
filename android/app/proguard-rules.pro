# kotlinx.serialization: Klassen mit @Serializable behalten ihre Serializer.
-keepclassmembers @kotlinx.serialization.Serializable class ** {
    *** Companion;
    kotlinx.serialization.KSerializer serializer(...);
}
