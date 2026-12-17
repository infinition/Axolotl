import AppKit
import AxolotlKit
import SwiftUI

@main
struct AxolotlApp: App {
    @StateObject private var coordinator: AxolotlCoordinator

    init() {
        let coordinator = AxolotlCoordinator()
        _coordinator = StateObject(wrappedValue: coordinator)
        DispatchQueue.main.async {
            coordinator.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            Button(coordinator.catalog.text("menu_toggle")) {
                coordinator.toggleExpanded()
            }
            Button(coordinator.catalog.text(coordinator.isPinned ? "menu_unpin" : "menu_pin")) {
                coordinator.togglePin()
            }
            Button(coordinator.catalog.text("menu_settings")) {
                coordinator.expand(to: .settings)
            }
            Divider()
            Button(coordinator.catalog.text("menu_quit")) {
                NSApp.terminate(nil)
            }
        } label: {
            Label(
                title: { Text(coordinator.catalog.text("app_name")) },
                icon: {
                    if let url = Bundle.module.url(forResource: "AxolotlMenuBar", withExtension: "svg"),
                       let image = NSImage(contentsOf: url) {
                        Image(nsImage: image).renderingMode(.template)
                    } else {
                        Image(systemName: "drop.halffull")
                    }
                }
            )
        }
        .menuBarExtraStyle(.menu)
    }
}
