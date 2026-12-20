package de.kirchnerm.hielos

import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * Die Uhrzeit, nach der die Ansichten rechnen.
 * Im Debug-Build für Screenshots verschiebbar:
 * `adb shell am start -n de.kirchner.eisgude/de.kirchnerm.hielos.MainActivity --es jetzt 2026-12-04T16:50 --ei tab 1`
 * Hinweise und Widgets rechnen immer mit der echten Zeit.
 */
object AppClock {
    @Volatile private var offset: Duration = Duration.ZERO

    fun now(): Instant = Instant.now() + offset

    /** [local] ist eine Uhrzeit in der Halle, z. B. „2026-12-04T16:50“. */
    fun pretend(local: String?) {
        if (local == null || !BuildConfig.DEBUG) return
        val target = runCatching { LocalDateTime.parse(local).atZone(ZoneId.of("Europe/Berlin")).toInstant() }
            .getOrNull() ?: return
        // Auf die volle Minute bezogen – die Ansichten ticken im Minutentakt.
        val minute = Instant.ofEpochSecond(Instant.now().epochSecond / 60 * 60)
        offset = Duration.between(minute, target)
    }
}
