import SwiftUI

/// One of our own phrases, never cut off: the longest form that fits whole in the room there is,
/// wrapping onto more lines where it can. Forms go longest first. The last is short enough for one
/// line of the smallest widget, and wraps rather than truncates if even that is too wide.
struct FitPhrase: View {
    let forms: [String]

    init(_ forms: [String]) {
        self.forms = forms
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(forms, id: \.self) { form in
                Text(form).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// The same words on every widget family (and the same sentence the app and Windows say).
extension FitPhrase {
    /// Nothing else is on today.
    static var restOfToday: FitPhrase { FitPhrase(["The rest of today is yours", "Today is yours", "All Clear"]) }
    /// No to-dos due.
    static var nothingDue: FitPhrase { FitPhrase(["Nothing Due Today", "All Clear"]) }
    /// An empty schedule beside something that already says what is next.
    static var nothingScheduled: FitPhrase { FitPhrase(["Nothing Scheduled", "All Clear"]) }
    /// The brain can't be reached and nothing is saved from today.
    static var offline: FitPhrase { FitPhrase(["Can’t Reach Your Brain", "Offline"]) }
    /// No connection code yet.
    static var pasteCode: FitPhrase { FitPhrase(["Paste your code in Edit Widget", "Paste your code"]) }
    static var setUp: FitPhrase { FitPhrase(["Set up Second Brain", "Set up"]) }
}
