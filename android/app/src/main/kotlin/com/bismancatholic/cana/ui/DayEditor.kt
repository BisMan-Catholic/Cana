package com.bismancatholic.cana.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.bismancatholic.cana.core.Biomarker
import com.bismancatholic.cana.core.Bleeding
import com.bismancatholic.cana.core.CervixFirmness
import com.bismancatholic.cana.core.CervixObservation
import com.bismancatholic.cana.core.CervixOpening
import com.bismancatholic.cana.core.CervixPosition
import com.bismancatholic.cana.core.ChartData
import com.bismancatholic.cana.core.ChartMethod
import com.bismancatholic.cana.core.ChartRole
import com.bismancatholic.cana.core.DayEntry
import com.bismancatholic.cana.core.MonitorReading
import com.bismancatholic.cana.core.MucusColor
import com.bismancatholic.cana.core.MucusConsistency
import com.bismancatholic.cana.core.MucusObservation
import com.bismancatholic.cana.core.ObservationFrequency
import com.bismancatholic.cana.core.Sensation
import com.bismancatholic.cana.core.Stretch
import com.bismancatholic.cana.core.TestResult
import com.bismancatholic.cana.core.suggestsNewCycle
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Charts one day, like the Apple app's LogDayView: only the signs the chart's method uses are shown,
 * and saving writes the day (and its cycle start) to iCloud.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun DayEditor(
    chart: ChartData,
    initialDate: LocalDate,
    role: ChartRole?,
    onSave: (entry: DayEntry, startsCycle: Boolean, onDone: (String?) -> Unit) -> Unit,
    onClose: () -> Unit,
) {
    val method = chart.info.method
    val unit = chart.info.unit
    fun tracks(marker: Biomarker) = chart.info.options.tracks(marker, method)

    var date by remember { mutableStateOf(initialDate) }
    var draft by remember { mutableStateOf(chart.entries[initialDate] ?: DayEntry(date = initialDate)) }
    var startsCycle by remember { mutableStateOf(initialDate in chart.cycleStarts) }
    var touchedCycle by remember { mutableStateOf(false) }
    // The field shows the temperature rounded; the saved value stays exact unless it's retyped.
    var originalCelsius by remember { mutableStateOf(draft.temperatureCelsius) }
    var temperatureText by remember { mutableStateOf(draft.temperatureCelsius?.let(unit::format) ?: "") }
    var temperatureMinutes by remember { mutableIntStateOf(draft.temperatureMinutes ?: 6 * 60) }
    var levels by remember { mutableStateOf(Levels.of(draft)) }
    var saving by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var pickingDate by remember { mutableStateOf(false) }
    var pickingTime by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }

    fun load(day: LocalDate) {
        date = day
        draft = chart.entries[day] ?: DayEntry(date = day)
        startsCycle = day in chart.cycleStarts
        touchedCycle = false
        originalCelsius = draft.temperatureCelsius
        temperatureText = draft.temperatureCelsius?.let(unit::format) ?: ""
        temperatureMinutes = draft.temperatureMinutes ?: 6 * 60
        levels = Levels.of(draft)
        error = null
    }

    fun setBleeding(bleeding: Bleeding?) {
        draft = draft.copy(bleeding = bleeding)
        if (!touchedCycle) startsCycle = date in chart.cycleStarts || chart.suggestsNewCycle(draft)
    }

    val parsedCelsius: Double? = when {
        originalCelsius != null && temperatureText == unit.format(originalCelsius!!) -> originalCelsius
        else -> unit.parseCelsius(temperatureText)
    }
    val temperatureInvalid = temperatureText.isNotBlank() && parsedCelsius == null

    fun save(entry: DayEntry, cycle: Boolean) {
        saving = true
        error = null
        onSave(entry, cycle) { problem ->
            saving = false
            if (problem == null) onClose() else error = problem
        }
    }

    fun saveDraft() {
        var entry = draft.copy(date = date, lhLevel = levels.lh(), e3gLevel = levels.e3g(), pdgLevel = levels.pdg())
        entry = when {
            parsedCelsius != null -> entry.copy(temperatureCelsius = parsedCelsius, temperatureMinutes = temperatureMinutes)
            temperatureText.isBlank() -> entry.copy(temperatureCelsius = null, temperatureMinutes = null)
            else -> entry
        }
        save(entry, startsCycle)
    }

    Dialog(onDismissRequest = { if (!saving) onClose() }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(Modifier.fillMaxSize()) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text(date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))) },
                        navigationIcon = {
                            IconButton(onClick = onClose, enabled = !saving) { Icon(Icons.Filled.Close, contentDescription = "Cancel") }
                        },
                        actions = {
                            TextButton(onClick = { saveDraft() }, enabled = !saving && !temperatureInvalid) { Text("Save") }
                        },
                    )
                },
            ) { padding ->
                Column(
                    Modifier.fillMaxSize().padding(padding).imePadding().verticalScroll(rememberScrollState())
                        .padding(horizontal = 16.dp).padding(bottom = 32.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    if (saving) LinearProgressIndicator(Modifier.fillMaxWidth())
                    error?.let { Text(it, color = MaterialTheme.colorScheme.error) }

                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Date", Modifier.weight(1f))
                        OutlinedButton(onClick = { pickingDate = true }) {
                            Text(date.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)))
                        }
                    }
                    if (role == ChartRole.HUSBAND) {
                        Text(
                            "Record what ${chart.info.wifeName ?: "your wife"} observed today.",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }

                    Section("Bleeding") {
                        Choices(listOf<Bleeding?>(null) + Bleeding.entries, draft.bleeding, { it?.code ?: "None" }, ::setBleeding)
                        draft.bleeding?.let { Hint(it.label) }
                        Toggle("First day of a new cycle", startsCycle) { startsCycle = it; touchedCycle = true }
                    }

                    if (tracks(Biomarker.MUCUS)) {
                        Section("Cervical mucus") {
                            val mucus = draft.mucus
                            Toggle("Observed today", mucus != null) { on -> draft = draft.copy(mucus = if (on) mucus ?: MucusObservation() else null) }
                            if (mucus != null) {
                                fun set(m: MucusObservation) { draft = draft.copy(mucus = m) }
                                Label("Sensation")
                                Choices(Sensation.entries, mucus.sensation, { it.label }) { set(mucus.copy(sensation = it)) }
                                Toggle(if (method == ChartMethod.CREIGHTON) "Lubricative" else "Slippery / lubricative", mucus.lubricative) {
                                    set(mucus.copy(lubricative = it))
                                }
                                Label("Stretch")
                                Choices(Stretch.entries, mucus.stretch, { it.label }) { set(mucus.copy(stretch = it)) }
                                if (mucus.hasMucus) {
                                    Label("Color")
                                    MultiChoices(MucusColor.entries, mucus.colors, { it.label }) { set(mucus.copy(colors = it)) }
                                    Label("Consistency")
                                    MultiChoices(MucusConsistency.entries, mucus.consistencies, { it.label }) { set(mucus.copy(consistencies = it)) }
                                }
                                if (method == ChartMethod.CREIGHTON) {
                                    Label("Times seen")
                                    Choices(listOf<ObservationFrequency?>(null) + ObservationFrequency.entries, mucus.frequency, { it?.label ?: "—" }) {
                                        set(mucus.copy(frequency = it))
                                    }
                                }
                                Text(
                                    when (method) {
                                        ChartMethod.CREIGHTON, ChartMethod.MARQUETTE, ChartMethod.BOSTON_CROSS_CHECK -> "Creighton code: ${mucus.creightonCode}"
                                        ChartMethod.BILLINGS -> "Billings: ${mucus.billingsDescription}"
                                        ChartMethod.COUPLE_TO_COUPLE, ChartMethod.SYMPTO_THERMAL -> "Mucus: ${mucus.quality.symptoThermalSymbol}"
                                    },
                                    fontFamily = FontFamily.Monospace,
                                    style = MaterialTheme.typography.bodyMedium,
                                )
                            } else {
                                Hint("Record the most fertile sign of the day.")
                            }
                        }
                    }

                    if (tracks(Biomarker.TEMPERATURE)) {
                        Section("Waking temperature") {
                            OutlinedTextField(
                                value = temperatureText,
                                onValueChange = { temperatureText = it },
                                label = { Text("Temperature (${unit.symbol})") },
                                singleLine = true,
                                isError = temperatureInvalid,
                                supportingText = if (temperatureInvalid) ({ Text("That doesn't look like a body temperature.") }) else null,
                                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Taken at", Modifier.weight(1f))
                                OutlinedButton(onClick = { pickingTime = true }) { Text("%d:%02d".format(temperatureMinutes / 60, temperatureMinutes % 60)) }
                            }
                            Toggle("Leave out (illness, late, poor sleep)", draft.temperatureExcluded) { draft = draft.copy(temperatureExcluded = it) }
                        }
                    }

                    if (tracks(Biomarker.MONITOR) || tracks(Biomarker.LH_STRIP) || tracks(Biomarker.PDG_STRIP) || tracks(Biomarker.HORMONE_LEVELS)) {
                        Section("Hormone tests") {
                            if (tracks(Biomarker.MONITOR)) {
                                Label("Monitor")
                                Choices(listOf<MonitorReading?>(null) + MonitorReading.entries, draft.monitor, { it?.label ?: "—" }) { draft = draft.copy(monitor = it) }
                            }
                            if (tracks(Biomarker.LH_STRIP)) {
                                Label("LH strip")
                                Choices(listOf<TestResult?>(null) + TestResult.entries, draft.lhStrip, { it?.label ?: "—" }) { draft = draft.copy(lhStrip = it) }
                            }
                            if (tracks(Biomarker.PDG_STRIP)) {
                                Label("PdG strip")
                                Choices(listOf<TestResult?>(null) + TestResult.entries, draft.pdgStrip, { it?.label ?: "—" }) { draft = draft.copy(pdgStrip = it) }
                            }
                            if (tracks(Biomarker.HORMONE_LEVELS)) {
                                NumberField("LH (mIU/mL)", levels.lhText) { levels = levels.copy(lhText = it) }
                                NumberField("E3G (ng/mL)", levels.e3gText) { levels = levels.copy(e3gText = it) }
                                NumberField("PdG (µg/mL)", levels.pdgText) { levels = levels.copy(pdgText = it) }
                            }
                        }
                    }

                    if (tracks(Biomarker.CERVIX)) {
                        Section("Cervix") {
                            val cervix = draft.cervix ?: CervixObservation()
                            fun set(c: CervixObservation) { draft = draft.copy(cervix = c.takeUnless { it.isEmpty }) }
                            Label("Position")
                            Choices(listOf<CervixPosition?>(null) + CervixPosition.entries, cervix.position, { it?.label ?: "—" }) { set(cervix.copy(position = it)) }
                            Label("Firmness")
                            Choices(listOf<CervixFirmness?>(null) + CervixFirmness.entries, cervix.firmness, { it?.label ?: "—" }) { set(cervix.copy(firmness = it)) }
                            Label("Opening")
                            Choices(listOf<CervixOpening?>(null) + CervixOpening.entries, cervix.opening, { it?.label ?: "—" }) { set(cervix.copy(opening = it)) }
                        }
                    }

                    Section("More") {
                        Toggle("Intercourse", draft.intercourse) { draft = draft.copy(intercourse = it) }
                        Toggle("Mark as Peak day", draft.markedPeak) { draft = draft.copy(markedPeak = it) }
                        Label("Pregnancy test")
                        Choices(listOf<TestResult?>(null) + TestResult.entries, draft.pregnancyTest, { it?.label ?: "—" }) { draft = draft.copy(pregnancyTest = it) }
                        OutlinedTextField(
                            value = draft.note ?: "",
                            onValueChange = { draft = draft.copy(note = it.ifEmpty { null }) },
                            label = { Text("Note") },
                            maxLines = 4,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Hint(
                            "Marking the Peak overrides the Peak Cana suggests for this cycle. A positive pregnancy test ends the cycle on this day; " +
                                "the chart shows the pregnancy until the next cycle starts.",
                        )
                    }

                    if (chart.entries.containsKey(date)) {
                        HorizontalDivider()
                        TextButton(onClick = { confirmClear = true }, enabled = !saving) {
                            Text("Clear this day", color = MaterialTheme.colorScheme.error)
                        }
                    }
                }
            }
        }
    }

    if (pickingDate) {
        val latest = LocalDate.now().plusDays(1)
        val state = rememberDatePickerState(
            initialSelectedDateMillis = date.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                    !Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isAfter(latest)
            },
        )
        DatePickerDialog(
            onDismissRequest = { pickingDate = false },
            confirmButton = {
                TextButton(onClick = {
                    pickingDate = false
                    state.selectedDateMillis?.let { load(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                }) { Text("OK") }
            },
            dismissButton = { TextButton(onClick = { pickingDate = false }) { Text("Cancel") } },
        ) {
            DatePicker(state = state)
        }
    }

    if (pickingTime) {
        val state = rememberTimePickerState(initialHour = temperatureMinutes / 60, initialMinute = temperatureMinutes % 60)
        AlertDialog(
            onDismissRequest = { pickingTime = false },
            confirmButton = {
                TextButton(onClick = {
                    temperatureMinutes = state.hour * 60 + state.minute
                    pickingTime = false
                }) { Text("OK") }
            },
            dismissButton = { TextButton(onClick = { pickingTime = false }) { Text("Cancel") } },
            text = { TimePicker(state = state) },
        )
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("Clear everything charted on this day?") },
            confirmButton = {
                TextButton(onClick = {
                    confirmClear = false
                    save(DayEntry(date = date), cycle = false)
                }) { Text("Clear day", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text("Cancel") } },
        )
    }
}

