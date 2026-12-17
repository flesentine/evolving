import Foundation

/// Opt-in Coranwick street, confined to the saved transition year.
enum ModernReference {
    static let path = "variants/modern-reference-high-street"
    static var enabled: Bool {
        let environment = ProcessInfo.processInfo.environment
        return environment["EVOLVING_DEV"] == "1" && environment["EVOLVING_MOD01"] == "1"
    }

    static func applies(seed: UInt64, year: Float) -> Bool {
        enabled && seed == 7 && year == 7410
    }
}
