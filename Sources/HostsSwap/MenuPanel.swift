import HostsCore
import AppKit
import Combine
import SwiftUI

/// Riga di menu che al clic NON chiude il menu (le voci standard lo chiudono sempre).
final class MenuRow: NSView {
    private let highlight = NSVisualEffectView()
    private let icon = NSImageView()
    private let spinner = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")
    private let action: () -> Void
    private var tint: NSColor?
    private var hovered = false { didSet { paint() } }
    var update: (MenuRow) -> Void = { _ in }

    init(action: @escaping () -> Void) {
        self.action = action
        super.init(frame: NSRect(x: 0, y: 0, width: 300, height: 22))
        autoresizingMask = [.width]

        highlight.material = .selection
        highlight.state = .active
        highlight.isEmphasized = true
        highlight.wantsLayer = true
        highlight.layer?.cornerRadius = 5
        highlight.frame = NSRect(x: 5, y: 0, width: 290, height: 22)
        highlight.autoresizingMask = [.width]
        highlight.isHidden = true

        icon.frame = NSRect(x: 9, y: 4, width: 14, height: 14)
        spinner.frame = NSRect(x: 8, y: 3, width: 16, height: 16)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        label.font = NSFont.menuFont(ofSize: 0)
        label.lineBreakMode = .byTruncatingTail
        label.frame = NSRect(x: 26, y: 3, width: 262, height: 17)
        label.autoresizingMask = [.width]

        [highlight, icon, spinner, label].forEach(addSubview)
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
    }

    required init?(coder: NSCoder) { fatalError("non usato") }

    func set(_ title: String, symbol: String? = nil, color: NSColor? = nil, busy: Bool = false) {
        label.stringValue = title
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        icon.isHidden = busy
        tint = color
        if busy { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        setAccessibilityLabel(symbol == "checkmark" ? L("\(title), attivo", "\(title), active") : title)
        paint()
    }

    private func paint() {
        highlight.isHidden = !hovered
        label.textColor = hovered ? .selectedMenuItemTextColor : .labelColor
        icon.contentTintColor = hovered ? .selectedMenuItemTextColor : (tint ?? .labelColor)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) { action() }
    override func accessibilityPerformPress() -> Bool { action(); return true }
}

/// Voce di menu standard con un blocco di codice come azione.
private final class BlockItem: NSMenuItem {
    private var block: () -> Void = {}

    convenience init(_ title: String, key: String = "", _ block: @escaping () -> Void) {
        self.init(title: title, action: #selector(run), keyEquivalent: key)
        self.block = block
        target = self
    }

    @objc private func run() { block() }
}

/// Icona nella barra, menu nativo (bordi arrotondati e trasparenza di macOS) e finestre.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = Store()
    private let updater = Updater()
    private let menu = NSMenu()
    private var statusItem: NSStatusItem?
    private var rows: [MenuRow] = []
    private var refreshers: [() -> Void] = []
    private var watching: Set<AnyCancellable> = []
    private var editorWindow: NSWindow?
    private var quickAddWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
        store.willAlert = { [weak self] in self?.menu.cancelTracking() }

