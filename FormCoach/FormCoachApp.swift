import SwiftUI

@main
struct FormCoachApp: App {
    @AppStorage("appearance") private var appearance = "system"
    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
    var body: some Scene {
        WindowGroup {
            HomeView()
                .preferredColorScheme(colorScheme)
                .tint(AppTheme.accent)
        }
    }
}
