package de.kirchnerm.hielos.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import de.kirchnerm.hielos.R
import de.kirchnerm.hielos.kit.Mood

// Gegenstück zu Shared/Brand.swift.

/**
 * Farben der Marke: Eisgrün heißt offen, Flutlicht heißt „macht gleich zu“ (und ist Akzent der Marke:
 * Gruß, Auswahl), Schalrot markiert nur das Jetzt, Planblau (aus den Wochenplänen der Halle) zeigt
 * Öffnungszeiten im Tagesbalken.
 */
object Brand {
    val nacht = Color(0xFF0B1D3F)
    val planblau = Color(0xFF10509A)
    val eis = Color(0xFFEAF6FD)
    val flutlicht = Color(0xFFFFC93C)
    val schalrot = Color(0xFFE23D4B)

    /** Offen: Pillen, Flächenzeichen, Schrift auf Nachtblau. */
    val eisgruen = Color(0xFF4ADE9B)

    // Auf Nachtblau (Kopfkarte, mittleres Widget) – in beiden Erscheinungsbildern gleich:
    val onNight = Color.White
    val onNightSoft = Color(0xFFA9C4E8)
    val trace = Color(0xFF2F4F8C)

    /** Farben je nach hellem oder dunklem Erscheinungsbild. */
    val p: Palette
        @Composable @ReadOnlyComposable get() = LocalPalette.current
}

@Immutable
data class Palette(
    val ground: Color,
    val card: Color,
    /** Kopfkarte mit Cubito – auch am Tag nachtblau. */
    val hero: Color,
    val ink: Color,
    val inkSoft: Color,
    /** Trennlinien in Karten. */
    val line: Color,
    /** Vertiefte Flächen: Pille „Zu“, Mulde der Auswahl. */
    val well: Color,
    /** Tagesbalken: leer und offen. */
    val track: Color,
    val segment: Color,
    /** Gewählter Knopf einer Auswahl und seine Schrift. */
    val pick: Color,
    val onPick: Color,
    /** Flächenzeichen und Statuspunkt, wenn zu. */
    val glyphOff: Color,
    val dotOff: Color,
    /** Statuspunkt „offen“: auf Weiß etwas kräftiger, damit der kleine Punkt sichtbar bleibt. */
    val dotOpen: Color,
)

val LightPalette = Palette(
    ground = Color(0xFFEAF6FD), card = Color(0xFFFFFFFF), hero = Color(0xFF0B1D3F),
    ink = Color(0xFF0B1D3F), inkSoft = Color(0xFF4A5F85), line = Color(0xFFEAF6FD),
    well = Color(0xFFEAF6FD), track = Color(0xFFD6EBF8), segment = Color(0xFF10509A),
    pick = Color(0xFF0B1D3F), onPick = Color(0xFFFFFFFF), glyphOff = Color(0xFF7C93B8),
    dotOff = Color(0xFFC4DDEE), dotOpen = Color(0xFF22B573),
)

val DarkPalette = Palette(
    ground = Color(0xFF0B1D3F), card = Color(0xFF142B57), hero = Color(0xFF142B57),
    ink = Color(0xFFFFFFFF), inkSoft = Color(0xFFA9C4E8), line = Color(0xFF24427A),
    well = Color(0xFF0B1D3F), track = Color(0xFF24427A), segment = Color(0xFF9FD3F2),
    pick = Color(0xFFFFC93C), onPick = Color(0xFF0B1D3F), glyphOff = Color(0xFF7F9BCB),
    dotOff = Color(0xFF4E6DA6), dotOpen = Color(0xFF4ADE9B),
)

val LocalPalette = staticCompositionLocalOf { LightPalette }

/** Nunito, die runde Schrift der Web-App (auf dem iPhone: SF Pro Rounded). */
@OptIn(ExperimentalTextApi::class)
val Nunito = FontFamily(
    listOf(400, 600, 700, 800, 900).map { w ->
        Font(R.font.nunito, FontWeight(w), variationSettings = FontVariation.Settings(FontVariation.weight(w)))
    },
)

/** Schriftgrößen wie die Textstile von iOS; in sp, damit sie der Schriftgröße des Systems folgen. */
object Type {
    val largeTitle = 34.sp
    val title3 = 20.sp
    val headline = 17.sp
    val body = 17.sp
    val callout = 16.sp
    val subheadline = 15.sp
    val footnote = 13.sp
    val caption = 12.sp
    val caption2 = 11.sp

