package de.kirchnerm.hielos.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.windowInsetsTopHeight
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import de.kirchnerm.hielos.R
import de.kirchnerm.hielos.ScheduleStore
import de.kirchnerm.hielos.kit.AreaStatus
import de.kirchnerm.hielos.kit.Change
import de.kirchnerm.hielos.kit.HielosFormat
import de.kirchnerm.hielos.kit.Mood
import kotlinx.coroutines.launch
import java.time.Instant

// Gegenstück zu Hielos/Components.swift.

/** Rahmen jedes Tabs: Grund in Eis bzw. Nachtblau, Inhalt scrollt als eine Spalte von Karten. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Screen(onRefresh: (suspend () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    val column = @Composable {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .statusBarsPadding()
                .padding(start = 16.dp, end = 16.dp, bottom = 28.dp),
            content = content,
        )
    }
    Box(Modifier.fillMaxSize().background(Brand.p.ground)) {
        if (onRefresh == null) {
            column()
        } else {
            PullToRefreshBox(
                isRefreshing = refreshing,
                onRefresh = {
                    scope.launch {
                        refreshing = true
                        try { onRefresh() } finally { refreshing = false }
                    }
                },
            ) { column() }
        }
        // Grund unter der Statusleiste, damit gescrollter Inhalt nicht unter der Uhr durchläuft.
        Box(Modifier.fillMaxWidth().windowInsetsTopHeight(WindowInsets.statusBars).background(Brand.p.ground.copy(alpha = 0.94f)))
    }
}

/** Weiße (bzw. dunkelblaue) Karte mit der Rundung einer Bande. */
@Composable
fun Card(
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(14.dp),
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Brand.p.card)
            .padding(padding),
        content = content,
    )
}

/** Überschrift über einer Karte. */
@Composable
fun SectionTitle(text: String) {
    Text(
        text.uppercase(),
        style = brand(Type.footnote, Type.heavy).copy(letterSpacing = 1.2.sp),
        color = Brand.p.inkSoft,
        modifier = Modifier
            .padding(start = 6.dp, end = 6.dp, top = 24.dp, bottom = 8.dp)
            .semantics { heading() },
    )
}

/**
 * Überschrift in einer Zeile; die Schrift darf dafür bis [minSize] schrumpfen. Reicht auch das nicht
 * (sehr große Systemschrift), bricht sie in zwei Zeilen um.
 */
@Composable
fun FitTitle(text: String, style: TextStyle, minSize: androidx.compose.ui.unit.TextUnit, modifier: Modifier = Modifier) {
    var twoLines by remember(text) { mutableStateOf(false) }
    if (twoLines) {
        Text(text, style = style, modifier = modifier)
    } else {
        BasicText(
            text,
            style = style,
            maxLines = 1,
            softWrap = false,
            autoSize = TextAutoSize.StepBased(minFontSize = minSize, maxFontSize = style.fontSize),
            onTextLayout = { if (it.hasVisualOverflow) twoLines = true },
            modifier = modifier,
        )
    }
}

/**
 * Text in einer Zeile, solange er passt – sonst bricht er an [breakAt] um
 * (wie `ViewThatFits` auf dem iPhone).
 */
@Composable
fun FitOrBreak(text: String, style: TextStyle, color: Color, breakAt: String = " · ", replacement: String = "\n") {
    var broken by remember(text) { mutableStateOf(false) }
    Text(
        if (broken) text.replace(breakAt, replacement) else text,
        style = style,
        color = color,
        maxLines = if (broken) Int.MAX_VALUE else 1,
        softWrap = broken,
        onTextLayout = { if (!broken && it.hasVisualOverflow) broken = true },
    )
}

