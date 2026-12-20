package de.kirchnerm.hielos.kit

import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

// Gegenstück zu HielosKit/ScheduleSource.swift.

/** Lädt `schedule.json` von GitHub Pages. */
object ScheduleSource {
    const val DEFAULT_URL = "https://kirchnerm.github.io/hielos-data/schedule.json"

    /** Lädt und prüft den Plan (blockierend). Gibt auch den Text zurück, damit er zwischengespeichert werden kann. */
    fun fetch(url: String = DEFAULT_URL): Pair<Schedule, String> {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.useCaches = false
            conn.connectTimeout = 20_000
            conn.readTimeout = 20_000
            conn.setRequestProperty("Cache-Control", "no-cache")
            val code = conn.responseCode
            if (code != 200) throw ScheduleError.Http(code)
            val text = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return Schedule.parse(text) to text
        } finally {
            conn.disconnect()
        }
    }
}

/** Zuletzt geladener Plan als Datei, damit App und Widget offline und sofort beim Start etwas anzeigen. */
class ScheduleCache(private val file: File) {
    fun load(): Schedule? = try {
        Schedule.parse(file.readText(Charsets.UTF_8))
    } catch (e: Exception) {
        null
    }

    /** Wann der Plan zuletzt erfolgreich geladen wurde. */
    val savedAt: Instant? get() = if (file.exists()) Instant.ofEpochMilli(file.lastModified()) else null

    fun save(text: String) {
        file.parentFile?.mkdirs()
        val tmp = File(file.parentFile, file.name + ".tmp")
        tmp.writeText(text, Charsets.UTF_8)
        if (!tmp.renameTo(file)) {
            file.writeText(text, Charsets.UTF_8)
            tmp.delete()
        }
    }
}
