import HostsCore
import SwiftUI

@MainActor
struct StatusView: View {
    @ObservedObject var store: Store
    var onShow: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(store.problems.prefix(4))) { problem in
                Button {
                    store.show(problem)
                    onShow()
                } label: {
                    Label(problem.text, systemImage: "xmark.octagon")
                        .foregroundColor(.red)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
            if store.problems.count > 4 {
                Text(L("…e altri \(store.problems.count - 4) problemi", "…and \(store.problems.count - 4) more problems")).foregroundColor(.red)
            }
            ForEach(Array(store.warnings.prefix(3)), id: \.self) {
                Label($0, systemImage: "exclamationmark.triangle").foregroundColor(.orange)
            }
            if let message = store.message {
                Text(message).foregroundColor(.secondary)
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Versione letta da Info.plist (impostata in build.sh).
let appVersion = "HostsSwap " + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "(dev)")

@MainActor
struct EditorView: View {
    @ObservedObject var store: Store
    let openQuickAdd: () -> Void

    var body: some View {
        NavigationSplitView {
            List(selection: $store.selection) {
              if store.query.isEmpty {
                Label(L("Sistema (default)", "System (default)"), systemImage: "lock").tag(Selection.system)
                Section(L("Profili", "Profiles")) {
                    ForEach($store.profiles) { $profile in
                        HStack(spacing: 8) {
                            Toggle(profile.name, isOn: Binding(
                                get: { profile.enabled },
                                set: { store.setEnabled(profile.id, $0) }))
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .labelsHidden()
                            Text(profile.name)
                        }
                        .tag(Selection.profile(profile.id))
                    }
                    .onMove { store.profiles.move(fromOffsets: $0, toOffset: $1) }
                }
              } else {
                Section(L("Risultati: \(store.hits.count)", "Results: \(store.hits.count)")) {
                    ForEach(store.hits) { hit in
                        Button { store.show(hit) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("\(hit.name), riga \(hit.line)", "\(hit.name), line \(hit.line)"))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Text(hit.text)
                                    .font(.system(.caption, design: .monospaced))
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
              }
            }
            .safeAreaInset(edge: .top) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField(L("Cerca in tutti i profili", "Search all profiles"), text: $store.query)
                        .textFieldStyle(.roundedBorder)
                    if !store.query.isEmpty {
                        Button { store.query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                HStack {
                    Button { store.addProfile() } label: { Label(L("Nuovo", "New"), systemImage: "plus") }
                    Button(L("Importa", "Import")) { store.importProfile() }
                    Button("Host…") { openQuickAdd() }
                    Spacer()
                }
                .padding(10)
                Text(appVersion)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 8)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            VStack(spacing: 0) {
                detail
                Divider()
                StatusView(store: store)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                HStack {
                    Text(store.hasChanges ? L("Modifiche da applicare", "Changes to apply") : L("Tutto applicato", "All applied"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(L("Applica", "Apply")) { store.apply() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut("s")
                        .disabled(!store.hasChanges || !store.problems.isEmpty)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .confirmationDialog(
            L("Eliminare il profilo?", "Delete this profile?"),
            isPresented: Binding(get: { store.pendingDelete != nil },
                                 set: { if !$0 { store.pendingDelete = nil } }),
            presenting: store.pendingDelete
        ) { profile in
            Button(L("Elimina \(profile.name)", "Delete \(profile.name)"), role: .destructive) { store.delete(profile) }
        }
        .onAppear { store.reload() }
    }

    @ViewBuilder private var detail: some View {
        if case .profile(let id)? = store.selection,
           let profile = store.profiles.first(where: { $0.id == id }) {
            HStack {
                TextField(L("Nome", "Name"), text: binding(id, \.name, fallback: ""))
                    .textFieldStyle(.plain)
                    .font(.title3.bold())
                Button(role: .destructive) { store.pendingDelete = profile } label: {
                    Image(systemName: "trash")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Divider()
            EditorBar(text: profile.content, scrollToLine: $store.scrollToLine)
            Divider()
            HostsTextView(text: binding(id, \.content, fallback: ""), scrollToLine: $store.scrollToLine).id(id)
        } else {
            HStack {
                Text(L("Righe di sistema, fuori dai profili", "System lines, outside profiles")).font(.title3.bold())
                Spacer()
                if store.baseDraft != nil {
                    Button(L("Scarta modifiche", "Discard changes")) { store.baseDraft = nil; store.reload() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Divider()
            EditorBar(text: store.base, scrollToLine: $store.scrollToLine)
            Divider()
            HostsTextView(text: Binding(get: { store.base }, set: {
                if $0 != store.base { store.baseDraft = $0 }
            }), scrollToLine: $store.scrollToLine).id("system")
        }
    }

    // Accesso per id e non per indice: resta valido anche dopo un'eliminazione.
    private func binding(_ id: UUID, _ key: WritableKeyPath<Profile, String>, fallback: String) -> Binding<String> {
        Binding(
            get: { store.profiles.first { $0.id == id }?[keyPath: key] ?? fallback },
            set: { value in
                if let i = store.profiles.firstIndex(where: { $0.id == id }) {
                    store.profiles[i][keyPath: key] = value
                }
            })
    }
}
