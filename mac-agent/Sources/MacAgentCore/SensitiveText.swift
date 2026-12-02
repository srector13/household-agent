import Foundation

/// Decides, on the Mac, whether a screenshot's recognized text may leave the machine. Anything that
/// looks like a secret or a bank screen is dropped entirely (nothing about it is sent).
///
/// Dropped:
/// - fewer than 12 characters of text (nothing useful, and often a code)
/// - passwords, passcodes, one-time / verification / 2FA codes, PINs, recovery keys
/// - card or account numbers: a 13–19 digit run that passes the Luhn check, or a routing number
///   next to an account number
/// - bank / balance screens ("available balance", "routing number", "account ending in", …)
public enum SensitiveText {
    public static let minimumLength = 12

    /// Why the text must not be sent, or nil when it's fine.
    public static func reason(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count < minimumLength { return "too short" }
        let lower = trimmed.lowercased()
        if let p = secretPhrases.first(where: { containsWord(lower, $0) }) { return "looks like a secret (\(p))" }
        if let p = bankPhrases.first(where: { containsWord(lower, $0) }) { return "bank screen (\(p))" }
        if hasCodeNearKeyword(lower) { return "one-time code" }
        if hasCardNumber(trimmed) { return "card or account number" }
        if hasRoutingAndAccount(lower) { return "routing and account number" }
        return nil
    }

    public static func isSensitive(_ text: String) -> Bool { reason(text) != nil }

    // MARK: phrases

    static let secretPhrases = [
        "password", "passcode", "passwort", "verification code", "security code", "one-time code",
        "one time code", "one-time passcode", "authentication code", "auth code", "2fa", "two-factor",
        "two factor", "login code", "sign-in code", "sign in code", "confirmation code is", "your code is",
        "recovery key", "recovery code", "backup code", "seed phrase", "secret key", "private key", "api key",
        "pin code", "your pin", "cvv", "cvc", "social security", "ssn",
    ]

    static let bankPhrases = [
        "available balance", "current balance", "account balance", "routing number", "routing #", "aba number",
        "account ending in", "account number", "acct ending", "card ending in", "ending in ••", "ending in **",
        "available credit", "statement balance", "wire transfer", "iban", "swift code", "sort code",
    ]

    static let codeKeywords = ["code", "otp", "pin", "verify", "verification", "token"]

    /// `phrase` as whole words ("pin" in "your pin", not in "shopping").
    static func containsWord(_ lower: String, _ phrase: String) -> Bool {
        var pattern = NSRegularExpression.escapedPattern(for: phrase)
        if let f = phrase.first, f.isLetter || f.isNumber { pattern = "\\b" + pattern }
        if let l = phrase.last, l.isLetter || l.isNumber { pattern += "\\b" }
        guard let re = try? NSRegularExpression(pattern: pattern) else { return lower.contains(phrase) }
        return re.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)) != nil
    }

    /// "Your code: 482 913" / "G-123456 is your Google verification code": a 4–8 digit group on a line
    /// (or the line after) that mentions a code.
    static func hasCodeNearKeyword(_ lower: String) -> Bool {
        let lines = lower.components(separatedBy: .newlines)
        for (i, line) in lines.enumerated() where codeKeywords.contains(where: { containsWord(line, $0) }) {
            let window = ([line] + (i + 1 < lines.count ? [lines[i + 1]] : [])).joined(separator: " ")
            if containsCodeGroup(window) { return true }
        }
        return false
    }

    static func containsCodeGroup(_ s: String) -> Bool {
        // digits possibly split by one space or dash ("482 913", "482-913"), 4–8 digits total, standing alone
        let pattern = #"(?<![\d.,:/])(\d[\s-]?){3,7}\d(?![\d.,:/%])"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        let range = NSRange(s.startIndex..., in: s)
        for m in re.matches(in: s, range: range) {
            guard let r = Range(m.range, in: s) else { continue }
            let digits = s[r].filter(\.isNumber)
            if (4...8).contains(digits.count) && !looksLikeYear(String(digits)) { return true }
        }
        return false
    }

    static func looksLikeYear(_ digits: String) -> Bool {
        guard digits.count == 4, let n = Int(digits) else { return false }
        return (1900...2099).contains(n)
    }

    // MARK: numbers

    /// Runs of 13–19 digits (spaces or dashes allowed between groups) that pass the Luhn check.
    static func hasCardNumber(_ text: String) -> Bool {
        digitRuns(text).contains { (13...19).contains($0.count) && luhn($0) }
    }

    /// A 9-digit ABA routing number (valid checksum) and another 6–17 digit number on the same screen.
    static func hasRoutingAndAccount(_ lower: String) -> Bool {
        let runs = digitRuns(lower)
        guard let routing = runs.first(where: { $0.count == 9 && abaChecksum($0) }) else { return false }
        return runs.contains { $0 != routing && (6...17).contains($0.count) }
    }

    /// Digit runs where groups are joined by single spaces or dashes ("4111 1111 1111 1111").
    static func digitRuns(_ text: String) -> [String] {
        var runs: [String] = []
        var current = ""
        var pendingSeparator = false
        for ch in text {
            if ch.isASCII, ch.isNumber {
                current.append(ch)
                pendingSeparator = false
            } else if (ch == " " || ch == "-") && !current.isEmpty && !pendingSeparator {
                pendingSeparator = true
            } else {
                if !current.isEmpty { runs.append(current) }
                current = ""
                pendingSeparator = false
            }
        }
        if !current.isEmpty { runs.append(current) }
        return runs
    }

    public static func luhn(_ digits: String) -> Bool {
        let nums = digits.compactMap(\.wholeNumberValue)
        guard nums.count == digits.count, nums.count >= 2 else { return false }
        var sum = 0
        for (i, d) in nums.reversed().enumerated() {
            if i % 2 == 1 {
                let x = d * 2
                sum += x > 9 ? x - 9 : x
            } else {
                sum += d
            }
        }
        return sum % 10 == 0
    }

    static func abaChecksum(_ digits: String) -> Bool {
        let d = digits.compactMap(\.wholeNumberValue)
        guard d.count == 9 else { return false }
        let sum = 3 * (d[0] + d[3] + d[6]) + 7 * (d[1] + d[4] + d[7]) + (d[2] + d[5] + d[8])
        return sum % 10 == 0 && sum > 0
    }
}
