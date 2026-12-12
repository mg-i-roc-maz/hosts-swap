import SwiftUI

@main
struct HostsSwapApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    // Icona, menu e finestre sono gestiti da AppDelegate (serve un NSMenu vero).
    var body: some Scene {
        Settings { EmptyView() }
    }
}
