import SwiftUI

@main
struct HostsSwapApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        MenuBarExtra {
            MenuView(store: store)
        } label: {
            Image(nsImage: MenuIcon.image(active: !store.appliedNames.isEmpty, pending: store.hasChanges))
        }
        .menuBarExtraStyle(.window)   // pannello semitrasparente che resta aperto

        Window("HostsSwap", id: "editor") {
            EditorView(store: store)
        }
        .defaultSize(width: 760, height: 500)

        Window("Aggiungi host", id: "quickadd") {
            QuickAddView(store: store)
        }
        .windowResizability(.contentSize)
    }
}