/** The hormone level fields as typed, so a half-typed number isn't lost. */
private data class Levels(val lhText: String, val e3gText: String, val pdgText: String) {
    fun lh() = number(lhText)
    fun e3g() = number(e3gText)
    fun pdg() = number(pdgText)

    companion object {
        fun of(e: DayEntry) = Levels(text(e.lhLevel), text(e.e3gLevel), text(e.pdgLevel))
        private fun text(v: Double?) = v?.let { if (it % 1.0 == 0.0) it.toLong().toString() else it.toString() } ?: ""
        private fun number(t: String) = t.replace(",", ".").trim().toDoubleOrNull()
    }
}

@Composable
private fun Section(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(title, style = MaterialTheme.typography.titleMedium)
        content()
    }
}

@Composable
private fun Label(text: String) {
    Text(text, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun Hint(text: String) {
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun Toggle(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, Modifier.weight(1f))
        Spacer(Modifier.width(12.dp))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun <T> Choices(options: List<T>, selected: T, label: (T) -> String, onSelect: (T) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { option ->
            FilterChip(selected = option == selected, onClick = { onSelect(option) }, label = { Text(label(option)) })
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun <T> MultiChoices(options: List<T>, selected: Set<T>, label: (T) -> String, onChange: (Set<T>) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { option ->
            FilterChip(
                selected = option in selected,
                onClick = { onChange(if (option in selected) selected - option else selected + option) },
                label = { Text(label(option)) },
            )
        }
    }
}

@Composable
private fun NumberField(label: String, value: String, onChange: (String) -> Unit) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(label) },
        singleLine = true,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
        modifier = Modifier.fillMaxWidth(),
    )
}