/** Kopfkarte: Datum, Cubitos Gruß, ein Satz zur Lage – und Cubito selbst, der oben herausschaut. */
@Composable
fun HeroCard(
    dateLine: String,
    mood: Mood,
    greeting: String,
    summary: String,
    modifier: Modifier = Modifier,
    cubitoSize: Dp = 164.dp,
) {
    val peek = cubitoSize * 0.26f
    Box(modifier.fillMaxWidth().semantics(mergeDescendants = true) {}) {
        Box(
            Modifier
                .padding(top = peek)
                .fillMaxWidth()
                .clip(RoundedCornerShape(30.dp))
                .background(Brand.p.hero),
        ) {
            SkateTraces(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(34.dp))
            Column(
                Modifier.padding(start = 22.dp, top = 22.dp, bottom = 40.dp, end = 22.dp + cubitoSize - 28.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    dateLine,
                    style = brand(Type.subheadline, Type.heavy),
                    color = Brand.onNightSoft,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                // Kurze Grüße („Eis gude!“) bleiben in einer Zeile und werden auf schmalen Geräten
                // lieber etwas kleiner; lange („Gleich geht’s los.“) dürfen umbrechen.
                val short = greeting.length <= 10
                BasicText(
                    greeting,
                    style = brand(40.sp).copy(
                        color = if (mood == Mood.OPEN || mood == Mood.LAST_ROUND) Brand.flutlicht else Brand.onNight,
                        lineHeight = 44.sp,
                    ),
                    maxLines = if (short) 1 else 2,
                    autoSize = TextAutoSize.StepBased(minFontSize = 28.sp, maxFontSize = 40.sp),
                )
                Text(summary, style = brand(Type.body, Type.bold), color = Brand.onNight)
            }
        }
        Cubito(mood, Modifier.align(Alignment.TopEnd).offset(x = 4.dp).size(cubitoSize))
    }
}

/** Zwei Kufenspuren nebeneinander: dünn, rund, nie gerade. */
@Composable
fun SkateTraces(modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val swing = size.height * 0.4f
        val shift = 9.dp.toPx()
        for (s in listOf(0f, shift)) {
            val y = size.height * 0.42f + s
            val path = Path().apply {
                moveTo(16.dp.toPx(), y)
                cubicTo(
                    size.width * 0.32f, y - swing,
                    size.width * 0.6f, y + swing,
                    size.width - 16.dp.toPx(), y - swing * 0.5f,
                )
            }
            drawPath(path, Brand.trace, style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round))
        }
    }
}

/** Eine Fläche als Karte: Zeichen, Name, Erklärung, Statuspille. */
@Composable
fun AreaCard(status: AreaStatus, now: Instant, format: HielosFormat) {
    val mood = status.state.mood(now)
    Card(
        Modifier.semantics(mergeDescendants = true) {},
        padding = PaddingValues(horizontal = 14.dp, vertical = 12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            AreaGlyph(status.area.id, mood, Modifier.size(44.dp, 33.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                Text(status.area.name, style = brand(Type.headline, Type.heavy), color = Brand.p.ink)
                // Passt die Erklärung nicht in eine Zeile, bricht sie am Trennpunkt um.
                FitOrBreak(format.detail(status.state, now), brand(Type.footnote), Brand.p.inkSoft)
            }
            StatusPill(mood, format.pill(mood))
        }
    }
}

/** „Offen“, „Letzte Runde“, „Gleich“, „Zu“, „Kein Plan“ – grün ist offen, gelb macht gleich zu. */
@Composable
fun StatusPill(mood: Mood, text: String) {
    val p = Brand.p
    val fg = when (mood) {
        Mood.OPEN, Mood.LAST_ROUND -> Brand.nacht
        Mood.SOON -> p.segment
        Mood.CLOSED, Mood.UNKNOWN -> p.inkSoft
    }
    val bg = when (mood) {
        Mood.OPEN -> Brand.eisgruen
        Mood.LAST_ROUND -> Brand.flutlicht
        Mood.SOON -> Color.Transparent
        Mood.CLOSED, Mood.UNKNOWN -> p.well
    }
    var m = Modifier.clip(CircleShape).background(bg)
    if (mood == Mood.SOON) m = m.border(2.dp, p.segment, CircleShape)
    Text(
        text,
        style = brand(Type.footnote, Type.heavy),
        color = fg,
        maxLines = 1,
        softWrap = false,
        modifier = m.padding(horizontal = 12.dp, vertical = 6.dp),
    )
}

/** Zeile für „Nächste 30 Minuten“: Pfeil, was passiert, darunter in wie vielen Minuten. */
@Composable
fun ChangeRow(change: Change, now: Instant, format: HielosFormat) {
    val opens = change.kind == Change.Kind.OPENS
    Row(
        Modifier.fillMaxWidth().padding(vertical = 11.dp).semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        IconBadge(if (opens) R.drawable.ic_arrow_up else R.drawable.ic_arrow_down, lit = opens, color = Brand.eisgruen)
        Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Text(format.changeTitle(change), style = brand(Type.callout, Type.heavy), color = Brand.p.ink)
            Text(format.changeCountdown(change, now), style = brand(Type.footnote), color = Brand.p.inkSoft)
        }
    }
}

/** Rundes Zeichen vor einer Zeile; farbig hinterlegt, wenn es leuchten soll (Öffnung: grün). */
@Composable
fun IconBadge(icon: Int, lit: Boolean = true, color: Color = Brand.flutlicht) {
    Box(
        Modifier.size(30.dp).clip(CircleShape).background(if (lit) color else Brand.p.well),
        contentAlignment = Alignment.Center,
    ) {
        Icon(painterResource(icon), null, tint = if (lit) Brand.nacht else Brand.p.inkSoft, modifier = Modifier.size(16.dp))
    }
}

