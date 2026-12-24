package com.bismancatholic.cana.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChildCare
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.bismancatholic.cana.UiState
import com.bismancatholic.cana.core.ChartData
import com.bismancatholic.cana.core.ChartInterpreter
import com.bismancatholic.cana.core.ChartMethod
import com.bismancatholic.cana.core.DayEntry
import com.bismancatholic.cana.core.DayInterpretation
import com.bismancatholic.cana.core.FertilityPhase
import com.bismancatholic.cana.core.Notation
import com.bismancatholic.cana.core.PeakEstimator
import com.bismancatholic.cana.core.PeakMark
import com.bismancatholic.cana.core.PeakOutlook
import com.bismancatholic.cana.core.TemperatureUnit
import com.bismancatholic.cana.core.recordKey
import com.bismancatholic.cana.core.shortLabel
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChartScreen(
    state: UiState.Charts,
    onRefresh: () -> Unit,
    onSelect: (ChartData) -> Unit,
    onSignOut: () -> Unit,
    canChart: Boolean = false,
    onSaveDay: (ChartData, DayEntry, Boolean, (String?) -> Unit) -> Unit = { _, _, _, done -> done("This build can't chart.") },
    /** A day whose details open by themselves (the Play screenshots use it). */
    openDay: LocalDate? = null,
) {
    val chart = state.chart
    var menuOpen by remember { mutableStateOf(false) }
    var selected by remember { mutableStateOf<DayInterpretation?>(null) }
    var editing by remember { mutableStateOf<LocalDate?>(null) }
    val today = remember(state) { LocalDate.now() }
    val cycles = remember(chart, today) { chart?.interpret(today).orEmpty().reversed() }
    val outlook = remember(chart, cycles) {
        chart?.let { PeakEstimator.outlook(cycles.reversed(), it.info.method, it.info.options, today) }
    }
    LaunchedEffect(openDay, chart?.info?.recordKey) {
        selected = openDay?.let { date -> cycles.firstNotNullOfOrNull { it.interpretation.day(date) } }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(chart?.info?.title ?: "Cana", maxLines = 1, overflow = TextOverflow.Ellipsis)
                        chart?.let {
                            Text(it.info.method.displayName, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                },
                actions = {
                    IconButton(onClick = onRefresh, enabled = !state.refreshing) { Icon(Icons.Filled.Refresh, contentDescription = "Refresh") }
                    IconButton(onClick = { menuOpen = true }) { Icon(Icons.Filled.MoreVert, contentDescription = "More") }
                    DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                        if (state.snapshot.charts.size > 1) {
                            state.snapshot.charts.forEach { c ->
                                DropdownMenuItem(
                                    text = { Text(c.info.title + if (c.info.isSharedWithMe) " (shared with you)" else "") },
                                    onClick = { menuOpen = false; onSelect(c) },
                                )
                            }
                            HorizontalDivider()
                        }
                        DropdownMenuItem(text = { Text("Sign out") }, onClick = { menuOpen = false; onSignOut() })
                    }
                },
            )
        },
    ) { padding ->
        Column(Modifier.fillMaxSize().padding(padding)) {
            if (state.refreshing) LinearProgressIndicator(Modifier.fillMaxWidth())
            state.message?.let {
                Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp, 8.dp))
            }
            if (chart == null) {
                Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                    Text(
                        "There's no Cana chart in this iCloud account yet. Start one in Cana on your iPhone, or ask your spouse to share theirs with you.",
                        textAlign = TextAlign.Center,
                    )
                }
                return@Column
            }
            LazyColumn(contentPadding = PaddingValues(bottom = 24.dp)) {
                item { TodayCard(cycles.firstOrNull(), chart, today, outlook, onChart = if (canChart) ({ editing = today }) else null) }
                items(cycles, key = { it.input.start.toString() }) { cycle ->
                    CycleSection(cycle, chart, today, onDay = { selected = it })
                }
                item {
                    Text(
                        (
                            if (canChart) {
                                "Tap a day to see it or chart it. This test build charts in iCloud's Development data, never your real chart. "
                            } else {
                                "This app shows your chart; chart in Cana on your iPhone, iPad or Mac. "
                            }
                            ) + "Pull in changes with Refresh. Stamps, Peak and phases are suggestions from each method's rules, not medical advice.",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(16.dp),
                    )
                }
            }
        }
    }

    selected?.let { day ->
        ModalBottomSheet(onDismissRequest = { selected = null }) {
            DayDetails(
                day,
                chart?.info?.method ?: ChartMethod.CREIGHTON,
                chart?.info?.unit ?: TemperatureUnit.FAHRENHEIT,
                onEdit = if (canChart && chart != null) ({ selected = null; editing = day.date }) else null,
            )
        }
    }

    val editDate = editing
    if (chart != null && editDate != null) {
        DayEditor(
            chart = chart,
            initialDate = editDate,
            role = chart.info.role(state.snapshot.userRecordName),
            onSave = { entry, startsCycle, done -> onSaveDay(chart, entry, startsCycle, done) },
            onClose = { editing = null },
        )
    }
}

