import HostsCore
import AppKit

/// Icona della barra dei menu: una H in un riquadro.
/// Contorno = nessun profilo attivo; riquadro pieno = almeno un profilo attivo;
/// pallino = modifiche da applicare; freccia in basso a destra = aggiornamento disponibile.
enum MenuIcon {
    static func image(active: Bool, pending: Bool, update: Bool = false) -> NSImage {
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
            if update {
                context.compositingOperation = .clear
                NSBezierPath(ovalIn: NSRect(x: 9, y: 9, width: 11, height: 11)).fill()
                context.compositingOperation = .sourceOver
                let arrow = NSBezierPath()   // coordinate capovolte: la punta è in basso
                arrow.move(to: NSPoint(x: 11, y: 13))
                arrow.line(to: NSPoint(x: 18, y: 13))
                arrow.line(to: NSPoint(x: 14.5, y: 17.5))
                arrow.close()
                arrow.fill()
                NSBezierPath(rect: NSRect(x: 13.4, y: 10, width: 2.2, height: 3.5)).fill()
            }
            return true
        }
        image.isTemplate = true   // si adatta da sola a barra chiara e scura
        image.accessibilityDescription =
            (active ? L("HostsSwap, profilo attivo", "HostsSwap, profile active") : L("HostsSwap, nessun profilo attivo", "HostsSwap, no active profile"))
            + (pending ? L(", modifiche da applicare", ", changes to apply") : "")
            + (update ? L(", aggiornamento disponibile", ", update available") : "")
        return image
    }
}