        // objectWillChange arriva prima della modifica: aggiorno al giro successivo.
        store.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }.store(in: &watching)
        updater.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.refresh() }
        }.store(in: &watching)
        build()
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        store.reload()
        build()
        refresh()
    }

    private func refresh() {
        statusItem?.button?.image = MenuIcon.image(
            active: !store.appliedNames.isEmpty, pending: store.hasChanges,
            update: updater.available != nil)
        rows.forEach { $0.update($0) }
        refreshers.forEach { $0() }
    }

    // MARK: - Menu

    private func row(_ action: @escaping () -> Void, update: @escaping (MenuRow) -> Void) {
        let view = MenuRow(action: action)
        view.update = update
        rows.append(view)
        let item = NSMenuItem()
        item.view = view
        menu.addItem(item)
    }

    @discardableResult
    private func item(_ title: String, key: String = "", _ action: @escaping () -> Void) -> NSMenuItem {
        let item = BlockItem(title, key: key, action)
        menu.addItem(item)
        return item
    }

    private func note(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
        return item
    }

    /// La password non si può chiedere con il menu aperto: prima lo chiudo.
    private func whenAuthorized(_ action: @escaping () -> Void) {
        if store.authorized { return action() }
        menu.cancelTracking()
        DispatchQueue.main.async(execute: action)
    }

    private func build() {
        menu.removeAllItems()
        rows = []
        refreshers = []

        let status = note("")
        refreshers.append { [unowned self] in
            status.title = store.appliedNames.isEmpty
                ? L("Attivo solo il file di sistema (default)", "Only the system file is active (default)")
                : L("Profili attivi: \(store.appliedNames.sorted().joined(separator: ", "))", "Active profiles: \(store.appliedNames.sorted().joined(separator: ", "))")
        }
        menu.addItem(.separator())

        if store.profiles.isEmpty { _ = note(L("Nessun profilo", "No profiles")) }
        for profile in store.profiles {
            let id = profile.id
            row({ [unowned self] in
                whenAuthorized {
                    let on = self.store.profiles.first { $0.id == id }?.enabled ?? false
                    self.store.setEnabled(id, !on)
                }
            }, update: { [unowned self] view in
                let current = store.profiles.first { $0.id == id }
                view.set(current?.name ?? "", symbol: current?.enabled == true ? "checkmark" : nil)
            })
        }
        menu.addItem(.separator())

        for problem in store.problems.prefix(3) {
            item("⚠︎ " + (problem.text.components(separatedBy: "\n").first ?? problem.text)) { [unowned self] in
                store.show(problem)
                openEditor()
            }
        }
        if !store.authorized {
            item(L("Autorizza…", "Authorize…")) { [unowned self] in store.authorize() }
        }
        if store.hasChanges {
            item(L("Applica modifiche dell'editor", "Apply editor changes")) { [unowned self] in store.apply() }
                .isEnabled = store.problems.isEmpty
        }
        item(L("Aggiungi host…", "Add host…"), key: "n") { [unowned self] in openQuickAdd() }
        if store.temporaryCount > 0 {
            item(L("Rimuovi host temporanei (\(store.temporaryCount))", "Remove temporary hosts (\(store.temporaryCount))")) { [unowned self] in store.removeTemporary() }
        }
        row({ [unowned self] in whenAuthorized { self.store.flushDNS() } },
            update: { [unowned self] view in
                switch store.flushState {
                case .idle: view.set(L("Svuota cache DNS", "Flush DNS cache"))
                case .working: view.set(L("Svuoto la cache DNS…", "Flushing DNS cache…"), busy: true)
                case .done: view.set(L("Cache DNS svuotata", "DNS cache flushed"), symbol: "checkmark.circle.fill", color: .systemGreen)
                }
            })
        item(L("Modifica file hosts…", "Edit hosts file…")) { [unowned self] in openEditor() }
        item(L("Nuovo profilo", "New profile")) { [unowned self] in store.addProfile(); openEditor() }
        menu.addItem(.separator())

        row({ [unowned self] in store.setLaunchAtLogin(!store.launchAtLogin) },
            update: { [unowned self] view in
                view.set(L("Avvia al login", "Launch at login"), symbol: store.launchAtLogin ? "checkmark" : nil)
            })
        if let release = updater.available {
            item(L("Installa HostsSwap \(release.version) e riavvia", "Install HostsSwap \(release.version) and restart")) { [unowned self] in updater.install() }
        }
        row({ [unowned self] in updater.check(manual: true) },
            update: { [unowned self] view in
                switch updater.state {
                case .checking: view.set(L("Controllo aggiornamenti…", "Checking for updates…"), busy: true)
                case .installing: view.set(L("Aggiorno…", "Updating…"), busy: true)
                case .upToDate: view.set(L("Sei aggiornato", "You're up to date"), symbol: "checkmark.circle.fill", color: .systemGreen)
                case .failed(let text): view.set(text, symbol: "exclamationmark.triangle", color: .systemOrange)
                case .idle: view.set(L("Controlla aggiornamenti", "Check for updates"))
                }
            })
        item(L("Esci", "Quit"), key: "q") { NSApp.terminate(nil) }
        menu.addItem(.separator())
        _ = note(appVersion)
    }

    // MARK: - Finestre

    private func window<Content: View>(_ title: String, resizable: Bool, _ content: Content) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }

    private func bringToFront(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func openEditor() {
        if editorWindow?.isVisible != true {
            let new = window("HostsSwap", resizable: true,
                             EditorView(store: store, openQuickAdd: { [unowned self] in openQuickAdd() }))
            new.setContentSize(NSSize(width: 760, height: 500))
            new.center()
            editorWindow = new
        }
        if let editorWindow { bringToFront(editorWindow) }
    }

    private func openQuickAdd() {
        if quickAddWindow?.isVisible != true {
            let new = window(L("Aggiungi host", "Add host"), resizable: false, QuickAddView(store: store))
            new.center()
            quickAddWindow = new
        }
        if let quickAddWindow { bringToFront(quickAddWindow) }
    }
}
