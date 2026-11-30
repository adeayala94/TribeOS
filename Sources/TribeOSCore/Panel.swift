/// Terminal output in the house style: rounded corners, weight off-centre.
/// Widths count characters, so no line is ever cut short.
public enum Panel {
    public static func render(title: String, lines: [String], footer: String) -> String {
        let inner = max(lines.map(\.count).max() ?? 0, title.count + 6, footer.count + 6) + 2
        func rule(_ left: String, _ label: String, _ right: String, labelAtEnd: Bool) -> String {
            let tag = " \(label) "
            let fill = String(repeating: "─", count: inner - tag.count - 1)
            return labelAtEnd ? "\(left)\(fill)\(tag)─\(right)" : "\(left)─\(tag)\(fill)\(right)"
        }
        var out = [rule("╭", title, "╮", labelAtEnd: false)]
        for line in lines {
            out.append("│ \(line.padded(to: inner - 1))│")
        }
        out.append(rule("╰", footer, "╯", labelAtEnd: true))
        return out.joined(separator: "\n")
    }
}

extension String {
    /// Pads with spaces to `width` characters. Never truncates.
    public func padded(to width: Int) -> String {
        self + String(repeating: " ", count: max(0, width - count))
    }
}
