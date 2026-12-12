import Foundation

/// Lingua dell'interfaccia: italiano se è la lingua preferita di macOS, altrimenti inglese.
/// Rispetta anche la lingua scelta per la singola app nelle Impostazioni di Sistema.
public let isItalian = Locale.preferredLanguages.first?.hasPrefix("it") == true

public func L(_ italian: String, _ english: String) -> String {
    isItalian ? italian : english
}
