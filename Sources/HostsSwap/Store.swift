import AppKit
import HostsCore
import ServiceManagement

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var enabled = false
    var content: String
}

struct Problem: Identifiable {
    let id: String
    let text: String
    var target: Selection? = nil
    var line: Int? = nil
}

struct Hit: Identifiable {
    let id: String
    let name: String
    let target: Selection
    let line: Int
    let text: String
}

enum Selection: Hashable {
    case system
    case profile(UUID)
}

@MainActor
final class Store: ObservableObject {
    enum FlushState { case idle, working, done }
    @Published private(set) var flushState = FlushState.idle
    @Published var profiles: [Profile] = [] { didSet { save() } }
    @Published private(set) var current = ""          // /etc/hosts su disco
    @Published var baseDraft: String?                 // modifiche manuali non applicate
    @Published var selection: Selection? = .system
    @Published var message: String?
    @Published var scrollToLine: Int?
    @Published var query = ""
    @Published var pendingDelete: Profile?
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled

    private let hostsURL = URL(fileURLWithPath: "/etc/hosts")
    private let storeURL: URL
    private var canSave = true
    private let helper = Privileged()
    /// Chiamata prima di mostrare un avviso, per chiudere il menu se è aperto.
    var willAlert: () -> Void = {}
    @Published private(set) var authorized = false

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HostsSwap", isDirectory: true)
        // Primo avvio dopo il cambio nome: porta con sé i profili di HostsBar.
        let oldDir = dir.deletingLastPathComponent().appendingPathComponent("HostsBar", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path),
           FileManager.default.fileExists(atPath: oldDir.path) {
            try? FileManager.default.moveItem(at: oldDir, to: dir)
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        storeURL = dir.appendingPathComponent("profiles.json")
        if let data = try? Data(contentsOf: storeURL) {
            if let saved = try? JSONDecoder().decode([Profile].self, from: data) {
                profiles = saved
            } else {
                canSave = false
                message = L("profiles.json è illeggibile: non verrà sovrascritto. Controllalo in \(dir.path).", "profiles.json is unreadable: it will not be overwritten. Check it in \(dir.path).")
            }
        }
        reload()
        // Le spunte rispecchiano ciò che è davvero scritto in /etc/hosts.
        if !current.isEmpty {
            let applied = appliedNames
            for i in profiles.indices {
                profiles[i].enabled = applied.contains(HostsComposer.headerName(profiles[i].name))
            }
        }
        // Password una sola volta, all'avvio.
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorize()
            // Riscrive il blocco con il nuovo nome.
            if self.authorized && HostsComposer.hasLegacyMarkers(self.current) {
                self.write(includeDraft: false)
            }
        }
        // Rileggo /etc/hosts ogni volta che il pannello o una finestra tornano in primo piano.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    private func save() {
        guard canSave else { return }
        do {
            try JSONEncoder().encode(profiles).write(to: storeURL, options: .atomic)
        } catch {
            message = L("Salvataggio profili non riuscito: \(error.localizedDescription)", "Could not save profiles: \(error.localizedDescription)")
        }
    }

    func reload() {
        current = (try? String(contentsOf: hostsURL, encoding: .utf8)) ?? ""
    }

    var appliedNames: Set<String> { HostsComposer.appliedNames(in: current) }

    func isApplied(_ profile: Profile) -> Bool {
        appliedNames.contains(HostsComposer.headerName(profile.name))
    }

    var base: String { baseDraft ?? HostsComposer.base(of: current) ?? current }

    var composed: String {
        HostsComposer.compose(
            base: base,
            sections: profiles.filter(\.enabled).map {
                HostsComposer.Section(name: $0.name, content: $0.content)
            })
    }

    var hasChanges: Bool {
        let space = CharacterSet.whitespacesAndNewlines
        return !current.isEmpty
            && HostsComposer.normalized(composed).trimmingCharacters(in: space)
                != HostsComposer.normalized(current).trimmingCharacters(in: space)
    }

    var problems: [Problem] {
        var result: [Problem] = []
        if HostsComposer.base(of: current) == nil {
            result.append(Problem(id: "markers", text: L("I marcatori HostsSwap in /etc/hosts sono danneggiati: correggili a mano.", "The HostsSwap markers in /etc/hosts are damaged: fix them by hand.")))
        }
        if HostsComposer.containsMarkers(base) {
            result.append(Problem(id: "reserved", text: L("Le righe di sistema non possono contenere i marcatori HostsSwap.", "System lines cannot contain the HostsSwap markers.")))
        }
        let parts: [(String, String, Selection)] = [(L("Sistema", "System"), base, .system)]
            + profiles.filter(\.enabled).map { ($0.name, $0.content, Selection.profile($0.id)) }
        for (index, (name, text, target)) in parts.enumerated() {
            for issue in HostsComposer.issues(in: text) {
                result.append(Problem(
                    id: "\(index):\(issue.line)",
                    text: L("\(name), riga \(issue.line): \(issue.reason)\n\(issue.text)", "\(name), line \(issue.line): \(issue.reason)\n\(issue.text)"),
                    target: target, line: issue.line))
            }
        }
        return result
    }

    func show(_ problem: Problem) {
        guard let target = problem.target else { return }
        selection = target
        scrollToLine = problem.line
    }

    /// Righe che contengono la ricerca, nel file di sistema e in tutti i profili.
    var hits: [Hit] {
        let files: [(String, String, Selection)] = [(L("Sistema", "System"), base, .system)]
            + profiles.map { ($0.name, $0.content, Selection.profile($0.id)) }
        var result: [Hit] = []
        for (index, (name, text, target)) in files.enumerated() {
            for (number, line) in text.components(separatedBy: "\n").enumerated()
            where line.localizedCaseInsensitiveContains(query) {
                result.append(Hit(id: "\(index):\(number)", name: name, target: target, line: number + 1,
                                  text: line.trimmingCharacters(in: .whitespacesAndNewlines)))
                if result.count >= 200 { return result }
            }
        }
        return result
    }

    func show(_ hit: Hit) {
        selection = hit.target
        scrollToLine = hit.line
    }

    var warnings: [String] {
        HostsComposer.conflicts(in: composed).map { L("Conflitto: \($0)", "Conflict: \($0)") }
    }

    func authorize() {
        NSApp.activate(ignoringOtherApps: true)
        do {
            try helper.start()
            message = nil
        } catch {
            report(error)
        }
        authorized = helper.isRunning
    }

    /// Clic su un profilo: scrive subito; se non riesce, la spunta torna com'era.
    func setEnabled(_ id: UUID, _ on: Bool) {
        guard let i = profiles.firstIndex(where: { $0.id == id }), profiles[i].enabled != on else { return }
        profiles[i].enabled = on
        if !write(includeDraft: false), let j = profiles.firstIndex(where: { $0.id == id }) {
            profiles[j].enabled = !on
        }
    }

    /// Pulsante Applica dell'editor: scrive anche le modifiche al testo.
    func apply() {
        if write(includeDraft: true) { baseDraft = nil }
    }

    @discardableResult
    private func write(includeDraft: Bool, baseOverride: String? = nil) -> Bool {
        message = nil
        reload()
        do {
            guard !current.isEmpty, let diskBase = HostsComposer.base(of: current) else {
                throw Privileged.Failure.message(L("Non riesco a leggere /etc/hosts o i marcatori HostsSwap sono danneggiati.", "Cannot read /etc/hosts, or the HostsSwap markers are damaged."))
            }
            let newBase = baseOverride ?? (includeDraft ? (baseDraft ?? diskBase) : diskBase)
            let enabled = profiles.filter(\.enabled)
            for (name, text) in [(L("Sistema", "System"), newBase)] + enabled.map({ ($0.name, $0.content) }) {
                if let issue = HostsComposer.issues(in: text).first {
                    throw Privileged.Failure.message(L("\(name), riga \(issue.line): \(issue.reason)\n\(issue.text)", "\(name), line \(issue.line): \(issue.reason)\n\(issue.text)"))
                }
            }
            if HostsComposer.containsMarkers(newBase) {
                throw Privileged.Failure.message(L("Le righe di sistema non possono contenere i marcatori HostsSwap.", "System lines cannot contain the HostsSwap markers."))
            }
            let content = HostsComposer.compose(base: newBase, sections: enabled.map {
                HostsComposer.Section(name: $0.name, content: $0.content)
            })
            try helper.writeHosts(content, expected: Data(contentsOf: hostsURL))
            authorized = true
            reload()
            return true
        } catch {
            authorized = helper.isRunning
            reload()
            report(error)
            return false
        }
    }

    /// Aggiunge una riga a un file; se il file è attivo la scrive subito.
    /// Restituisce il messaggio di errore, oppure nil se è andata bene.
    func addHost(address: String, names: String, to target: Selection, temporary: Bool = false) -> String? {
        let ip = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let hosts = names.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        var line = "\(ip)\t\(hosts)"
        if hosts.isEmpty || hosts.contains("#") || ip.contains(" ") { return L("Inserisci un nome host valido.", "Enter a valid host name.") }
        if let issue = HostsComposer.issues(in: line).first { return issue.reason }
        if temporary { line += " " + HostsComposer.temporaryTag }

        func appending(_ text: String) -> String {
            var result = text
            while result.hasSuffix("\n") { result.removeLast() }
            return (result.isEmpty ? "" : result + "\n") + line + "\n"
        }
        func clash(_ text: String) -> Bool {
            let added = Set(hosts.lowercased().split(separator: " ").map(String.init))
            return HostsComposer.conflicts(in: text).contains { added.contains(String($0.prefix { $0 != " " })) }
        }
        let used = L("Questo nome è già associato a un altro IP nello stesso file.", "This name already points to another IP in the same file.")

        switch temporary ? .system : target {
        case .system:
            reload()
            guard let diskBase = HostsComposer.base(of: current) else { return L("Non riesco a leggere /etc/hosts.", "Cannot read /etc/hosts.") }
            let updated = appending(diskBase)
            if clash(updated) { return used }
            if !write(includeDraft: false, baseOverride: updated) { return message ?? L("Scrittura non riuscita.", "Write failed.") }
            // Non perde le modifiche al sistema non ancora applicate.
            if let draft = baseDraft { baseDraft = appending(draft) }
        case .profile(let id):
            guard let i = profiles.firstIndex(where: { $0.id == id }) else { return L("Profilo non trovato.", "Profile not found.") }
            let old = profiles[i].content
            let updated = appending(old)
            if clash(updated) { return used }
            profiles[i].content = updated
            if profiles[i].enabled, !write(includeDraft: false) {
                if let j = profiles.firstIndex(where: { $0.id == id }) { profiles[j].content = old }
                return message ?? L("Scrittura non riuscita.", "Write failed.")
            }
        }
        return nil
    }

    var temporaryCount: Int { HostsComposer.temporaryCount(in: current) }

    func removeTemporary() {
        reload()
        guard let diskBase = HostsComposer.base(of: current) else { return }
        if write(includeDraft: false, baseOverride: HostsComposer.removingTemporary(from: diskBase)),
           let draft = baseDraft {
            baseDraft = HostsComposer.removingTemporary(from: draft)
        }
    }

    func flushDNS() {
        guard flushState == .idle else { return }
        // L'eventuale richiesta della password va fatta sul thread principale.
        do {
            try helper.start()
            authorized = true
        } catch {
            authorized = helper.isRunning
            report(error)
            return
        }
        flushState = .working
        let helper = self.helper
        Task { @MainActor [weak self] in
            let started = Date()
            let failure = await Task.detached { () -> Error? in
                do { try helper.flushDNS(); return nil } catch { return error }
            }.value
            if let failure {
                self?.flushState = .idle
                self?.authorized = helper.isRunning
                self?.report(failure)
                return
            }
            // È quasi istantaneo: la rotella resta almeno un attimo per farsi vedere.
            let wait = max(0, 0.8 - Date().timeIntervalSince(started))
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            self?.flushState = .done
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.flushState = .idle
        }
    }

    private func report(_ error: Error) {
        message = error.localizedDescription
        // Il menu si chiude subito: un errore vero va mostrato in una finestra.
        if case Privileged.Failure.cancelled = error { return }
        willAlert()
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.messageText = "HostsSwap"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    func addProfile(name: String = L("Nuovo profilo", "New profile"),
                    content: String = L("# 127.0.0.1 esempio.local\n", "# 127.0.0.1 example.local\n")) {
        let profile = Profile(name: name, content: content)
        profiles.append(profile)
        selection = .profile(profile.id)
    }

    func importProfile() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            message = L("Il file non è un testo UTF-8.", "The file is not UTF-8 text.")
            return
        }
        addProfile(name: url.deletingPathExtension().lastPathComponent,
                   content: HostsComposer.base(of: text) ?? text)
    }

    func delete(_ profile: Profile) {
        let wasEnabled = profiles.first { $0.id == profile.id }?.enabled ?? false
        profiles.removeAll { $0.id == profile.id }
        selection = .system
        if wasEnabled { write(includeDraft: false) }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            message = L("Avvio al login: \(error.localizedDescription)", "Launch at login: \(error.localizedDescription)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
