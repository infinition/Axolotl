import AppKit
import AxolotlKit
import AxolotlModules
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
            if coordinator.visibleCategories.contains(.books) {
                Button(coordinator.catalog.text("cat_books")) { coordinator.expand(to: .books) }
            }
            Button(coordinator.catalog.text("pet_stop")) { DesktopPet.shared.stop() }
            Toggle(coordinator.catalog.text("discreet"), isOn: $coordinator.discreet)
            if coordinator.visibleCategories.contains(.tools) {
                Divider()
                Button(coordinator.catalog.text("tools_terminal")) { coordinator.openTool(.terminal) }
                Button(coordinator.catalog.text("tools_clipboard")) { coordinator.openTool(.clipboard) }
                Button(coordinator.catalog.text("tools_camera")) { coordinator.openTool(.camera) }
                Button(coordinator.catalog.text("tools_shortcuts")) { coordinator.openTool(.shortcuts) }
                ForEach(coordinator.discreet ? [] : coordinator.shortcutsStore.quickActions, id: \.self) { name in
                    Button(name) { coordinator.runFavorite(name) }
                }
            }
            Divider()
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
                    if let url = AxolotlResources.app?.url(forResource: "AxolotlMenuBar", withExtension: "svg"),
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
