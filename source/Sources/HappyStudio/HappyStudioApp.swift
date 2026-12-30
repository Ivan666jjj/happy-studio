import SwiftUI
import HappyStudioCore

@main
struct HappyStudioApp: App {
    @StateObject private var store = StudioStore()
    @AppStorage("happy.appearance") private var appearanceRaw = AppearanceMode.system.rawValue

    private var preferredScheme: ColorScheme? {
        switch AppearanceMode(rawValue: appearanceRaw) ?? .system {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }

    var body: some Scene {
        Window("Happy Studio", id: "main") {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 1120, minHeight: 760)
                .preferredColorScheme(preferredScheme)
        }
        .defaultSize(width: 1340, height: 880)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { store.openSettings() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            CommandMenu("前往") {
                Button("新建项目") {
                    store.selectedProjectID = nil
                    store.closeSettings()
                }
                .keyboardShortcut("n", modifiers: .command)
                Button("设置") { store.openSettings() }
                    .keyboardShortcut("0", modifiers: .command)
            }
        }
    }
}
