import Foundation

/// Opt-in prototype used by the Pelorgate reference views.
enum RenaissanceReference {
    static let shopPath = "variants/renaissance-reference-print-shop"

    static var enabled: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["EVOLVING_DEV"] == "1" && environment["EVOLVING_REN01"] == "1"
    }
}
