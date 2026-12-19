import ServiceManagement
import SwiftUI

struct ProviderState {
    var meters: [Meter] = []
    var error: String?
}

@MainActor
final class UsageStore: ObservableObject {
    static let interval: TimeInterval = 5 * 60

    @Published var claude = ProviderState()
    @Published var copilot = ProviderState()
    @Published var updated: Date?
    @Published var refreshing = false
    @Published var opensAtLogin = SMAppService.mainApp.status == .enabled
    private var timer: Timer?

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: Self.interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 15
    }

    func refresh() {
        guard !refreshing else { return }
        refreshing = true
        Task {
            async let claudeResult = Self.load(fetchClaude)
            async let copilotResult = Self.load(fetchCopilot)
            apply(await claudeResult, to: \.claude)
            apply(await copilotResult, to: \.copilot)
            updated = Date()
            refreshing = false
        }
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Open at login: %@", error.localizedDescription)
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    var menuBarTitle: String {
        func text(_ state: ProviderState) -> String {
            guard let meter = state.meters.first else { return "–" }
            return "\(Int(meter.percent.rounded()))%" + (state.error == nil ? "" : "?")
        }
        return "C \(text(claude))  GH \(text(copilot))"
    }

    private nonisolated static func load(
        _ fetch: @escaping @Sendable () throws -> [Meter]
    ) async -> Result<[Meter], Error> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: Result(catching: fetch))
            }
        }
    }

    /// On failure, keep the last known values and show the error beside them.
    private func apply(
        _ result: Result<[Meter], Error>,
        to keyPath: ReferenceWritableKeyPath<UsageStore, ProviderState>
    ) {
        switch result {
        case .success(let meters): self[keyPath: keyPath] = ProviderState(meters: meters)
        case .failure(let error): self[keyPath: keyPath].error = error.localizedDescription
        }
    }
}

struct UsageView: View {
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            section("Claude", store.claude)
            Divider()
            section("GitHub Copilot", store.copilot)
            Divider()
            Toggle("Open at login", isOn: Binding(get: { store.opensAtLogin }, set: store.setOpensAtLogin))
                .toggleStyle(.checkbox)
            HStack {
                Text(store.updated.map { "Updated " + $0.formatted(date: .omitted, time: .shortened) }
                    ?? "Loading…")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Refresh", action: store.refresh).disabled(store.refreshing)
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            .font(.caption)
        }
        .padding(14)
        .frame(width: 290)
    }

    private func section(_ title: String, _ state: ProviderState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            ForEach(state.meters) { MeterRow(meter: $0) }
            if let error = state.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct MeterRow: View {
    let meter: Meter

    private var color: Color {
        switch meter.percent {
        case ..<75: .accentColor
        case ..<90: .orange
        default: .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(meter.label)
                Spacer()
                Text("\(Int(meter.percent.rounded()))%").monospacedDigit()
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * min(max(meter.percent, 0), 100) / 100)
                }
            }
            .frame(height: 6)
            Text(meter.detail).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
