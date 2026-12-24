import CanaKit
import CoreData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(ChartSession.self) private var session
    @AppStorage(ReminderService.enabledKey) private var remindersOn = false
    @AppStorage(ReminderService.minutesKey) private var reminderMinutes = 21 * 60
    @AppStorage(ReminderService.timeSensitiveKey) private var reminderTimeSensitive = false
    #if os(iOS) && canImport(AlarmKit)
    @AppStorage(ReminderAlarms.enabledKey) private var reminderAlarmOn = false
    /// Cana isn't allowed to set alarms, so the alarm setting was turned back off.
    @State private var alarmsNotAllowed = false
    #endif
    #if os(iOS)
    @AppStorage(HealthSync.enabledKey) private var healthOn = false
    @AppStorage("cana.health.readTemperatures") private var healthTemperaturesOn = false
    #endif
    @State private var importing = false
    @State private var chartName = ""
    @State private var loadedChartName = ""
    @State private var wifeName = ""
    @State private var husbandName = ""
    @State private var loadedNames = false

    var body: some View {
        Form {
            accountSection
            chartSection
            healthSection
            remindersSection
            dataSection
            #if os(iOS)
            Section {
                NavigationLink("Tab Order") { TabOrderView() }
            }
            #endif
            #if DEBUG
            developerSection
            #endif
            Section {
                NavigationLink("About the methods") { LearnView() }
                NavigationLink("About Cana") { AboutView() }
            } footer: {
                Text("Cana is a charting tool and not a medical device. Phases, stamps and Peak suggestions follow each method's published rules; your certified instructor's reading comes first.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .sheet(isPresented: $importing) {
            NavigationStack { ImportView() }
        }
        .onAppear {
            guard !loadedNames else { return }
            loadedNames = true
            loadNames()
        }
        .onChange(of: session.chart?.objectID) { _, _ in loadNames() }
        .onDisappear { saveChartName() }
    }

    private func loadNames() {
        chartName = session.chart?.name ?? ""
        loadedChartName = chartName
        wifeName = session.chart?.wifeName ?? ""
        husbandName = session.chart?.husbandName ?? ""
    }

    /// Saves the chart name if it was edited here, so leaving Settings doesn't
    /// undo a rename made on another device meanwhile.
    private func saveChartName() {
        guard let chart = session.chart, chartName != loadedChartName else { return }
        session.renameChart(chart, to: chartName)
        chartName = chart.name ?? ""
        loadedChartName = chartName
    }

    // MARK: Sections

    private var accountSection: some View {
        Section {
            LabeledContent("You are", value: session.role?.label ?? "—")
            LabeledContent("iCloud", value: session.iCloudAvailable ? "Signed in" : "Not available")
            NavigationLink("iCloud Sync") { SyncStatusView() }
            if session.availableCharts.count > 1 {
                Picker("Active chart", selection: Binding(
                    get: { session.chart?.objectID },
                    set: { id in if let c = session.availableCharts.first(where: { $0.objectID == id }) { session.selectChart(c) } })) {
                    ForEach(session.availableCharts, id: \.objectID) { c in
                        Text(c.displayTitle).tag(Optional(c.objectID))
                    }
                }
            }
            if !session.availableCharts.isEmpty {
                NavigationLink("Manage Charts") { ManageChartsView() }
            }
        } header: {
            Text("This account")
        } footer: {
            if !session.iCloudAvailable {
                Text("Sign in to iCloud to sync and share. Your chart stays on this device until then.")
            }
        }
    }

    private var chartSection: some View {
        Section {
            LabeledContent("Chart name") {
                TextField("Chart name", text: $chartName, prompt: Text(session.chart?.defaultTitle ?? "Our chart"))
                    .multilineTextAlignment(.trailing)
                    .labelsHidden()
                    .onSubmit { saveChartName() }
            }
            TextField("Wife's name", text: $wifeName)
                .onSubmit { session.updateSettings(wifeName: wifeName) }
            TextField("Husband's name", text: $husbandName)
                .onSubmit { session.updateSettings(husbandName: husbandName) }
            Picker("Method", selection: Binding(get: { session.method }, set: { session.updateSettings(method: $0) })) {
                ForEach(ChartMethod.allCases) { Text($0.displayName).tag($0) }
            }
            ForEach(session.method.optionalBiomarkers) { marker in
                Toggle("Track \(marker.label.lowercased())", isOn: Binding(
                    get: { session.options.extraBiomarkers.contains(marker) },
                    set: { on in
                        var o = session.options
                        if on { o.extraBiomarkers.insert(marker) } else { o.extraBiomarkers.remove(marker) }
                        session.updateSettings(options: o)
                    }))
            }
            if session.method.usesStamps {
                Toggle("Yellow stamps (Basic Infertile Pattern)", isOn: Binding(
                    get: { session.options.yellowStamps },
                    set: { var o = session.options; o.yellowStamps = $0; session.updateSettings(options: o) }))
            }
            Picker("Temperature", selection: Binding(get: { session.unit }, set: { session.updateSettings(unit: $0) })) {
                Text("°F").tag(TemperatureUnit.fahrenheit)
                Text("°C").tag(TemperatureUnit.celsius)
            }
            Toggle("Predictable Peak Day", isOn: Binding(
                get: { session.options.predictPeak },
                set: { var o = session.options; o.predictPeak = $0; session.updateSettings(options: o) }))
        } header: {
            Text("Chart")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Leave the chart name blank to call it \(session.chart?.defaultTitle ?? "Our chart"). Your spouse sees the same name.")
                Text("Predictable Peak Day shows in This cycle on Today whether Peak may be coming soon, from the signs the \(session.method.shortName) rules watch for and the days your past Peaks came. It's an estimate, not one of the method's rules, and it's on for both of you.")
            }
        }
        .disabled(!session.canEditChart)
    }

    @ViewBuilder
    private var healthSection: some View {
        Section {
            #if os(iOS)
            if session.canWriteHealth {
                Toggle("Save to Apple Health", isOn: Binding(
                    get: { healthOn },
                    set: { on in
                        healthOn = on
                        if on {
                            Task {
                                try? await HealthSync.shared.requestAuthorization()
                                HealthSync.shared.resetLedger()
                                await HealthSync.shared.syncNow(from: session)
                            }
                        }
                    }))
            } else {
                Text(healthUnavailableText).foregroundStyle(.secondary)
            }
            if session.canReadHealthTemperatures {
                Toggle("Show temperatures from Apple Health", isOn: Binding(
                    get: { healthTemperaturesOn },
                    set: { on in
                        if on {
                            Task {
                                try? await HealthReader.shared.requestAuthorization()
                                healthTemperaturesOn = true
                            }
                        } else {
                            healthTemperaturesOn = false
                        }
                    }))
            }
            #else
            Text(healthUnavailableText).foregroundStyle(.secondary)
            #endif
        } header: {
            Text("Apple Health")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Period, cervical mucus, temperature, ovulation and progesterone tests and intercourse are saved from the wife's iPhone only, including days her husband charts.")
                if session.canReadHealthTemperatures {
                    Text("With temperatures from Apple Health on, each day's entry lists the temperatures your thermometer or its app saved to Health that day, so you can pick one for the chart. Only the one you pick is saved, and it syncs with your chart. If none show up, check Cana's access in the Health app.")
                }
            }
        }
    }

    private var healthUnavailableText: String {
        switch session.role {
        case .husband:
            return "Apple Health sync is off on the husband's devices, so his Health app never records a cycle."
        case .provider:
            return "Not used for providers."
        default:
            #if os(macOS)
            return "Apple Health sync runs on the wife's iPhone."
            #else
            return "Apple Health sync runs on the wife's iPhone, not on iPad or Apple Watch, to avoid duplicates."
            #endif
        }
    }

    private var remindersSection: some View {
        Section {
            Toggle("Daily reminder", isOn: $remindersOn)
            if remindersOn {
                DatePicker("Time", selection: Binding(
                    get: { Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60, second: 0, of: .now) ?? .now },
                    set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        reminderMinutes = (c.hour ?? 21) * 60 + (c.minute ?? 0)
                    }), displayedComponents: .hourAndMinute)
                Toggle("Time Sensitive", isOn: $reminderTimeSensitive)
                #if os(iOS) && canImport(AlarmKit)
                Toggle("Ring as an alarm", isOn: $reminderAlarmOn)
                #endif
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text(remindersFooter)
        }
        .onChange(of: remindersOn) { _, _ in ReminderService.refresh(from: session, force: true) }
        .onChange(of: reminderMinutes) { _, _ in ReminderService.refresh(from: session, force: true) }
        .onChange(of: reminderTimeSensitive) { _, _ in ReminderService.refresh(from: session, force: true) }
        #if os(iOS) && canImport(AlarmKit)
        .onAppear { alarmsNotAllowed = reminderAlarmOn && !ReminderAlarms.isAuthorized }
        .onChange(of: reminderAlarmOn) { _, isOn in
            guard isOn else {
                ReminderService.refresh(from: session, force: true)
                return
            }
            Task {
                if await ReminderAlarms.requestAuthorization() {
                    alarmsNotAllowed = false
                } else {
                    alarmsNotAllowed = true
                    reminderAlarmOn = false
                }
                ReminderService.refresh(from: session, force: true)
            }
        }
        #endif
    }

    private var remindersFooter: String {
        var lines = [session.role == .husband ? "A nudge to ask \(session.wifeName) about her observations, skipped on days already charted." : "A nudge to chart before bed, skipped on days already charted."]
        guard remindersOn else { return lines[0] }
        lines.append("Time Sensitive lets the reminder through Focus and keeps it on the Lock Screen longer. It still stays quiet in silent mode.")
        #if os(iOS) && canImport(AlarmKit)
        if alarmsNotAllowed {
            lines.append("Cana isn't allowed to set alarms. To ring as an alarm, allow Alarms for Cana in the Settings app, under Apps › Cana.")
        } else {
            lines.append("Ring as an alarm rings through silent mode and Focus instead, with a Chart now button that opens today's entry. It's for this iPhone or iPad only, and also shows on a paired Apple Watch.")
        }
        #endif
        return lines.joined(separator: "\n\n")
    }

    #if DEBUG
    @State private var schemaStatus: String?

    private var developerSection: some View {
        Section {
            Button("Initialize CloudKit Schema") {
                schemaStatus = "Working…"
                Task {
                    do {
                        try await session.persistence.initializeCloudKitSchema()
                        schemaStatus = "Done. Deploy the schema to Production in the CloudKit Console."
                    } catch {
                        schemaStatus = "Failed: \(error.localizedDescription)"
                    }
                }
            }
            if let schemaStatus { Text(schemaStatus).font(.footnote) }
        } header: {
            Text("Developer")
        } footer: {
            Text("Debug builds only. Creates every record type in the Development environment, including the share type, using a temporary chart.")
        }
    }
    #endif

    private var dataSection: some View {
        Section {
            Button {
                importing = true
            } label: {
                Label("Import CSV or PDF…", systemImage: "square.and.arrow.down")
            }
            .disabled(!session.canEditChart)
            Button {
                let csv = session.exportCSV()
                if let url = TempFile.write(Data(csv.utf8), name: "Cana chart \(LocalDate.today().description).csv") {
                    FileSharer.share(url)
                }
            } label: {
                Label("Export all as CSV", systemImage: "square.and.arrow.up")
            }
            .disabled(session.entries.isEmpty)
        } header: {
            Text("Data")
        } footer: {
            Text("Import Cana CSV or PDF files exactly, chart PDFs from the FertilityCare App, or CSV files from other apps. PDFs from other apps are read as best Cana can — check the preview.")
        }
    }
}

