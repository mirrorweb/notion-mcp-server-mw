import SwiftUI

@main
struct NotionConfiguratorApp: App {
    var body: some Scene {
        let windowGroup = WindowGroup {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        
        if #available(macOS 13.0, *) {
            return windowGroup.windowResizability(.contentSize)
        } else {
            return windowGroup
        }
    }
}