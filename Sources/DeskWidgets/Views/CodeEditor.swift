import SwiftUI
import AppKit

/// NSTextView-based code editor with lightweight HTML/CSS/JS syntax highlighting.
struct CodeEditor: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let tv = scroll.documentView as! NSTextView
        tv.delegate = context.coordinator
        tv.isRichText = false
        tv.allowsUndo = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isAutomaticSpellingCorrectionEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.smartInsertDeleteEnabled = false
        tv.font = Coordinator.font
        tv.textColor = Coordinator.base
        tv.backgroundColor = NSColor(red: 0.11, green: 0.11, blue: 0.13, alpha: 1)
        tv.insertionPointColor = .controlAccentColor
        tv.selectedTextAttributes = [.backgroundColor: NSColor.controlAccentColor.withAlphaComponent(0.35)]
        tv.textContainerInset = NSSize(width: 14, height: 14)
        tv.string = text
        scroll.drawsBackground = true
        scroll.backgroundColor = tv.backgroundColor
        scroll.scrollerStyle = .overlay
        context.coordinator.textView = tv
        context.coordinator.highlight()
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = context.coordinator.textView, tv.string != text else { return }
        let sel = tv.selectedRanges
        tv.string = text
        context.coordinator.highlight()
        let len = (text as NSString).length
        tv.selectedRanges = sel.map {
            let r = $0.rangeValue
            return NSValue(range: NSRange(location: min(r.location, len), length: 0))
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        weak var textView: NSTextView?
        init(_ parent: CodeEditor) { self.parent = parent }

        static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        static let base = NSColor(white: 0.88, alpha: 1)

        private static func rx(_ p: String, _ opts: NSRegularExpression.Options = []) -> NSRegularExpression {
            try! NSRegularExpression(pattern: p, options: opts)
        }

        private static let rules: [(NSRegularExpression, NSColor, Int)] = [
            (rx(#"\b(const|let|var|function|return|if|else|for|while|of|in|async|await|new|class|try|catch|true|false|null|undefined|this|switch|case|break|typeof)\b"#),
             NSColor(red: 0.99, green: 0.37, blue: 0.64, alpha: 1), 0),
            (rx(#"\b\d+(\.\d+)?(px|%|s|ms|rem|em|vh|vw|deg|fr)?\b"#), NSColor(red: 0.85, green: 0.79, blue: 0.47, alpha: 1), 0),
            (rx(#"(?m)^\s*([a-z-]+)\s*:(?=[^;{}\n]*;?\s*$)"#), NSColor(red: 0.41, green: 0.80, blue: 0.98, alpha: 1), 1),
            (rx(#"</?([a-zA-Z][\w-]*)"#), NSColor(red: 0.40, green: 0.72, blue: 1.0, alpha: 1), 0),
            (rx(#"\s([a-zA-Z-:@]+)="#), NSColor(red: 0.99, green: 0.64, blue: 0.35, alpha: 1), 1),
            (rx(#""[^"\n]*"|'[^'\n]*'|`[^`]*`"#), NSColor(red: 0.98, green: 0.52, blue: 0.45, alpha: 1), 0),
            (rx(#"<!--[\s\S]*?-->|/\*[\s\S]*?\*/|(?<![:"'])//[^\n]*"#), NSColor(white: 0.5, alpha: 1), 0),
        ]

        func highlight() {
            guard let tv = textView, let storage = tv.textStorage else { return }
            let full = NSRange(location: 0, length: storage.length)
            let s = storage.string
            storage.beginEditing()
            storage.setAttributes([.font: Self.font, .foregroundColor: Self.base], range: full)
            for (re, color, group) in Self.rules {
                re.enumerateMatches(in: s, range: full) { m, _, _ in
                    guard let m else { return }
                    let r = m.range(at: group)
                    if r.location != NSNotFound { storage.addAttribute(.foregroundColor, value: color, range: r) }
                }
            }
            storage.endEditing()
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = textView else { return }
            parent.text = tv.string
            highlight()
        }

        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertTab(_:)) {
                textView.insertText("  ", replacementRange: textView.selectedRange())
                return true
            }
            if selector == #selector(NSResponder.insertNewline(_:)) {
                // Keep indentation of the current line.
                let ns = textView.string as NSString
                let loc = textView.selectedRange().location
                let line = ns.lineRange(for: NSRange(location: loc, length: 0))
                let prefix = ns.substring(with: NSRange(location: line.location, length: max(0, loc - line.location)))
                let indent = prefix.prefix { $0 == " " || $0 == "\t" }
                textView.insertText("\n" + indent, replacementRange: textView.selectedRange())
                return true
            }
            return false
        }
    }
}