@Composable
private fun TodayCard(
    current: ChartInterpreter.InterpretedCycle?,
    chart: ChartData,
    today: LocalDate,
    outlook: PeakOutlook?,
    onChart: (() -> Unit)?,
) {
    val day = current?.interpretation?.day(today)
    Card(Modifier.fillMaxWidth().padding(16.dp)) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            StampView(day, chart.info.method.usesStamps, size = 44)
            Spacer(Modifier.width(16.dp))
            Column {
                Text("Today", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (day != null) {
                    Text("Cycle day ${day.cycleDay}", style = MaterialTheme.typography.titleLarge)
                    Text(if (day.entry == null) "Not charted yet" else day.phase.label)
                } else {
                    Text("No cycle yet", style = MaterialTheme.typography.titleLarge)
                }
                chart.lastUpdatedMillis?.let {
                    val updated = java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneId.systemDefault())
                    Text(
                        "Last charted " + updated.format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)),
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                onChart?.let {
                    Button(onClick = it, modifier = Modifier.padding(top = 8.dp)) {
                        Text(if (day?.entry == null) "Chart today" else "Edit today")
                    }
                }
            }
        }
        outlook?.let { PeakOutlookSection(it) }
    }
}

/** Predictable Peak Day, under today. The couple turns it on in Cana on iPhone, iPad or Mac. */
@Composable
private fun PeakOutlookSection(outlook: PeakOutlook) {
    Column(Modifier.padding(start = 16.dp, end = 16.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        HorizontalDivider(Modifier.padding(bottom = 8.dp))
        Text(
            outlook.headline,
            style = MaterialTheme.typography.titleSmall,
            color = if (outlook.level == PeakOutlook.Level.SOON) CanaColors.teal else MaterialTheme.colorScheme.onSurface,
        )
        outlook.lines.forEach { Text(it, style = MaterialTheme.typography.bodyMedium) }
        Text(PeakOutlook.FOOTNOTE, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun CycleSection(cycle: ChartInterpreter.InterpretedCycle, chart: ChartData, today: LocalDate, onDay: (DayInterpretation) -> Unit) {
    val input = cycle.input
    val interp = cycle.interpretation
    val start = input.start.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
    val title = input.length?.let { "$start · $it days" } ?: "$start · current"
    val method = chart.info.method
    Column(Modifier.padding(vertical = 8.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 16.dp))
        input.interruption?.let {
            Text(it.label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 16.dp))
        }
        val listState = rememberLazyListState()
        val todayIndex = interp.days.indexOfFirst { it.date == today }
        LaunchedEffect(interp.start) {
            // Open the current cycle at today, like a paper chart opened to the newest column.
            if (todayIndex > 3) listState.scrollToItem(todayIndex - 3)
        }
        LazyRow(state = listState, contentPadding = PaddingValues(horizontal = 12.dp)) {
            items(interp.days, key = { it.date.toString() }) { day ->
                DayColumn(day, method, chart.info.unit, isToday = day.date == today, onClick = { onDay(day) })
            }
        }
        if (method.usesTemperatureChart && interp.days.any { it.entry?.temperatureCelsius != null }) {
            TemperatureChart(interp.days, interp.coverline, chart.info.unit)
        }
        interp.summary.forEach {
            Text("• $it", style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(horizontal = 16.dp, vertical = 1.dp))
        }
        HorizontalDivider(Modifier.padding(top = 12.dp))
    }
}

/** One column of the chart: cycle day, date, stamp, notation, temperature, tests, and an I for intercourse. */
@Composable
private fun DayColumn(day: DayInterpretation, method: ChartMethod, unit: TemperatureUnit, isToday: Boolean, onClick: () -> Unit) {
    val highlight = if (isToday) CanaColors.teal.copy(alpha = 0.15f) else Color.Transparent
    Column(
        Modifier.width(48.dp).background(highlight, RoundedCornerShape(6.dp)).clickable(onClick = onClick).padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Text("${day.cycleDay}", fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(day.date.shortLabel, fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        StampView(day, method.usesStamps, size = 30, centerText = if (method == ChartMethod.MARQUETTE) day.entry?.monitor?.letter else null)
        Text(Notation.mucus(day.entry, method), fontSize = 10.sp, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center, maxLines = 3,
            modifier = Modifier.height(36.dp))
        Text(Notation.temperature(day.entry, unit), fontSize = 10.sp, modifier = Modifier.height(14.dp))
        Text(Notation.hormones(day.entry, includeMonitor = method != ChartMethod.MARQUETTE), fontSize = 9.sp, fontWeight = FontWeight.SemiBold,
            maxLines = 1, modifier = Modifier.height(13.dp))
        Text("I", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = if (day.entry?.intercourse == true) MaterialTheme.colorScheme.onSurface else Color.Transparent)
    }
}

/**
 * The stamp for a day, like the stickers on a paper chart. Creighton and Billings show their stamp
 * color (with a baby on white, green and yellow baby stamps); the other methods show the phase color.
 * P / 1 / 2 / 3, or a Marquette monitor reading, goes on top.
 */
@Composable
fun StampView(day: DayInterpretation?, usesStamps: Boolean, size: Int, centerText: String? = null) {
    val shape = RoundedCornerShape((size * 0.24f).dp)
    val background = when {
        day == null -> Color.Transparent
        usesStamps -> day.stamp?.let { CanaColors.fill(it) } ?: if (day.entry == null) Color.Transparent else Color.Gray.copy(alpha = 0.15f)
        day.entry == null && day.phase == FertilityPhase.UNKNOWN -> Color.Transparent
        else -> CanaColors.fill(day.phase)
    }
    val foreground = when {
        day == null -> MaterialTheme.colorScheme.onSurface
        usesStamps -> CanaColors.onStamp(day.stamp).takeIf { it != Color.Unspecified } ?: MaterialTheme.colorScheme.onSurface
        else -> CanaColors.onPhase(day.phase)
    }
    Box(
        Modifier.width(size.dp).height((size * 1.4f).dp).background(background, shape)
            .border(BorderStroke(1.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.45f)), shape),
        contentAlignment = Alignment.Center,
    ) {
        if (usesStamps && day?.stamp?.hasBaby == true) {
            Icon(
                Icons.Filled.ChildCare,
                contentDescription = null,
                tint = foreground.copy(alpha = if (day.peakMark == null) 1f else 0.3f),
                modifier = Modifier.size((size * 0.75f).dp),
            )
        }
        val label = day?.peakMark?.label ?: centerText
        if (label != null) {
            Text(label, color = foreground, fontWeight = FontWeight.Black, fontSize = (size * if (day?.peakMark != null) 0.5f else 0.42f).sp)
        }
    }
}

@Composable
private fun TemperatureChart(days: List<DayInterpretation>, coverline: Double?, unit: TemperatureUnit) {
    val points = days.mapNotNull { d -> d.entry?.temperatureCelsius?.let { Triple(d.cycleDay, it, d.entry?.temperatureExcluded == true) } }
    if (points.isEmpty()) return
    val values = points.map { it.second } + listOfNotNull(coverline)
    val low = values.min() - 0.1
    val high = values.max() + 0.1
    val lineColor = MaterialTheme.colorScheme.primary
    val coverColor = CanaColors.coral
    val total = days.size.coerceAtLeast(2)
    Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
        Text("Temperature (${unit.symbol})", style = MaterialTheme.typography.labelMedium)
        Canvas(Modifier.fillMaxWidth().height(120.dp)) {
            fun x(cycleDay: Int) = (cycleDay - 1) / (total - 1).toFloat() * size.width
            fun y(c: Double) = ((high - c) / (high - low)).toFloat() * size.height
            coverline?.let {
                drawLine(coverColor, Offset(0f, y(it)), Offset(size.width, y(it)), strokeWidth = 2f,
                    pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
            }
            val used = points.filterNot { it.third }
            used.zipWithNext().forEach { (a, b) -> drawLine(lineColor, Offset(x(a.first), y(a.second)), Offset(x(b.first), y(b.second)), strokeWidth = 3f) }
            points.forEach { (day, c, excluded) ->
                drawCircle(if (excluded) Color.Gray else lineColor, radius = 5f, center = Offset(x(day), y(c)))
            }
        }
        coverline?.let {
            Text("Coverline ${unit.format(it)}", style = MaterialTheme.typography.bodySmall, color = coverColor)
        }
    }
}

@Composable
private fun DayDetails(day: DayInterpretation, method: ChartMethod, unit: TemperatureUnit, onEdit: (() -> Unit)?) {
    val e = day.entry
    Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 32.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(day.date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL)), style = MaterialTheme.typography.titleLarge)
        Text("Cycle day ${day.cycleDay} · ${day.phase.label}")
        if (method.usesStamps) day.stamp?.let { Text("Stamp: ${it.label}") }
        day.peakMark?.let { Text(if (it == PeakMark.Peak) "Peak day" else "Count of three: day ${it.label}") }
        if (e == null) {
            Text("Nothing charted this day.", color = MaterialTheme.colorScheme.onSurfaceVariant)
        } else {
            e.bleeding?.let { Text("Bleeding: ${it.label}") }
            e.mucus?.let { Text("Mucus: ${it.creightonCode} (${it.billingsDescription})") }
            e.temperatureCelsius?.let { c ->
                val time = e.temperatureMinutes?.let { m -> " at %d:%02d".format(m / 60, m % 60) } ?: ""
                Text("Temperature: ${unit.format(c)} ${unit.symbol}$time${if (e.temperatureExcluded) " (left out of the rules)" else ""}")
            }
            e.monitor?.let { Text("Monitor: ${it.label}") }
            e.lhStrip?.let { Text("LH strip: ${it.label}") }
            e.pdgStrip?.let { Text("PdG strip: ${it.label}") }
            listOfNotNull(e.lhLevel?.let { "LH $it" }, e.e3gLevel?.let { "E3G $it" }, e.pdgLevel?.let { "PdG $it" })
                .takeIf { it.isNotEmpty() }?.let { Text("Hormone levels: ${it.joinToString(", ")}") }
            e.cervix?.takeUnless { it.isEmpty }?.let { c ->
                Text("Cervix: " + listOfNotNull(c.position?.label, c.firmness?.label, c.opening?.label).joinToString(", "))
            }
            e.pregnancyTest?.let { Text("Pregnancy test: ${it.label}") }
            if (e.intercourse) Text("Intercourse")
            if (e.markedPeak) Text("Marked as Peak")
            e.note?.takeIf { it.isNotBlank() }?.let { Text("Note: $it") }
        }
        day.notes.forEach { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        onEdit?.let {
            Button(onClick = it, modifier = Modifier.padding(top = 8.dp)) { Text(if (e == null) "Chart this day" else "Edit this day") }
        }
    }
}
