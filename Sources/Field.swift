// Where you write. A real Mac text view: it grows with the text, then scrolls, and the last words stay in sight.
import AppKit
import SwiftUI

struct Field: NSViewRepresentable {
    @ObservedObject var bar: Bar
    let prompt: String, lines: Int
    static let font = NSFont.systemFont(ofSize: 14)

    final class Writer: NSObject, NSTextViewDelegate {
        let bar: Bar; var asked = -1
        init(_ b: Bar) { bar = b }
        func textDidChange(_ n: Notification) { if let t = n.object as? NSTextView { MainActor.assumeIsolated { bar.draft = t.string } } }
        func textView(_ t: NSTextView, doCommandBy c: Selector) -> Bool {
            MainActor.assumeIsolated {
                switch c {
                case #selector(NSResponder.insertNewline(_:)):
                    if NSApp.currentEvent?.modifierFlags.contains(.shift) == true { t.insertNewlineIgnoringFieldEditor(nil) } else { bar.send() }
                case #selector(NSResponder.cancelOperation(_:)): bar.release()
                case #selector(NSResponder.insertTab(_:)): t.window?.selectNextKeyView(nil)
                case #selector(NSResponder.insertBacktab(_:)): t.window?.selectPreviousKeyView(nil)
                default: return false
                }
                return true
            }
        }
    }
    func makeCoordinator() -> Writer { Writer(bar) }
    func makeNSView(context: Context) -> NSScrollView {
        let t = NSTextView(usingTextLayoutManager: false), s = NSScrollView(); t.delegate = context.coordinator
        t.font = Self.font; t.textColor = .white; t.insertionPointColor = .white; t.drawsBackground = false; t.isRichText = false; t.allowsUndo = true
        t.textContainerInset = .zero; t.textContainer?.lineFragmentPadding = 0; t.textContainer?.widthTracksTextView = true; t.isVerticallyResizable = true; t.autoresizingMask = [.width]
        t.isAutomaticQuoteSubstitutionEnabled = false; t.isAutomaticDashSubstitutionEnabled = false; t.isAutomaticTextReplacementEnabled = false
        t.setAccessibilityLabel(T("Message to Claude", "Message à Claude"))
        s.documentView = t; s.drawsBackground = false; s.borderType = .noBorder; s.hasVerticalScroller = false; s.verticalScrollElasticity = .none; return s
    }
    func updateNSView(_ s: NSScrollView, context: Context) {
        guard let t = s.documentView as? NSTextView else { return }
        if t.string != bar.draft {  // dictated, sent or given back
            let old = t.selectedRange(), atEnd = NSMaxRange(old) >= (t.string as NSString).length
            t.string = bar.draft; let end = (t.string as NSString).length  // the caret stays where you are correcting
            let n = atEnd || NSMaxRange(old) > end ? NSRange(location: end, length: 0) : old; t.setSelectedRange(n)
            if atEnd { DispatchQueue.main.async { t.scrollRangeToVisible(n) } }
        }
        let c = context.coordinator, r = bar.focusRequest
        if c.asked != r { c.asked = r; take(t, 12) }
    }
    /// Takes the keyboard as soon as the view is in a window that has it: the bar may still be changing shape.
    private func take(_ t: NSTextView, _ left: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak t] in
            guard let t, left > 0 else { return }
            if let w = t.window, w.isKeyWindow { w.makeFirstResponder(t) } else { take(t, left - 1) }
        }
    }
    func sizeThatFits(_ p: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        let w = p.width.map { $0.isFinite ? max($0, 40) : 400 } ?? 400
        let one = ceil(NSLayoutManager().defaultLineHeight(for: Self.font))
        let h = bar.draft.isEmpty ? one : ceil((bar.draft + (bar.draft.hasSuffix("\n") ? " " : "") as NSString).boundingRect(with: NSSize(width: w, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: Self.font]).height)
        return CGSize(width: w, height: min(max(one, h), one * CGFloat(lines)))
    }
}
