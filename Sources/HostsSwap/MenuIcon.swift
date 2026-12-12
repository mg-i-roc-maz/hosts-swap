import AppKit

/// Icona della barra dei menu: una H in un riquadro.
/// Contorno = nessun profilo attivo; riquadro pieno = almeno un profilo attivo;
/// pallino = modifiche da applicare.
enum MenuIcon {
    static func image(active: Bool, pending: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current else { return false }
            NSColor.black.set()
            let frame = NSBezierPath(
                roundedRect: NSRect(x: 1.5, y: 1.5, width: 15, height: 15), xRadius: 4, yRadius: 4)
            frame.lineWidth = 1.6
            if active { frame.fill() }
            frame.stroke()

            let h = NSBezierPath()
            h.lineWidth = 1.8
            h.lineCapStyle = .round
            h.move(to: NSPoint(x: 6, y: 5)); h.line(to: NSPoint(x: 6, y: 13))
            h.move(to: NSPoint(x: 12, y: 5)); h.line(to: NSPoint(x: 12, y: 13))
            h.move(to: NSPoint(x: 6, y: 9)); h.line(to: NSPoint(x: 12, y: 9))
            // Sul riquadro pieno la H è ritagliata (trasparente).
            if active { context.compositingOperation = .clear }
            h.stroke()

            if pending {
                context.compositingOperation = .clear
                NSBezierPath(ovalIn: NSRect(x: 10, y: -2, width: 10, height: 10)).fill()
                context.compositingOperation = .sourceOver
                NSBezierPath(ovalIn: NSRect(x: 11.5, y: 0, width: 6.5, height: 6.5)).fill()
            }
            return true
        }
        image.isTemplate = true   // si adatta da sola a barra chiara e scura
        image.accessibilityDescription =
            (active ? "HostsSwap, profilo attivo" : "HostsSwap, nessun profilo attivo")
            + (pending ? ", modifiche da applicare" : "")
        return image
    }
}
