import SwiftUI

@main
enum Main {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--print") {
            printUsage()
        } else {
            AIWidgetApp.main()
        }
    }

    private static func printUsage() {
        for (name, fetch) in [("Claude", fetchClaude), ("Copilot", fetchCopilot)] {
            do {
                for meter in try fetch() {
                    print("\(name) | \(meter.label): \(Int(meter.percent.rounded()))% | \(meter.detail)")
                }
            } catch {
                print("\(name) | error: \(error.localizedDescription)")
            }
        }
    }
}

struct AIWidgetApp: App {
    @StateObject private var store: UsageStore

    init() {
        let store = UsageStore()
        store.start()
        _store = StateObject(wrappedValue: store)
    }

    var body: some Scene {
        MenuBarExtra {
            UsageView(store: store)
        } label: {
            Text(store.menuBarTitle)
        }
        .menuBarExtraStyle(.window)
    }
}
