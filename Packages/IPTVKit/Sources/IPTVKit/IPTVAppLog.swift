import Foundation

/// Journal IPTVKit (le module ne voit pas l’`AppLog` de l’app). Redacte les secrets ; pas d’URL complète.
enum AppLog {
    static func info(_ tag: String, _ message: String) {
        print("I \(tag): \(redact(message))")
    }

    static func warning(_ tag: String, _ message: String) {
        print("W \(tag): \(redact(message))")
    }

    static func redact(_ message: String) -> String {
        var text = message
        let patterns = [
            (#"(?i)(https?://)([^/\s:@]+):([^/\s@]+)@"#, "$1***:***@"),
            (#"(?i)/(live|movie|series)/[^/\s]+/[^/\s]+/"#, "/$1/***/***/"),
            (#"(?i)(username|password|authKey|auth|token|bearer|api[_-]?key)=([^&\s"']+)"#, "$1=***"),
        ]
        for (pattern, template) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
        }
        return text
    }
}
