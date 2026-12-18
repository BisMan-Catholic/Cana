import CanaKit
import SwiftUI

/// Records one day. Only the signs the chart's method uses are shown.
struct LogDayView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss

    let initialDate: LocalDate
    /// When set (the iMessage app), called instead of dismissing: with the saved day, or
    /// nil when cancelled or cleared.
    let onFinish: ((DayEntry?) -> Void)?

    @State private var date: Date = .now
    @State private var draft: DayEntry
    @State private var startsCycle = false
    @State private var temperatureText = ""
    @State private var temperatureTime: Date = .now
    @State private var loaded = false
    @State private var userTouchedCycleToggle = false
    @State private var confirmDelete = false
    /// Temperatures from Apple Health for this day, and the exact value of the one
    /// picked (the field shows it rounded).
    @State private var healthReadings: [HealthTemperatureReading] = []
    @State private var healthReadingsLoaded = false
    @State private var pickedCelsius: Double?
    @AppStorage("cana.health.readTemperatures") private var healthTemperaturesOn = false

    init(date: LocalDate, onFinish: ((DayEntry?) -> Void)? = nil) {
        initialDate = date
        self.onFinish = onFinish
        _draft = State(initialValue: DayEntry(date: date))
    }

    private var method: ChartMethod { session.method }
    private var unit: TemperatureUnit { session.unit }

    var body: some View {
        Form {
            Section {
                DatePicker("Date", selection: $date, in: ...Date.now.addingTimeInterval(86_400), displayedComponents: .date)
                if session.role == .husband {
                    Text("Record what \(session.wifeName) observed today.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            bleedingSection

            if session.tracks(.mucus) {
                mucusSection
            }
            if session.tracks(.temperature) {
                temperatureSection
            }
            if session.tracks(.monitor) || session.tracks(.lhStrip) || session.tracks(.pdgStrip) || session.tracks(.hormoneLevels) {
                hormoneSection
            }
            if session.tracks(.cervix) {
                cervixSection
            }

            Section {
                Toggle("Intercourse", isOn: $draft.intercourse)
                Toggle("Mark as Peak day", isOn: $draft.markedPeak)
                Picker("Pregnancy test", selection: $draft.pregnancyTest) {
                    Text("—").tag(TestResult?.none)
                    ForEach(TestResult.allCases) { Text($0.label).tag(Optional($0)) }
                }
                TextField("Note", text: Binding(get: { draft.note ?? "" }, set: { draft.note = $0.isEmpty ? nil : $0 }), axis: .vertical)
                    .lineLimit(1...4)
            } footer: {
                Text("Marking the Peak overrides the Peak Cana suggests for this cycle. A positive pregnancy test ends the cycle on this day; the chart shows the pregnancy until the next cycle starts.")
            }

            if session.entries[draft.date] != nil {
                Section {
                    Button("Clear this day", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(draft.date.mediumLabel)
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { finish(nil) } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.bold() }
        }
        .confirmationDialog("Clear everything charted on this day?", isPresented: $confirmDelete) {
            Button("Clear day", role: .destructive) {
                session.save(DayEntry(date: draft.date), startsCycle: false)
                finish(nil)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            date = initialDate.date()
            load(initialDate)
        }
        .onChange(of: date) { _, newValue in
            let d = LocalDate(newValue)
            if d != draft.date { load(d) }
        }
        .onChange(of: draft.bleeding) { _, _ in
            if !userTouchedCycleToggle {
                startsCycle = session.isCycleStart(draft.date) || session.suggestsNewCycle(for: draft)
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #endif
    }

    // MARK: Sections

    private var bleedingSection: some View {
        Section {
            Picker("Bleeding", selection: $draft.bleeding) {
                Text("None").tag(Bleeding?.none)
                ForEach(Bleeding.allCases) { b in
                    Text(b.rawValue).tag(Optional(b))
                }
            }
            .pickerStyle(.segmented)
            Toggle("First day of a new cycle", isOn: Binding(
                get: { startsCycle },
                set: { startsCycle = $0; userTouchedCycleToggle = true }))
        } header: {
            Text("Bleeding")
        } footer: {
            if let b = draft.bleeding { Text(b.label) }
        }
    }

    private var mucus: Binding<MucusObservation> {
        Binding(get: { draft.mucus ?? MucusObservation() }, set: { draft.mucus = $0 })
    }

    private var mucusRecorded: Binding<Bool> {
        Binding(get: { draft.mucus != nil }, set: { draft.mucus = $0 ? (draft.mucus ?? MucusObservation()) : nil })
    }

    private var lubricativeLabel: String {
        method == .creighton ? "Lubricative" : "Slippery / lubricative"
    }

    private var mucusSection: some View {
        Section {
            Toggle("Observed today", isOn: mucusRecorded)
            if draft.mucus != nil {
                Picker("Sensation", selection: mucus.sensation) {
                    ForEach(Sensation.allCases) { Text($0.label).tag($0) }
                }
                Toggle(lubricativeLabel, isOn: mucus.lubricative)
                Picker("Stretch", selection: mucus.stretch) {
                    ForEach(Stretch.allCases) { Text($0.label).tag($0) }
                }
                if draft.mucus?.hasMucus == true {
                    chips("Color", MucusColor.allCases, \.colors)
                    chips("Consistency", MucusConsistency.allCases, \.consistencies)
                }
                if method == .creighton {
                    Picker("Times seen", selection: mucus.frequency) {
                        Text("—").tag(ObservationFrequency?.none)
                        ForEach(ObservationFrequency.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                }
            }
        } header: {
            Text("Cervical mucus")
        } footer: {
            if let m = draft.mucus {
                Text(mucusPreview(m)).font(.callout.monospaced())
            } else {
                Text("Record the most fertile sign of the day.")
            }
        }
    }

    private func chips<T: Hashable & Identifiable>(
        _ title: String, _ all: [T], _ path: WritableKeyPath<MucusObservation, Set<T>>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(all) { value in
                        Toggle(label(for: value), isOn: Binding(
                            get: { mucus.wrappedValue[keyPath: path].contains(value) },
                            set: { on in
                                var m = mucus.wrappedValue
                                if on { m[keyPath: path].insert(value) } else { m[keyPath: path].remove(value) }
                                mucus.wrappedValue = m
                            }))
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private func label<T>(for value: T) -> String {
        if let c = value as? MucusColor { return c.label }
        if let c = value as? MucusConsistency { return c.label }
        return "\(value)"
    }

    private func mucusPreview(_ m: MucusObservation) -> String {
        switch method {
        case .creighton, .marquette, .bostonCrossCheck: "Creighton code: \(m.creightonCode)"
        case .billings: "Billings: \(m.billingsDescription)"
        case .coupleToCouple, .symptoThermal: "Mucus: \(m.quality.symptoThermalSymbol)"
        }
    }

    private var temperatureSection: some View {
        Section {
            HStack {
                TextField("Temperature", text: $temperatureText)
                    .decimalKeyboard()
                Text(unit.symbol).foregroundStyle(.secondary)
            }
            DatePicker("Taken at", selection: $temperatureTime, displayedComponents: .hourAndMinute)
            Toggle("Leave out (illness, late, poor sleep)", isOn: $draft.temperatureExcluded)
            if session.canReadHealthTemperatures {
                healthTemperatureRows
            }
        } header: {
            Text("Waking temperature")
        } footer: {
            if !temperatureText.isEmpty && parsedTemperature == nil {
                Text("That doesn't look like a body temperature.").foregroundStyle(.red)
            } else if session.canReadHealthTemperatures && healthTemperaturesOn && !healthReadings.isEmpty {
                Text("Tap a reading from Apple Health to chart it. Only the one you pick is saved.")
            }
        }
        .task(id: healthTaskID) { await loadHealthReadings() }
    }

    /// Reloads the Health readings when the day changes or reading is turned on.
    private var healthTaskID: String { "\(draft.date)|\(healthTemperaturesOn)" }

    @ViewBuilder
    private var healthTemperatureRows: some View {
        if !healthTemperaturesOn {
            Button {
                turnOnHealthTemperatures()
            } label: {
                Label("Get temperatures from Apple Health", systemImage: "heart.text.square")
            }
        } else if healthReadings.isEmpty {
            if healthReadingsLoaded {
                Text("No temperatures in Apple Health for this day.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else {
            ForEach(Array(healthReadings.enumerated()), id: \.element.id) { index, reading in
                Button {
                    use(reading)
                } label: {
                    healthReadingLabel(reading, suggested: index == 0)
                }
            }
        }
    }

    private func healthReadingLabel(_ reading: HealthTemperatureReading, suggested: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(unit.format(celsius: reading.celsius)) \(unit.symbol)")
                    .foregroundStyle(.primary)
                Text(healthReadingDetail(reading, suggested: suggested))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isCharted(reading) {
                Image(systemName: "checkmark").foregroundStyle(.tint)
            } else {
                Text("Use").foregroundStyle(.tint)
            }
        }
        .contentShape(Rectangle())
    }

    private func healthReadingDetail(_ reading: HealthTemperatureReading, suggested: Bool) -> String {
        var parts = [reading.date.formatted(date: .omitted, time: .shortened), reading.source]
        if reading.kind == .body { parts.append("body temperature") }
        // The first row is the suggestion only when it qualifies (a basal reading,
        // or a body temperature from the morning).
        if suggested && HealthTemperatures.suggested(healthReadings)?.id == reading.id {
            parts.append("suggested")
        }
        return parts.joined(separator: " · ")
    }

    private func isCharted(_ reading: HealthTemperatureReading) -> Bool {
        guard let celsius = parsedTemperature else { return false }
        return HealthTemperatures.matches(celsius: celsius, at: temperatureTime, reading: reading)
    }

    private func use(_ reading: HealthTemperatureReading) {
        pickedCelsius = reading.celsius
        temperatureText = unit.format(celsius: reading.celsius)
        let minutes = reading.minutes()
        temperatureTime = Calendar.current.date(byAdding: .minute, value: minutes, to: draft.date.date()) ?? reading.date
    }

    private func turnOnHealthTemperatures() {
        #if os(iOS) && !CANA_MESSAGES
        Task {
            try? await HealthReader.shared.requestAuthorization()
            healthTemperaturesOn = true
        }
        #endif
    }

    private func loadHealthReadings() async {
        #if os(iOS) && !CANA_MESSAGES
        guard session.canReadHealthTemperatures, healthTemperaturesOn else {
            healthReadings = []
            healthReadingsLoaded = false
            return
        }
        let day = draft.date
        let found = await HealthReader.shared.readings(on: day)
        guard day == draft.date else { return }
        healthReadings = found
        healthReadingsLoaded = true
        #endif
    }

    private var hormoneSection: some View {
        Section("Hormone tests") {
            if session.tracks(.monitor) {
                Picker("Monitor", selection: $draft.monitor) {
                    Text("—").tag(MonitorReading?.none)
                    ForEach(MonitorReading.allCases) { Text($0.label).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
            }
            if session.tracks(.lhStrip) {
                Picker("LH strip", selection: $draft.lhStrip) {
                    Text("—").tag(TestResult?.none)
                    ForEach(TestResult.allCases) { Text($0.label).tag(Optional($0)) }
                }
            }
            if session.tracks(.pdgStrip) {
                Picker("PdG strip", selection: $draft.pdgStrip) {
                    Text("—").tag(TestResult?.none)
                    ForEach(TestResult.allCases) { Text($0.label).tag(Optional($0)) }
                }
            }
            if session.tracks(.hormoneLevels) {
                LabeledContent("LH (mIU/mL)") {
                    TextField("LH", value: $draft.lhLevel, format: .number).decimalKeyboard().multilineTextAlignment(.trailing)
                }
                LabeledContent("E3G (ng/mL)") {
                    TextField("E3G", value: $draft.e3gLevel, format: .number).decimalKeyboard().multilineTextAlignment(.trailing)
                }
                LabeledContent("PdG (µg/mL)") {
                    TextField("PdG", value: $draft.pdgLevel, format: .number).decimalKeyboard().multilineTextAlignment(.trailing)
                }
            }
        }
    }

    private var cervix: Binding<CervixObservation> {
        Binding(get: { draft.cervix ?? CervixObservation() }, set: { draft.cervix = $0.isEmpty ? nil : $0 })
    }

    private var cervixSection: some View {
        Section("Cervix") {
            Picker("Position", selection: cervix.position) {
                Text("—").tag(CervixPosition?.none)
                ForEach(CervixPosition.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Firmness", selection: cervix.firmness) {
                Text("—").tag(CervixFirmness?.none)
                ForEach(CervixFirmness.allCases) { Text($0.label).tag(Optional($0)) }
            }
            Picker("Opening", selection: cervix.opening) {
                Text("—").tag(CervixOpening?.none)
                ForEach(CervixOpening.allCases) { Text($0.label).tag(Optional($0)) }
            }
        }
    }

    // MARK: Load / save

    private var parsedTemperature: Double? {
        // A reading picked from Apple Health keeps its exact value while the field shows it.
        if let picked = pickedCelsius, temperatureText == unit.format(celsius: picked) { return picked }
        let text = temperatureText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(text) else { return nil }
        let celsius = unit.toCelsius(value)
        return (34.0...43.0).contains(celsius) ? celsius : TemperatureUnit.celsius(fromAmbiguous: value)
    }

    private func load(_ day: LocalDate) {
        draft = session.entry(for: day)
        startsCycle = session.isCycleStart(day)
        userTouchedCycleToggle = false
        pickedCelsius = draft.temperatureCelsius
        temperatureText = draft.temperatureCelsius.map { unit.format(celsius: $0) } ?? ""
        let minutes = draft.temperatureMinutes ?? 6 * 60
        temperatureTime = Calendar.current.date(byAdding: .minute, value: minutes, to: day.date()) ?? .now
    }

    private func save() {
        var entry = draft
        if let t = parsedTemperature {
            entry.temperatureCelsius = t
            let parts = Calendar.current.dateComponents([.hour, .minute], from: temperatureTime)
            entry.temperatureMinutes = (parts.hour ?? 6) * 60 + (parts.minute ?? 0)
        } else if temperatureText.trimmingCharacters(in: .whitespaces).isEmpty {
            entry.temperatureCelsius = nil
            entry.temperatureMinutes = nil
        }
        session.save(entry, startsCycle: startsCycle)
        finish(entry)
    }

    private func finish(_ saved: DayEntry?) {
        if let onFinish { onFinish(saved) } else { dismiss() }
    }
}
