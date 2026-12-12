import HostsCore
import AppKit
import SwiftUI

/// Finestra per aggiungere al volo un host a un profilo o alle righe di sistema.
@MainActor
struct QuickAddView: View {
    @ObservedObject var store: Store
    @StateObject var form = Form_()

    final class Form_: ObservableObject {
        @Published var address = "127.0.0.1"
        @Published var host = ""
        @Published var target = Selection.system
        @Published var temporary = false
        @Published var error: String?
    }

    private func add() {
        form.error = store.addHost(address: form.address, names: form.host, to: form.target,
                                   temporary: form.temporary)
        if form.error == nil {
            form.host = ""
            form.temporary = false
            NSApp.keyWindow?.close()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField(L("Nome host, es. api.esempio.test", "Host name, e.g. api.example.test"), text: $form.host)
            TextField(L("Indirizzo IP", "IP address"), text: $form.address)
            Toggle(L("Temporaneo (fino al prossimo riavvio)", "Temporary (until next restart)"), isOn: $form.temporary)
            if form.temporary {
                Text(L("Va nelle righe di sistema ed è attivo subito.", "Goes into the system lines and is active right away."))
                    .font(.caption).foregroundColor(.secondary)
            } else {
                Picker(L("Aggiungi a", "Add to"), selection: $form.target) {
                    Text(L("Sistema (default)", "System (default)")).tag(Selection.system)
                    ForEach(store.profiles) { profile in
                        Text(profile.enabled ? L("\(profile.name) (attivo)", "\(profile.name) (active)") : profile.name)
                            .tag(Selection.profile(profile.id))
                    }
                }
            }
            if let error = form.error {
                Text(error).font(.caption).foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L("Annulla", "Cancel")) { NSApp.keyWindow?.close() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Aggiungi", "Add"), action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(form.host.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(16)
        .frame(width: 340)
        .onAppear {
            form.error = nil
            // Propone il profilo selezionato nell'editor.
            form.target = store.selection ?? .system
        }
    }
}
