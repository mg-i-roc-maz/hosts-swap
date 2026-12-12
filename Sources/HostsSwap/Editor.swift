import AppKit
import HostsCore
import SwiftUI

/// Editor per file hosts: commenti, IP ed errori colorati, ⌘F per cercare, ⌘/ per commentare.
struct HostsTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var scrollToLine: Int?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        let view = HostsNSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 400))
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.textContainer?.widthTracksTextView = true
        view.textContainerInset = NSSize(width: 10, height: 8)
        view.delegate = context.coordinator
        view.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        view.textColor = .textColor
        view.isRichText = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.string = text
        scroll.documentView = view
        Self.highlight(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? NSTextView else { return }
        if view.string != text {
            view.string = text
            Self.highlight(view)
        }
        if let line = scrollToLine {
            DispatchQueue.main.async {
                if let range = Self.range(ofLine: line, in: view.string) {
                    view.window?.makeFirstResponder(view)
                    view.setSelectedRange(range)
                    view.scrollRangeToVisible(range)
                    view.showFindIndicator(for: range)
                }
                scrollToLine = nil
            }
        }
    }

    static func range(ofLine number: Int, in text: String) -> NSRange? {
        var location = 0
        for (index, line) in text.components(separatedBy: "\n").enumerated() {
            let length = (line as NSString).length
            if index + 1 == number { return NSRange(location: location, length: length) }
            location += length + 1
        }
        return nil
    }

    static func highlight(_ view: NSTextView) {
        guard let layout = view.layoutManager else { return }
        let all = NSRange(location: 0, length: (view.string as NSString).length)
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: all)
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: all)
        let invalid = Set(HostsComposer.issues(in: view.string).map(\.line))
        var location = 0
        for (index, line) in view.string.components(separatedBy: "\n").enumerated() {
            let ns = line as NSString
            let hash = ns.range(of: "#")
            let codeLength = hash.location == NSNotFound ? ns.length : hash.location
            if invalid.contains(index + 1) {
                layout.addTemporaryAttribute(
                    .backgroundColor, value: NSColor.systemRed.withAlphaComponent(0.3),
                    forCharacterRange: NSRange(location: location, length: ns.length))
            } else {
                let code = ns.substring(to: codeLength)
                if let address = code.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" }).first {
                    let found = ns.range(of: String(address))
                    layout.addTemporaryAttribute(
                        .foregroundColor, value: NSColor.systemBlue,
                        forCharacterRange: NSRange(location: location + found.location, length: found.length))
                }
            }
            if hash.location != NSNotFound {
                layout.addTemporaryAttribute(
                    .foregroundColor, value: NSColor.systemGreen,
                    forCharacterRange: NSRange(location: location + hash.location, length: ns.length - hash.location))
            }
            location += ns.length + 1
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HostsTextView
        init(_ parent: HostsTextView) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            HostsTextView.highlight(view)
        }
    }
}

final class HostsNSTextView: NSTextView {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, event.modifierFlags.contains(.command) {
            if event.charactersIgnoringModifiers == "/" || event.characters == "/" {
                toggleComment(nil)
                return true
            }
            if event.charactersIgnoringModifiers == "f" {
                let item = NSMenuItem()
                item.tag = NSTextFinder.Action.showFindInterface.rawValue
                performTextFinderAction(item)
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Commenta o scommenta le righe selezionate (annullabile con ⌘Z).
    @objc func toggleComment(_ sender: Any?) {
        let ns = string as NSString
        let range = ns.lineRange(for: selectedRange())
        var block = ns.substring(with: range)
        let endsWithNewline = block.hasSuffix("\n")
        if endsWithNewline { block.removeLast() }
        let lines = block.components(separatedBy: "\n")
        let filled = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if filled.isEmpty { return }
        let uncomment = filled.allSatisfy { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        let changed = lines.map { line -> String in
            if line.trimmingCharacters(in: .whitespaces).isEmpty { return line }
            if !uncomment { return "# " + line }
            var result = line
            if let hash = result.firstIndex(of: "#") {
                result.remove(at: hash)
                if hash < result.endIndex, result[hash] == " " { result.remove(at: hash) }
            }
            return result
        }.joined(separator: "\n") + (endsWithNewline ? "\n" : "")
        insertText(changed, replacementRange: range)
        setSelectedRange(NSRange(location: range.location,
                                 length: (changed as NSString).length - (endsWithNewline ? 1 : 0)))
    }
}

/// Barra dell'editor: cerca, commenta, elenco rapido dei commenti.
@MainActor
struct EditorBar: View {
    let text: String
    @Binding var scrollToLine: Int?
    @StateObject var panel = Panel()

    final class Panel: ObservableObject {
        @Published var showComments = false
    }

    private var comments: [(line: Int, text: String)] {
        text.components(separatedBy: "\n").enumerated().compactMap { index, raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let hash = line.firstIndex(of: "#") else { return nil }
            let comment = String(line[hash...])
            if comment.allSatisfy({ $0 == "#" }) { return nil }
            return (index + 1, comment)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                let item = NSMenuItem()
                item.tag = NSTextFinder.Action.showFindInterface.rawValue
                NSApp.sendAction(#selector(NSResponder.performTextFinderAction(_:)), to: nil, from: item)
            } label: { Label(L("Cerca (⌘F)", "Find (⌘F)"), systemImage: "magnifyingglass") }
            Button {
                NSApp.sendAction(#selector(HostsNSTextView.toggleComment(_:)), to: nil, from: nil)
            } label: { Label(L("Commenta (⌘/)", "Comment (⌘/)"), systemImage: "number") }
            Spacer()
            Button { panel.showComments.toggle() } label: {
                Label(L("Commenti (\(comments.count))", "Comments (\(comments.count))"), systemImage: "text.bubble")
            }
            .popover(isPresented: $panel.showComments) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if comments.isEmpty { Text(L("Nessun commento", "No comments")) }
                        ForEach(comments, id: \.line) { comment in
                            Button {
                                scrollToLine = comment.line
                                panel.showComments = false
                            } label: {
                                Text("\(comment.line):  \(comment.text)")
                                    .font(.system(.caption, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                }
                .frame(width: 380, height: 260)
            }
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}
