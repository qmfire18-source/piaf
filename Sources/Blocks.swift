// Shows an answer the way it was written: titles, lists, code, tables. Only what Claude uses, in the greys of the bar.
import AppKit
import SwiftUI

enum Block { case text(String), title(String), item(String, String, Int), code(String), table([[String]]) }  // item: mark, text, depth

enum Blocks {
    @MainActor private static var cache: [String: [Block]] = [:]
    @MainActor static func of(_ m: Message) -> [Block] {
        if let b = cache[m.id + "\(m.text.count)"] { return b }
        if cache.count > 200 { cache = [:] }
        let b = cut(m.text); cache[m.id + "\(m.text.count)"] = b; return b
    }
    static func cut(_ t: String) -> [Block] {
        var out: [Block] = [], text: [String] = [], code: [String]?, rows: [[String]] = []
        func flush() {
            let s = text.joined(separator: "\n").trimmingCharacters(in: .newlines); if !s.isEmpty { out.append(.text(s)) }; text = []
            if !rows.isEmpty { out.append(.table(rows)); rows = [] }
        }
        for l in t.components(separatedBy: "\n") {
            let s = l.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("```") { if let c = code { out.append(.code(c.joined(separator: "\n"))); code = nil } else { flush(); code = [] }; continue }
            if code != nil { code?.append(l); continue }
            if s.hasPrefix("|"), s.count > 1 {
                if rows.isEmpty { flush() }
                let c = s.split(separator: "|", omittingEmptySubsequences: false).dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }, row = s.hasSuffix("|") ? Array(c.dropLast()) : Array(c)
                if !row.allSatisfy({ !$0.isEmpty && $0.allSatisfy("-: ".contains) }) { rows.append(row) }
                continue
            }
            if !rows.isEmpty { flush() }
            if let m = s.firstMatch(of: #/^\#{1,6} +(.+)$/#) { flush(); out.append(.title(String(m.1))); continue }
            if s.wholeMatch(of: #/(-{3,}|\*{3,})/#) != nil { flush(); continue }
            if let m = s.firstMatch(of: #/^([-*+]|\d{1,3}[.)]) +(.+)$/#) { flush(); out.append(.item("-*+".contains(m.1) ? "•" : String(m.1), String(m.2), min(3, l.prefix { $0 == " " }.count / 2))); continue }
            if s.isEmpty { flush() } else if case .item(let a, let b, let d) = out.last, text.isEmpty, l.hasPrefix("  ") { out[out.count - 1] = .item(a, b + "\n" + s, d) } else { text.append(l) }
        }
        if let c = code { out.append(.code(c.joined(separator: "\n"))) }
        flush(); return out
    }
}
func styled(_ t: String) -> AttributedString {
    var a = (try? AttributedString(markdown: t, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(t)
    for r in a.runs where r.link != nil { a[r.range].foregroundColor = .white; a[r.range].underlineStyle = .single }
    return a
}

struct Bubble: View, Equatable {
    let m: Message
    @State private var over = false
    @State private var copied = false
    static func == (a: Bubble, b: Bubble) -> Bool { a.m == b.m }
    var body: some View {
        if m.mine {
            HStack { Spacer(minLength: 46); VStack(alignment: .trailing, spacing: 3) {
                Text(styled(m.text)).font(.system(size: 13)).textSelection(.enabled).padding(.horizontal, 12).padding(.vertical, 8).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.11))).opacity(m.delivered ? 1 : 0.55)
                    .accessibilityLabel(T("You: ", "Toi : ") + m.text)
                if !m.delivered { Text(T("on its way", "en route")).font(.system(size: 11)).foregroundStyle(Color.dim) }
            } }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(Blocks.of(m).enumerated()), id: \.offset) { _, b in part(b) }
                if m.cut { Text(T("The rest is in the session.", "La suite est dans la discussion.")).font(.system(size: 11.5)).foregroundStyle(Color.dim) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).accessibilityElement(children: .contain).accessibilityLabel(T("Claude: ", "Claude : ") + m.text)
            .overlay(alignment: .topTrailing) {
                if over || copied {
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(m.text, forType: .string); copied = true; DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false } } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .medium)).frame(width: 24, height: 24).background(Circle().fill(Color(white: 0.2))).contentShape(Circle())
                    }.buttonStyle(.plain).help(T("Copy", "Copier")).accessibilityLabel(T("Copy", "Copier")).offset(x: 6, y: -4).transition(.opacity)
                }
            }
            .onHover { over = $0 }
        }
    }
    @ViewBuilder private func part(_ b: Block) -> some View {
        switch b {
        case .text(let t): line(t)
        case .title(let t): Text(styled(t)).font(.system(size: 13.5, weight: .semibold)).textSelection(.enabled).padding(.top, 3)
        case .item(let k, let t, let d): HStack(alignment: .firstTextBaseline, spacing: 6) { Text(k).font(.system(size: 13)).monospacedDigit().foregroundStyle(Color.dim).frame(minWidth: 9, alignment: .leading); line(t) }.padding(.leading, CGFloat(d) * 14)
        case .code(let t):
            ScrollView(.horizontal, showsIndicators: false) { Text(t).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).fixedSize().padding(10) }.background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.06)))
        case .table(let rows):
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 6) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                        GridRow { ForEach(Array(r.enumerated()), id: \.offset) { _, c in Text(styled(c)).font(.system(size: 12, weight: i == 0 ? .semibold : .regular)).foregroundStyle(i == 0 ? Color.dim : .white).textSelection(.enabled).frame(maxWidth: 240, alignment: .leading) } }
                        if i < rows.count - 1 { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
                    }
                }.fixedSize(horizontal: true, vertical: true)
            }
        }
    }
    private func line(_ t: String) -> some View { Text(styled(t)).font(.system(size: 13)).lineSpacing(2).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
}