/** Zeilen einer Karte untereinander, mit Trennlinien dazwischen. */
@Composable
fun <T> Rows(items: List<T>, row: @Composable (T) -> Unit) {
    Column {
        items.forEachIndexed { index, item ->
            if (index > 0) Box(Modifier.fillMaxWidth().height(2.dp).background(Brand.p.line))
            row(item)
        }
    }
}

/** Auswahl als Reihe von Knöpfen in einer Mulde. */
@Composable
fun <T> SegmentPicker(
    options: List<T>,
    selection: T,
    onSelect: (T) -> Unit,
    label: (T) -> String,
    modifier: Modifier = Modifier,
    well: Color = Brand.p.well,
    enabled: Boolean = true,
) {
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(well).padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        for (option in options) {
            val selected = option == selection
            Box(
                Modifier
                    .weight(1f)
                    .heightIn(min = 44.dp)
                    .clip(RoundedCornerShape(14.dp))
                    .background(if (selected) Brand.p.pick else Color.Transparent)
                    .selectable(selected = selected, enabled = enabled, role = Role.Tab) { onSelect(option) },
                contentAlignment = Alignment.Center,
            ) {
                BasicText(
                    label(option),
                    style = brand(Type.subheadline, Type.heavy).copy(
                        color = if (selected) Brand.p.onPick else Brand.p.ink,
                        textAlign = TextAlign.Center,
                    ),
                    maxLines = 1,
                    autoSize = TextAutoSize.StepBased(minFontSize = 10.sp, maxFontSize = Type.subheadline),
                    modifier = Modifier.padding(horizontal = 6.dp),
                )
            }
        }
    }
}

/** Fehler beim Laden, Hinweis auf die Quelle. */
@Composable
fun SourceFooter() {
    val store = ScheduleStore.get(LocalContext.current)
    val state by store.state.collectAsState()
    Column(Modifier.padding(start = 6.dp, end = 6.dp, top = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        state.lastError?.let { error ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_warning), null, tint = Brand.p.ink, modifier = Modifier.size(14.dp))
                Text(error, style = brand(Type.caption), color = Brand.p.ink)
            }
        }
        val link = buildAnnotatedString {
            append("Inoffiziell, ohne Gewähr. Quelle: ")
            withLink(
                LinkAnnotation.Url(
                    "https://www.eissporthalle-ffm.de/de/eislaufen",
                    TextLinkStyles(SpanStyle(color = Brand.p.segment, fontWeight = FontWeight.Bold)),
                ),
            ) { append("eissporthalle-ffm.de") }
        }
        Text(link, style = brand(Type.caption), color = Brand.p.inkSoft)
    }
}

/** Anzeige, solange noch gar kein Plan da ist: Cubito hat keinen. */
@Composable
fun NoScheduleView() {
    val store = ScheduleStore.get(LocalContext.current)
    val state by store.state.collectAsState()
    val scope = rememberCoroutineScope()
    Column(
        Modifier.fillMaxSize().background(Brand.p.ground).statusBarsPadding().padding(28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
    ) {
        Cubito(Mood.UNKNOWN, Modifier.size(208.dp))
        if (state.isLoading) {
            CircularProgressIndicator(color = Brand.p.ink)
            Text("Lade Plan …", style = brand(Type.body, Type.bold), color = Brand.p.ink)
        } else {
            Text("Kein Plan.", style = brand(Type.largeTitle), color = Brand.p.ink)
            Text(
                state.lastError ?: "Kein Netz, kein Plan.",
                style = brand(Type.callout),
                color = Brand.p.inkSoft,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(14.dp))
            PillButton("Nochmal schauen") { scope.launch { store.refresh() } }
        }
    }
}

/** Runder Knopf in der Farbe der Auswahl. */
@Composable
fun PillButton(text: String, onClick: () -> Unit) {
    Box(
        Modifier
            .heightIn(min = 48.dp)
            .clip(CircleShape)
            .background(Brand.p.pick)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 26.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = brand(Type.callout, Type.heavy), color = Brand.p.onPick)
    }
}

/** Schmuck, den Screenreader überspringen sollen. */
fun Modifier.decorative(): Modifier = clearAndSetSemantics { contentDescription = "" }

@Composable
fun Gap(height: Dp) = Spacer(Modifier.height(height))

@Composable
fun HGap(width: Dp) = Spacer(Modifier.width(width))
