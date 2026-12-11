import CanaKit
import SwiftUI

struct OnboardingView: View {
    @Environment(ChartSession.self) private var session

    enum Step { case welcome, role, details, health }

    @State private var step: Step = .welcome
    @State private var choice: OnboardingChoice = .wife
    @State private var myName = ""
    @State private var spouseName = ""
    @State private var method: ChartMethod = .creighton
    @State private var unit: TemperatureUnit = .fahrenheit
    @State private var extras: Set<Biomarker> = []

    /// A chart someone shared with this account that it hasn't joined yet.
    private var sharedChart: CDChart? {
        session.availableCharts.first { session.persistence.isFromSharedStore($0) }
    }

    private var choices: [OnboardingChoice] {
        let taken = session.takenRoles
        if sharedChart != nil {
            return [.wife, .husband].filter { !taken.contains($0.role) }
        }
        return OnboardingChoice.allCases
    }

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .welcome: welcome
                case .role: rolePicker
                case .details: details
                case .health: health
                }
            }
            .animation(.default, value: step)
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 24) {
            Spacer()
            Image("Logo")
                .resizable()
                .frame(width: 120, height: 120)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .shadow(radius: 8, y: 4)
            VStack(spacing: 8) {
                Text("Cana").font(.largeTitle.bold())
                Text("Chart your cycles together.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Text("Cana supports Creighton, Billings, Couple to Couple League, Sympto-Thermal, Marquette and Boston Cross Check charting. It's a charting tool, not a teacher: learn your method from a certified instructor.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            if let chart = sharedChart {
                Label("\(chart.displayTitle) has been shared with you.", systemImage: "person.2.fill")
                    .font(.callout.weight(.medium))
            }
            Spacer()
            Button {
                step = .role
            } label: {
                Text(sharedChart == nil ? "Get started" : "Join the chart").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: 520)
    }

    private var rolePicker: some View {
        List {
            Section {
                ForEach(choices) { option in
                    Button {
                        choice = option
                        if option == .provider {
                            session.becomeProvider()
                        } else {
                            step = .details
                        }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: option.symbol)
                                .font(.title2)
                                .foregroundStyle(Theme.teal)
                                .frame(width: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title).font(.headline)
                                Text(option.detail).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text("Your choice is tied to your iCloud account. Apple Health is only updated from the wife's iPhone, because the husband's devices shouldn't record a cycle.")
            }
        }
        .navigationTitle("Who's charting?")
    }

    private var details: some View {
        Form {
            Section("Names") {
                TextField(choice == .husband ? "Your first name" : "Your first name", text: $myName)
                    .capitalizedWords()
                if choice != .solo && sharedChart == nil {
                    TextField(choice == .husband ? "Your wife's first name" : "Your husband's first name (optional)", text: $spouseName)
                        .capitalizedWords()
                }
            }
            if sharedChart == nil {
                Section {
                    Picker("Method", selection: $method) {
                        ForEach(ChartMethod.allCases) { m in
                            VStack(alignment: .leading) {
                                Text(m.displayName)
                                Text(m.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(m)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Method")
                } footer: {
                    Text("You can change this later in Settings.")
                }
                if !method.optionalBiomarkers.isEmpty {
                    Section("Also track") {
                        ForEach(method.optionalBiomarkers) { marker in
                            Toggle(marker.label, isOn: Binding(
                                get: { extras.contains(marker) },
                                set: { if $0 { extras.insert(marker) } else { extras.remove(marker) } }))
                        }
                    }
                }
                Section("Temperature") {
                    Picker("Units", selection: $unit) {
                        Text("°F").tag(TemperatureUnit.fahrenheit)
                        Text("°C").tag(TemperatureUnit.celsius)
                    }
                    .pickerStyle(.segmented)
                }
            }
            Section {
                Button("Continue") { finish() }
                    .disabled(myName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .navigationTitle(sharedChart == nil ? "Your chart" : "Join chart")
    }

    @ViewBuilder
    private var health: some View {
        #if os(iOS)
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "heart.text.square.fill")
                .font(.system(size: 64))
                .foregroundStyle(.pink)
            Text("Apple Health").font(.title.bold())
            Text("Cana can save your period, cervical mucus, temperatures and test results to Apple Health, and read temperatures your thermometer saves there. This only happens on your iPhone.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                Task {
                    try? await HealthSync.shared.requestAuthorization()
                    HealthSync.shared.isEnabled = true
                    HealthSync.shared.scheduleSync(from: session)
                    completeHealthStep()
                }
            } label: {
                Text("Connect Apple Health").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button("Not now") { completeHealthStep() }
        }
        .padding(32)
        #else
        EmptyView()
        #endif
    }

    // MARK: Actions

    @State private var pendingFinish = false

    private func finish() {
        let name = myName.trimmingCharacters(in: .whitespaces)
        #if os(iOS)
        if choice.role == .wife && HealthSync.isSupportedDevice && !pendingFinish {
            pendingFinish = true
            step = .health
            return
        }
        #endif
        commit(name: name)
    }

    private func completeHealthStep() {
        commit(name: myName.trimmingCharacters(in: .whitespaces))
    }

    private func commit(name: String) {
        if let chart = sharedChart {
            session.claimRole(choice.role, name: name, on: chart)
        } else {
            session.createChart(
                choice: choice, myName: name,
                spouseName: spouseName.trimmingCharacters(in: .whitespaces),
                method: method, unit: unit,
                options: MethodOptions(extraBiomarkers: extras))
        }
    }
}
