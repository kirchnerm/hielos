package de.kirchnerm.hielos.ui

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import de.kirchnerm.hielos.kit.Mood

// Gegenstück zu Hielos/AreaGlyph.swift.

/**
 * Kleines Zeichen je Fläche, von oben gesehen: Hallen tragen ein Dach, draußen nicht; der Ring ist ein Ring.
 * Grün gefüllt heißt offen, gelb macht gleich zu. Ohne [mood] neutral, z. B. neben einem Schalter.
 */
@Composable
fun AreaGlyph(areaId: String, mood: Mood?, modifier: Modifier = Modifier) {
    val p = Brand.p
    val outline = when (mood) {
        Mood.OPEN, Mood.LAST_ROUND -> Brand.nacht
        Mood.SOON -> p.segment
        Mood.CLOSED, Mood.UNKNOWN -> p.glyphOff
        null -> p.ink
    }
    val fill = when (mood) {
        Mood.OPEN -> Brand.eisgruen
        Mood.LAST_ROUND -> Brand.flutlicht
        else -> p.well
    }
    Canvas(modifier.decorative()) {
        // Gezeichnet in einem Feld von 48 × 36 Einheiten.
        val unit = minOf(size.width / 48f, size.height / 36f)
        translate((size.width - 48 * unit) / 2, (size.height - 36 * unit) / 2) {
            scale(unit, unit, pivot = Offset.Zero) {
                val pen = Stroke(width = 2.5f, cap = StrokeCap.Round, join = StrokeJoin.Round)

                fun pill(x: Float, y: Float, w: Float, h: Float) {
                    val path = Path().apply { addRoundRect(RoundRect(x, y, x + w, y + h, CornerRadius(h / 2))) }
                    drawPath(path, fill)
                    drawPath(path, outline, style = pen)
                }

                fun roof(x0: Float, x1: Float, y: Float, rise: Float) {
                    val path = Path().apply {
                        moveTo(x0, y)
                        quadraticTo((x0 + x1) / 2, y - rise, x1, y)
                    }
                    drawPath(path, outline, style = pen)
                }

                when (areaId) {
                    "grosse-halle" -> {
                        roof(6f, 42f, 7f, 9f)
                        pill(3f, 12f, 42f, 21f)
                    }
                    "kleine-halle" -> {
                        roof(12f, 36f, 11f, 7f)
                        pill(10f, 16f, 28f, 17f)
                    }
                    "aussenring" -> {
                        val ring = Path().apply {
                            addRoundRect(RoundRect(6.5f, 8.5f, 41.5f, 28.5f, CornerRadius(10f)))
                        }
                        drawPath(ring, outline, style = Stroke(width = 10f))
                        drawPath(ring, fill, style = Stroke(width = 5f))
                    }
                    else -> pill(3f, 9f, 42f, 21f)
                }
            }
        }
    }
}
