import Foundation

/// What the "Inspect" Shortcuts action looks up: the text it was given, else what's on the clipboard.
public enum IntentInput {
    public static func text(given: String?, clipboard: String?) -> String? {
        for candidate in [given, clipboard] {
            if let t = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        }
        return nil
    }
}
