import AppKit
import SwiftUI

// Un menu nativo si chiude a ogni clic: questo pannello invece resta aperto
// finché non si clicca fuori, così si possono flaggare più profili di seguito.

private final class Hover: ObservableObject {
    @Published var inside = false
}

/// Riga che imita una voce di menu: evidenziata al passaggio del mouse.
private struct Row<Leading: View>: View {
    let title: String
    var shortcut = ""
    let action: () -> Void
    @ViewBuilder var leading: Leading

    @StateObject var hover = Hover()
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let lit = hover.inside && isEnabled
        Button(action: action) {
            HStack(spacing: 6) {
                leading.frame(width: 16, height: 16)
                Text(title).lineLimit(1)
                Spacer(minLength: 8)
                Text(shortcut).foregroundColor(lit ? .white : .secondary)
            }
            .foregroundColor(lit ? .white : (isEnabled ? .primary : .secondary))
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 5).fill(lit ? Color.accentColor : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.inside = $0 }
    }
}

extension Row where Leading == Color {
    init(_ title: String, shortcut: String = "", action: @escaping () -> Void) {
        self.init(title: title, shortcut: shortcut, action: action) { Color.clear }
    }
}

private struct Check: View {
    let on: Bool
    var body: some View {
        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).opacity(on ? 1 : 0)
    }
}

@MainActor
struct MenuView: View {
    @ObservedObject var store: Store
    @ObservedObject var updater: Updater
    @Environment(\.openWindow) private var openWindow

    private func open(_ id: String) {
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 30)
            .padding(.vertical, 3)
    }

    private var separator: some View {
        Divider().padding(.horizontal, 8).padding(.vertical, 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            note(store.appliedNames.isEmpty
                 ? "Attivo solo il file di sistema (default)"
                 : "Profili attivi: \(store.appliedNames.sorted().joined(separator: ", "))")
            separator
            if let release = updater.available {
                Row(title: updater.state == .installing ? "Aggiorno…" : "Installa HostsSwap \(release.version) e riavvia",
                    action: { updater.install() }) {
                    Image(systemName: "arrow.down.circle.fill").foregroundColor(.blue)
                }
                if case .failed(let text) = updater.state { note(text) }
                separator
            }
            if store.profiles.isEmpty {
                note("Nessun profilo")
            }
            ForEach(store.profiles) { profile in
                Row(title: profile.name, action: { store.setEnabled(profile.id, !profile.enabled) }) {
                    Check(on: profile.enabled)
                }
            }
            separator
            ForEach(Array(store.problems.prefix(3))) { problem in
                Row("⚠︎ " + (problem.text.components(separatedBy: "\n").first ?? problem.text)) {
                    store.show(problem)
                    open("editor")
                }
            }
            if !store.authorized {
                Row("Autorizza…") { store.authorize() }
            }
            if store.hasChanges {
                Row("Applica modifiche dell'editor") { store.apply() }
                    .disabled(!store.problems.isEmpty)
            }
            Row("Aggiungi host…", shortcut: "⌘N") { open("quickadd") }
                .keyboardShortcut("n")
            if store.temporaryCount > 0 {
                Row("Rimuovi host temporanei (\(store.temporaryCount))") { store.removeTemporary() }
            }
            flushRow
            Row("Modifica file hosts…") { open("editor") }
            Row("Nuovo profilo") { store.addProfile(); open("editor") }
            separator
            Row(title: "Avvia al login", action: { store.setLaunchAtLogin(!store.launchAtLogin) }) {
                Check(on: store.launchAtLogin)
            }
            Row(updateTitle) { updater.check(manual: true) }
            Row("Esci", shortcut: "⌘Q") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
            separator
            note(appVersion)
        }
        .padding(6)
        .frame(width: 300)
    }

    private var updateTitle: String {
        switch updater.state {
        case .checking: return "Controllo aggiornamenti…"
        case .upToDate: return "Sei aggiornato ✓"
        case .failed where updater.available == nil: return "Controllo non riuscito, riprova"
        default: return "Controlla aggiornamenti"
        }
    }

    private var flushRow: some View {
        Row(title: flushTitle, action: { store.flushDNS() }) {
            switch store.flushState {
            case .idle:
                Color.clear
            case .working:
                ProgressView().controlSize(.small).scaleEffect(0.8)
            case .done:
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.green)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.55), value: store.flushState)
    }

    private var flushTitle: String {
        switch store.flushState {
        case .idle: return "Svuota cache DNS"
        case .working: return "Svuoto la cache DNS…"
        case .done: return "Cache DNS svuotata"
        }
    }
}
