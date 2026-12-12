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
            TextField("Nome host, es. api.esempio.test", text: $form.host)
            TextField("Indirizzo IP", text: $form.address)
            Toggle("Temporaneo (fino al prossimo riavvio)", isOn: $form.temporary)
            if form.temporary {
                Text("Va nelle righe di sistema ed è attivo subito.")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                Picker("Aggiungi a", selection: $form.target) {
                    Text("Sistema (default)").tag(Selection.system)
                    ForEach(store.profiles) { profile in
                        Text(profile.enabled ? "\(profile.name) (attivo)" : profile.name)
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
                Button("Annulla") { NSApp.keyWindow?.close() }
                    .keyboardShortcut(.cancelAction)
                Button("Aggiungi", action: add)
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