    val semibold = FontWeight.SemiBold
    val bold = FontWeight.Bold
    val heavy = FontWeight.ExtraBold
}

fun brand(size: TextUnit, weight: FontWeight = Type.semibold) =
    TextStyle(fontFamily = Nunito, fontSize = size, fontWeight = weight)

@Composable
fun EisGudeTheme(dark: Boolean = isSystemInDarkTheme(), content: @Composable () -> Unit) {
    val palette = if (dark) DarkPalette else LightPalette
    // Material liefert nur Bausteine wie Datumsauswahl und Schalter; die Farben kommen von der Marke.
    val scheme = if (dark) {
        darkColorScheme(
            primary = Brand.flutlicht, onPrimary = Brand.nacht,
            secondary = Brand.flutlicht, onSecondary = Brand.nacht,
            primaryContainer = palette.card, onPrimaryContainer = palette.ink,
            secondaryContainer = palette.well, onSecondaryContainer = palette.ink,
            background = palette.ground, onBackground = palette.ink,
            surface = palette.card, onSurface = palette.ink,
            surfaceVariant = palette.well, onSurfaceVariant = palette.inkSoft,
            surfaceContainerHigh = palette.card, surfaceContainer = palette.card,
            surfaceContainerHighest = palette.well,
            outline = palette.glyphOff,
        )
    } else {
        lightColorScheme(
            primary = Brand.nacht, onPrimary = Color.White,
            secondary = Brand.planblau, onSecondary = Color.White,
            primaryContainer = Brand.flutlicht, onPrimaryContainer = Brand.nacht,
            secondaryContainer = palette.ground, onSecondaryContainer = palette.ink,
            background = palette.ground, onBackground = palette.ink,
            surface = palette.card, onSurface = palette.ink,
            surfaceVariant = palette.well, onSurfaceVariant = palette.inkSoft,
            surfaceContainerHigh = palette.card, surfaceContainer = palette.card,
            surfaceContainerHighest = palette.track,
            outline = palette.glyphOff,
        )
    }
    val base = MaterialTheme.typography
    val typography = base.copy(
        displayLarge = base.displayLarge.copy(fontFamily = Nunito),
        displayMedium = base.displayMedium.copy(fontFamily = Nunito),
        displaySmall = base.displaySmall.copy(fontFamily = Nunito),
        headlineLarge = base.headlineLarge.copy(fontFamily = Nunito),
        headlineMedium = base.headlineMedium.copy(fontFamily = Nunito),
        headlineSmall = base.headlineSmall.copy(fontFamily = Nunito),
        titleLarge = base.titleLarge.copy(fontFamily = Nunito),
        titleMedium = base.titleMedium.copy(fontFamily = Nunito),
        titleSmall = base.titleSmall.copy(fontFamily = Nunito),
        bodyLarge = base.bodyLarge.copy(fontFamily = Nunito),
        bodyMedium = base.bodyMedium.copy(fontFamily = Nunito),
        bodySmall = base.bodySmall.copy(fontFamily = Nunito),
        labelLarge = base.labelLarge.copy(fontFamily = Nunito, fontWeight = FontWeight.ExtraBold),
        labelMedium = base.labelMedium.copy(fontFamily = Nunito, fontWeight = FontWeight.ExtraBold),
        labelSmall = base.labelSmall.copy(fontFamily = Nunito),
    )
    CompositionLocalProvider(LocalPalette provides palette) {
        MaterialTheme(colorScheme = scheme, typography = typography, content = content)
    }
}

fun cubitoRes(mood: Mood): Int = when (mood) {
    Mood.OPEN -> R.drawable.cubito_offen
    Mood.LAST_ROUND -> R.drawable.cubito_letzte_runde
    Mood.SOON -> R.drawable.cubito_gleich
    Mood.CLOSED -> R.drawable.cubito_zu
    Mood.UNKNOWN -> R.drawable.cubito_kein_plan
}

/** Cubito in der Stimmung, die zur Lage passt. Schmuck – der Zustand steht immer auch als Text da. */
@Composable
fun Cubito(mood: Mood, modifier: Modifier = Modifier) {
    Image(painterResource(cubitoRes(mood)), contentDescription = null, modifier = modifier)
}
