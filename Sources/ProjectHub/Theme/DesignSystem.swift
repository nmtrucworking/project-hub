import AppKit
import PDFKit
import ProjectHubCore
import SwiftUI

// MARK: - Color & Semantic Palette (Restrained macOS Native Aesthetic)

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (37, 99, 235)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

enum UIStyle {
    // Curated, slightly muted editorial accents (never neon/garish)
    static let projectColors: [(name: String, hex: String)] = [
        ("Cobalt", "#2F66D0"),
        ("Rừng thông", "#1F8A65"),
        ("Chàm", "#5B5CE6"),
        ("Hổ phách", "#C97A18"),
        ("Đỏ đất", "#C93B52"),
        ("Xanh đá", "#198099"),
        ("Than chì", "#525B6B")
    ]

    static let projectIcons: [String] = [
        "square.grid.2x2.fill",
        "folder.fill",
        "chart.bar.doc.horizontal.fill",
        "hammer.fill",
        "layers.fill",
        "laptopcomputer",
        "briefcase.fill",
        "tray.full.fill",
        "cube.fill",
        "doc.text.fill"
    ]

    static let canvasBg = Color(nsColor: .windowBackgroundColor)
    static let surfaceBg = Color(nsColor: .controlBackgroundColor)
    static let elevatedBg = Color(nsColor: .textBackgroundColor)
    static let hairline = Color.primary.opacity(0.08)
    static let strongHairline = Color.primary.opacity(0.14)
    static let subtleFill = Color.primary.opacity(0.035)
    static let hoverFill = Color.primary.opacity(0.06)

    static func color(for status: ProjectStatus) -> Color {
        switch status {
        case .planning: return Color(hex: "#6366F1")
        case .active: return Color(hex: "#2F66D0")
        case .paused: return Color(hex: "#C97A18")
        case .completed: return Color(hex: "#1F8A65")
        case .archived: return .secondary
        }
    }

    static func color(for status: TaskStatus) -> Color {
        switch status {
        case .todo: return .secondary
        case .inProgress: return Color(hex: "#2F66D0")
        case .review: return Color(hex: "#7C5CE6")
        case .done: return Color(hex: "#1F8A65")
        }
    }

    static func color(for priority: PriorityLevel) -> Color {
        switch priority {
        case .low: return .secondary
        case .medium: return Color(hex: "#4B6B9B")
        case .high: return Color(hex: "#C97A18")
        case .urgent: return Color(hex: "#D13B3B")
        }
    }

    static func shortDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM/yyyy"
        return df.string(from: date)
    }

    static func compactDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Hôm nay" }
        if cal.isDateInTomorrow(date) { return "Ngày mai" }
        if cal.isDateInYesterday(date) { return "Hôm qua" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM"
        return df.string(from: date)
    }

    static func fullVietnameseDate(_ date: Date = Date()) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "EEEE, d 'tháng' M, yyyy"
        let s = df.string(from: date)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func dateTime(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM · HH:mm"
        return df.string(from: date)
    }

    static func dayMonth(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM"
        return df.string(from: date)
    }

    static func prettyPath(_ rawPath: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var display = rawPath
        if display.contains("/Library/CloudStorage/OneDrive-") {
            if let range = display.range(of: "/Library/CloudStorage/") {
                display = String(display[range.upperBound...])
            }
        } else if display.hasPrefix(home) {
            display = "~" + display.dropFirst(home.count)
        }
        return display.replacingOccurrences(of: "/", with: " › ")
    }

    static func fileMetadataBadge(path: String, isDirectory: Bool) -> String? {
        let fm = FileManager.default
        if isDirectory {
            if let items = try? fm.contentsOfDirectory(atPath: path) {
                let visibleCount = items.filter { !$0.hasPrefix(".") }.count
                return "\(visibleCount) mục"
            }
            return nil
        } else {
            if let attrs = try? fm.attributesOfItem(atPath: path),
               let size = attrs[.size] as? Int64 {
                return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            }
            return nil
        }
    }
}

// MARK: - Native Visual Primitives

struct NativeFileIcon: View {
    let path: String
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: MacOSBridge.icon(forPath: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

struct CircularProgressRing: View {
    let progress: Double
    let tint: Color
    var lineWidth: CGFloat = 2.5
    var size: CGFloat = 18

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.1), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

/// Quiet Linear-style micro status indicator (dot + text, zero shouting)
struct QuietBadge: View {
    let text: String
    let color: Color
    var showDot: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            if showDot {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(color == .secondary ? .secondary : .primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(color.opacity(0.16), lineWidth: 0.75)
        )
    }
}

/// Restrained priority indicator using crisp bars instead of loud capsules
struct PriorityIndicator: View {
    let level: PriorityLevel
    var showLabel: Bool = false

    private var filledBars: Int {
        switch level {
        case .low: return 1
        case .medium: return 2
        case .high: return 3
        case .urgent: return 4
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            if level == .urgent {
                Image(systemName: "exclamationmark.square.fill")
                    .font(.caption2)
                    .foregroundStyle(UIStyle.color(for: .urgent))
            } else {
                HStack(alignment: .bottom, spacing: 1.5) {
                    ForEach(1...3, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(idx <= filledBars ? UIStyle.color(for: level) : Color.primary.opacity(0.14))
                            .frame(width: 2.5, height: CGFloat(4.0 + Double(idx) * 2.5))
                    }
                }
            }
            if showLabel {
                Text(level.displayName)
                    .font(.caption)
                    .foregroundStyle(level == .urgent ? UIStyle.color(for: .urgent) : .secondary)
            }
        }
        .help("Ưu tiên: \(level.displayName)")
    }
}

/// Typographic section block WITHOUT boxed-in card soup — uses crisp header + hairline
struct CleanSection<Content: View>: View {
    let title: String
    var count: Int? = nil
    var trailing: AnyView? = nil
    @ViewBuilder let content: () -> Content

    init(
        _ title: String,
        count: Int? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.count = count
        self.trailing = nil
        self.content = content
    }

    init<Trailing: View>(
        _ title: String,
        count: Int? = nil,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.count = count
        self.trailing = AnyView(trailing())
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .tracking(0.5)
                if let count {
                    Text("\(count)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                if let trailing {
                    trailing
                }
            }
            .padding(.bottom, 2)

            content()
        }
    }
}

/// Subtle, refined surface for grouped lists or panels (macOS System Settings / Craft feel)
struct HairlineSurface<Content: View>: View {
    var cornerRadius: CGFloat = 10
    var padding: CGFloat = 0
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(UIStyle.surfaceBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(UIStyle.hairline, lineWidth: 1)
            )
    }
}

/// Crisp keyboard shortcut cap (Raycast style)
struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
    }
}

/// Thin animated progress bar
struct LinearSlimProgress: View {
    let progress: Double
    let tint: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(progress > 0 ? height : 0, geo.size.width * max(0, min(1, progress))))
            }
        }
        .frame(height: height)
    }
}

struct PDFPreviewRepresentable: NSViewRepresentable {
    let data: Data

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = NSColor.underPageBackgroundColor
        view.document = PDFDocument(data: data)
        return view
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        nsView.document = PDFDocument(data: data)
    }
}