// MARK: - Import

struct ImportView: View {
    @Environment(ChartSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var picking = true
    @State private var result: ChartImportResult?
    @State private var fileName = ""
    @State private var errorText: String?
    @State private var overwrite = false
    @State private var importedCount: Int?

    /// "Replace 3 days already charted", or with the cycle starts that
    /// replacing would remove from these dates.
    private func replaceLabel(days: Int, starts: Int) -> String {
        var parts: [String] = []
        if days > 0 { parts.append(days == 1 ? "1 day" : "\(days) days") }
        if starts > 0 { parts.append(starts == 1 ? "1 cycle start" : "\(starts) cycle starts") }
        return "Replace \(parts.joined(separator: " and ")) already charted"
    }

    var body: some View {
        Form {
            if let result {
                Section("File") {
                    LabeledContent("Name", value: fileName)
                    LabeledContent("Days", value: "\(result.entries.count)")
                    if let range = result.dateRange {
                        LabeledContent("From", value: range.lowerBound.longLabel)
                        LabeledContent("To", value: range.upperBound.longLabel)
                    }
                    LabeledContent("Cycle starts", value: "\(result.cycleStarts.count)")
                    let clashes = result.entries.filter { session.entries[$0.date] != nil }.count
                    let replacedStarts = session.startsReplaced(by: result).count
                    if clashes > 0 || replacedStarts > 0 {
                        Toggle(replaceLabel(days: clashes, starts: replacedStarts), isOn: $overwrite)
                    }
                }
                if !result.warnings.isEmpty {
                    Section("Check") {
                        ForEach(result.warnings.prefix(10), id: \.self) { Text($0).font(.footnote) }
                    }
                }
                Section("Preview") {
                    ForEach(result.entries.prefix(12)) { e in
                        HStack {
                            Text(e.date.mediumLabel).frame(width: 70, alignment: .leading)
                            Text(Notation.mucus(e, method: session.method))
                            Spacer()
                            Text(Notation.temperature(e, unit: session.unit)).foregroundStyle(.secondary)
                        }
                        .font(.footnote)
                    }
                    if result.entries.count > 12 { Text("…and \(result.entries.count - 12) more").font(.footnote).foregroundStyle(.secondary) }
                }
                if let importedCount {
                    Section { Label("Imported \(importedCount) days.", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                }
            } else if let errorText {
                Section { Text(errorText).foregroundStyle(.red) }
            } else {
                Section { Text("Choose a CSV or PDF file.").foregroundStyle(.secondary) }
            }
            Section {
                Button("Choose file…") { picking = true }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Import")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(importedCount == nil ? "Cancel" : "Done") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Import") {
                    if let result { importedCount = session.apply(result, overwrite: overwrite) }
                }
                .disabled(result == nil || importedCount != nil)
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .pdf, .plainText, .text]) { outcome in
            importedCount = nil
            switch outcome {
            case .success(let url):
                fileName = url.lastPathComponent
                do {
                    result = try ChartFileImporter.read(url)
                    errorText = nil
                } catch {
                    result = nil
                    errorText = error.localizedDescription
                }
            case .failure(let error):
                errorText = error.localizedDescription
            }
        }
    }
}

// MARK: - Learn

struct LearnView: View {
    var body: some View {
        List {
            ForEach(ChartMethod.allCases) { method in
                Section(method.displayName) {
                    Text(method.overview)
                    LabeledContent("Signs", value: method.primaryBiomarkers.map(\.label).joined(separator: ", "))
                    if !method.optionalBiomarkers.isEmpty {
                        LabeledContent("Optional", value: method.optionalBiomarkers.map(\.label).joined(separator: ", "))
                    }
                    if let url = method.learnMoreURL {
                        Link("Learn more", destination: url)
                    }
                }
            }
            Section {
                Link("Compare the methods (Diocese of Lansing)", destination: URL(string: "https://www.dioceseoflansing.org/NFP_Overview")!)
            } footer: {
                Text("Method descriptions are summaries. Learn and use your method with a certified instructor.")
            }
        }
        .navigationTitle("The methods")
    }
}
