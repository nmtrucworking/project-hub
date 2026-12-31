import AppKit
import ProjectHubCore
import SwiftUI

// MARK: - Native AppKit NSMenu Trigger with Full SwiftUI Label Fidelity
// macOS SwiftUI `Menu` (.borderlessButton / .button) bridges through NSPopUpButtonCell,
// which ignores `.resizable()` / `.frame()` on `Image(nsImage:)`, drops SwiftUI `Shape`
// views (such as priority bars & status dots), and strips custom pill backgrounds.
// `StyledMenu` renders the trigger purely in SwiftUI and opens a genuine native `NSMenu`.

enum StyledMenuEntry {
    case item(
        title: String,
        systemImage: String? = nil,
        image: NSImage? = nil,
        isSelected: Bool = false,
        isDestructive: Bool = false,
        action: @MainActor () -> Void
    )
    case divider
}

@MainActor
private final class MenuAnchorBox {
    weak var view: NSView?
    var activeTargets: [MenuClosureTarget] = []
}

@MainActor
private final class MenuClosureTarget: NSObject {
    let handler: @MainActor () -> Void

    init(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
    }

    @objc func invoke(_ sender: Any?) {
        Task { @MainActor in
            self.handler()
        }
    }
}

private final class FlippedMenuAnchorView: NSView {
    override var isFlipped: Bool { true }
}

private struct MenuAnchorRepresentable: NSViewRepresentable {
    let box: MenuAnchorBox

    func makeNSView(context: Context) -> NSView {
        let view = FlippedMenuAnchorView(frame: .zero)
        view.translatesAutoresizingMaskIntoConstraints = false
        box.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        box.view = nsView
    }
}

struct StyledMenu<Label: View>: View {
    var alignment: HorizontalAlignment = .leading
    let entries: () -> [StyledMenuEntry]
    @ViewBuilder let label: () -> Label

    @State private var anchor = MenuAnchorBox()

    var body: some View {
        Button(action: presentMenu) {
            label()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(
            MenuAnchorRepresentable(box: anchor)
                .allowsHitTesting(false)
        )
    }

    private func presentMenu() {
        guard let anchorView = anchor.view else { return }

        let menu = NSMenu()
        menu.autoenablesItems = false
        var targets: [MenuClosureTarget] = []

        for entry in entries() {
            switch entry {
            case .divider:
                menu.addItem(.separator())

            case .item(let title, let systemImage, let customImage, let isSelected, let isDestructive, let action):
                let target = MenuClosureTarget(action)
                targets.append(target)

                let menuItem = NSMenuItem(
                    title: title,
                    action: #selector(MenuClosureTarget.invoke(_:)),
                    keyEquivalent: ""
                )
                menuItem.target = target
                menuItem.state = isSelected ? .on : .off

                if isDestructive {
                    menuItem.attributedTitle = NSAttributedString(
                        string: title,
                        attributes: [
                            .foregroundColor: NSColor.systemRed,
                            .font: NSFont.menuFont(ofSize: 0)
                        ]
                    )
                }

                if let customImage {
                    menuItem.image = customImage
                } else if let systemImage,
                          let sym = NSImage(systemSymbolName: systemImage, accessibilityDescription: title) {
                    let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
                    menuItem.image = sym.withSymbolConfiguration(cfg) ?? sym
                }

                menu.addItem(menuItem)
            }
        }

        anchor.activeTargets = targets

        let x: CGFloat
        if alignment == .trailing {
            x = anchorView.bounds.maxX - menu.size.width
        } else {
            x = 0
        }
        let origin = NSPoint(x: x, y: anchorView.bounds.maxY + 4)
        menu.popUp(positioning: nil, at: origin, in: anchorView)
    }
}

@MainActor
private enum PriorityMenuIconCache {
    private static var cache: [PriorityLevel: NSImage] = [:]

    static func icon(for level: PriorityLevel) -> NSImage {
        if let existing = cache[level] {
            return existing
        }
        let size: CGFloat = 14
        let scale: CGFloat = 2
        let px = Int(size * scale)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage()
        }
        rep.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            let tint = NSColor(UIStyle.color(for: level))

            if level == .urgent {
                if let sym = NSImage(systemSymbolName: "exclamationmark.square.fill", accessibilityDescription: level.displayName) {
                    let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
                        .applying(.init(paletteColors: [tint]))
                    let configured = sym.withSymbolConfiguration(cfg) ?? sym
                    let s = configured.size
                    configured.draw(
                        in: NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height),
                        from: .zero,
                        operation: .sourceOver,
                        fraction: 1.0
                    )
                }
            } else {
                let filledBars: Int = (level == .low ? 1 : (level == .medium ? 2 : 3))
                let barW: CGFloat = 2.6
                let gap: CGFloat = 1.6
                let totalW = barW * 3 + gap * 2
                let startX = (size - totalW) / 2.0
                let baseY: CGFloat = 2.0

                for idx in 1...3 {
                    let barH = CGFloat(3.5 + Double(idx) * 2.3)
                    let rect = NSRect(x: startX + CGFloat(idx - 1) * (barW + gap), y: baseY, width: barW, height: barH)
                    let fill = idx <= filledBars ? tint : NSColor.labelColor.withAlphaComponent(0.18)
                    fill.setFill()
                    NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let img = NSImage(size: NSSize(width: size, height: size))
        img.addRepresentation(rep)
        img.isTemplate = false
        cache[level] = img
        return img
    }
}

// MARK: - 1-Click Inline Priority Switcher (Zero Modal)

struct InlinePriorityMenu: View {
    let level: PriorityLevel
    let onSelect: (PriorityLevel) -> Void

    @State private var isHovered = false

    var body: some View {
        StyledMenu(entries: {
            PriorityLevel.allCases.map { pr in
                .item(
                    title: pr.displayName,
                    image: PriorityMenuIconCache.icon(for: pr),
                    isSelected: pr == level
                ) {
                    onSelect(pr)
                }
            }
        }) {
            PriorityIndicator(level: level)
                .frame(width: 20, height: 20)
                .background(
                    isHovered ? UIStyle.hoverFill : Color.clear,
                    in: RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                )
        }
        .fixedSize()
        .onHover { isHovered = $0 }
        .help("Ưu tiên: \(level.displayName) — Bấm để đổi nhanh")
    }
}

// MARK: - 1-Click Inline Due Date Popover (Zero Modal)

struct InlineDueDateButton: View {
    let dueDate: Date?
    let isOverdue: Bool
    var showEmptyPlaceholder: Bool = false
    var alignment: Alignment = .trailing
    let onChange: (Date?) -> Void

    @State private var isPopoverPresented = false
    @State private var pickerDate = Date()

    var body: some View {
        Button {
            pickerDate = dueDate ?? Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
            isPopoverPresented = true
        } label: {
            Group {
                if let dueDate {
                    Text(UIStyle.compactDate(dueDate))
                        .font(.system(size: 11.5, weight: isOverdue ? .semibold : .regular).monospacedDigit())
                        .foregroundStyle(isOverdue ? UIStyle.danger : .secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            isOverdue ? UIStyle.danger.opacity(0.08) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                } else if showEmptyPlaceholder {
                    HStack(spacing: 3) {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 10.5))
                        Text("Hạn")
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                } else {
                    Text("—")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                }
            }
            .frame(minWidth: 56, alignment: alignment)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Bấm để đổi hạn chót nhanh")
        .popover(isPresented: $isPopoverPresented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Chọn nhanh hạn chót")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    presetPill("Hôm nay", daysOffset: 0)
                    presetPill("Ngày mai", daysOffset: 1)
                    presetPill("+3 ngày", daysOffset: 3)
                    presetPill("+7 ngày", daysOffset: 7)
                }

                Divider()

                DatePicker(
                    "Ngày đến hạn",
                    selection: $pickerDate,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .onChange(of: pickerDate) { _, newValue in
                    let cal = Calendar.current
                    let resolved = cal.date(bySettingHour: 17, minute: 0, second: 0, of: newValue) ?? newValue
                    onChange(resolved)
                    isPopoverPresented = false
                }

                if dueDate != nil {
                    Divider()
                    Button(role: .destructive) {
                        onChange(nil)
                        isPopoverPresented = false
                    } label: {
                        Label("Xóa hạn chót", systemImage: "calendar.badge.minus")
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(UIStyle.danger)
                }
            }
            .padding(12)
            .frame(width: 268)
        }
    }

    private func presetPill(_ label: String, daysOffset: Int) -> some View {
        Button(label) {
            let cal = Calendar.current
            let base = cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
            let target = cal.date(byAdding: .day, value: daysOffset, to: base) ?? base
            onChange(target)
            isPopoverPresented = false
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}

// MARK: - Smart Inline Quick-Task Bar (Shorthand + 1-Click Pills, Zero Parent Re-Renders)

struct SmartQuickTaskInput: View {
    @Bindable var store: AppStore
    /// Pass a fixed project ID when inside a project; pass `nil` on Dashboard / AllTasks to show a compact project picker.
    var fixedProjectId: UUID? = nil
    var defaultStatus: TaskStatus = .todo
    var defaultDuePreset: Int = 0 // 0 = none, 1 = today, 2 = tomorrow, 3 = +7d
    var placeholder: String = "Thêm việc nhanh, Enter để tạo (hỗ trợ @mai !cao #tag ~2h)..."
    var surfaceWrapped: Bool = false

    @State private var rawTitle = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var priority: PriorityLevel = .medium
    @State private var duePreset: Int = 0
    @State private var customDueDate: Date? = nil
    @State private var isCustomDatePresented = false
    @State private var customPickerDate = Date()
    @Environment(\.appTheme) private var theme

    private var activeProjectId: UUID? {
        fixedProjectId ?? selectedProjectId ?? store.projects.first?.id
    }

    private var activeProject: Project? {
        activeProjectId.flatMap { store.project(for: $0) }
    }

    private var accent: Color {
        activeProject.map { Color(hex: $0.colorHex) } ?? theme.accent
    }

    private var parsedPreview: ParsedQuickTask {
        QuickTaskParser.parse(rawTitle)
    }

    private var effectiveDueDate: Date? {
        if let parsed = parsedPreview.dueDate { return parsed }
        if let customDueDate { return customDueDate }
        let cal = Calendar.current
        let base = cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
        switch duePreset {
        case 1: return base
        case 2: return cal.date(byAdding: .day, value: 1, to: base)
        case 3: return cal.date(byAdding: .day, value: 7, to: base)
        default: return nil
        }
    }

    private var effectivePriority: PriorityLevel {
        parsedPreview.priority ?? priority
    }

    var body: some View {
        Group {
            if surfaceWrapped {
                HairlineSurface(cornerRadius: 10) {
                    composerContent
                }
            } else {
                composerContent
                    .background(theme.subtleFill)
            }
        }
        .onAppear {
            duePreset = defaultDuePreset
            if fixedProjectId == nil && selectedProjectId == nil {
                selectedProjectId = store.projects.first(where: { $0.status == .active })?.id ?? store.projects.first?.id
            }
        }
        .onChange(of: store.projects.count) { _, _ in
            if fixedProjectId == nil,
               (selectedProjectId == nil || !store.projects.contains(where: { $0.id == selectedProjectId })) {
                selectedProjectId = store.projects.first(where: { $0.status == .active })?.id ?? store.projects.first?.id
            }
        }
    }

    private var composerContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                if fixedProjectId == nil, let activeProject {
                    StyledMenu(entries: {
                        store.projects.map { p in
                            .item(
                                title: p.code.isEmpty ? p.name : "\(p.code) · \(p.name)",
                                image: SharedProjectLogoCache.shared.menuIcon(for: p, size: 16, cornerRadius: 4),
                                isSelected: p.id == activeProject.id
                            ) {
                                selectedProjectId = p.id
                            }
                        }
                    }) {
                        HStack(spacing: 5) {
                            ProjectLogoView(project: activeProject, size: 16, cornerRadius: 4)
                            Text(activeProject.code.isEmpty ? activeProject.name : activeProject.code)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8.5, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(theme.elevatedBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(theme.hairline, lineWidth: 0.75)
                        )
                    }
                    .fixedSize()
                    .help("Chọn dự án cho công việc mới")
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 14.5))
                        .foregroundStyle(accent)
                }

                TextField(placeholder, text: $rawTitle)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit { submit() }

                // 1-click inline due-date chip
                StyledMenu(alignment: .trailing, entries: {
                    [
                        .item(title: "Không hạn", isSelected: duePreset == 0 && customDueDate == nil) {
                            duePreset = 0
                            customDueDate = nil
                        },
                        .item(title: "Hôm nay", isSelected: duePreset == 1 && customDueDate == nil) {
                            duePreset = 1
                            customDueDate = nil
                        },
                        .item(title: "Ngày mai", isSelected: duePreset == 2 && customDueDate == nil) {
                            duePreset = 2
                            customDueDate = nil
                        },
                        .item(title: "+7 ngày", isSelected: duePreset == 3 && customDueDate == nil) {
                            duePreset = 3
                            customDueDate = nil
                        },
                        .divider,
                        .item(title: "Chọn ngày cụ thể...", systemImage: "calendar", isSelected: customDueDate != nil) {
                            customPickerDate = effectiveDueDate ?? Date()
                            isCustomDatePresented = true
                        }
                    ]
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.system(size: 10.5))
                        Text(effectiveDueDate.map { UIStyle.compactDate($0) } ?? "Hạn")
                            .font(.system(size: 11, weight: effectiveDueDate != nil ? .medium : .regular))
                    }
                    .foregroundStyle(effectiveDueDate != nil ? accent : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(
                        (effectiveDueDate != nil ? accent.opacity(0.11) : Color.primary.opacity(0.045)),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(effectiveDueDate != nil ? accent.opacity(0.22) : theme.hairline, lineWidth: 0.65)
                    )
                }
                .fixedSize()
                .help("Chọn hạn chót nhanh")
                .popover(isPresented: $isCustomDatePresented, arrowEdge: .bottom) {
                    DatePicker("Chọn ngày", selection: $customPickerDate, displayedComponents: [.date])
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .padding(10)
                        .onChange(of: customPickerDate) { _, newDate in
                            customDueDate = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: newDate) ?? newDate
                            duePreset = 0
                            isCustomDatePresented = false
                        }
                }

                // 1-click inline priority chip
                StyledMenu(alignment: .trailing, entries: {
                    PriorityLevel.allCases.map { pr in
                        .item(
                            title: pr.displayName,
                            image: PriorityMenuIconCache.icon(for: pr),
                            isSelected: pr == effectivePriority
                        ) {
                            priority = pr
                        }
                    }
                }) {
                    HStack(spacing: 4) {
                        PriorityIndicator(level: effectivePriority)
                        if effectivePriority != .medium {
                            Text(effectivePriority.displayName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(UIStyle.color(for: effectivePriority))
                        }
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(theme.hairline, lineWidth: 0.65)
                    )
                }
                .fixedSize()
                .help("Ưu tiên: \(effectivePriority.displayName) — Bấm để chọn nhanh")

                if !rawTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        submit()
                    } label: {
                        Text("Thêm")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                }
            }

            // Live shorthand preview chips when user types tokens like @mai !cao #Tag ~2h
            if !rawTitle.isEmpty && parsedPreview.hasExtractedMetadata {
                HStack(spacing: 6) {
                    Text("Tự nhận:")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                    if let p = parsedPreview.priority {
                        tokenChip(p.displayName, color: UIStyle.color(for: p))
                    }
                    if let d = parsedPreview.dueDate {
                        tokenChip("Hạn \(UIStyle.compactDate(d))", color: accent)
                    }
                    if let h = parsedPreview.estimatedHours {
                        tokenChip(String(format: "%.1fh", h), color: .secondary)
                    }
                    ForEach(parsedPreview.tags, id: \.self) { tag in
                        TagPill(text: tag, fontSize: 10)
                    }
                }
                .padding(.leading, 24)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func tokenChip(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(color.opacity(0.11), in: Capsule())
    }

    private func submit() {
        guard let pid = activeProjectId else { return }
        let created = store.createQuickTask(
            rawInput: rawTitle,
            projectId: pid,
            defaultStatus: defaultStatus,
            defaultPriority: priority,
            defaultDueDate: effectiveDueDate
        )
        if created != nil {
            rawTitle = ""
            priority = .medium
            customDueDate = nil
            duePreset = defaultDuePreset
        }
    }
}

// MARK: - Inline 1-Line Quick Milestone Bar (Zero Modal)

struct InlineQuickMilestoneBar: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let accent: Color

    @State private var title = ""
    @State private var daysOffset = 7
    @State private var customDate: Date? = nil
    @State private var showDatePicker = false
    @State private var pickerDate = Date()
    @Environment(\.appTheme) private var theme

    private var targetDate: Date {
        if let customDate { return customDate }
        return Calendar.current.date(byAdding: .day, value: daysOffset, to: Date()) ?? Date()
    }

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "flag.circle")
                .font(.system(size: 14))
                .foregroundStyle(accent)

            TextField("Thêm nhanh mốc quan trọng, nhấn Enter...", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .onSubmit { submit() }

            StyledMenu(alignment: .trailing, entries: {
                [
                    .item(title: "+3 ngày", isSelected: daysOffset == 3 && customDate == nil) { daysOffset = 3; customDate = nil },
                    .item(title: "+7 ngày", isSelected: daysOffset == 7 && customDate == nil) { daysOffset = 7; customDate = nil },
                    .item(title: "+14 ngày", isSelected: daysOffset == 14 && customDate == nil) { daysOffset = 14; customDate = nil },
                    .item(title: "+30 ngày", isSelected: daysOffset == 30 && customDate == nil) { daysOffset = 30; customDate = nil },
                    .divider,
                    .item(title: "Chọn ngày...", systemImage: "calendar", isSelected: customDate != nil) {
                        pickerDate = targetDate
                        showDatePicker = true
                    }
                ]
            }) {
                Text(UIStyle.compactDate(targetDate))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .stroke(theme.hairline, lineWidth: 0.65)
                    )
            }
            .fixedSize()
            .popover(isPresented: $showDatePicker, arrowEdge: .bottom) {
                DatePicker("Ngày mốc", selection: $pickerDate, displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .padding(10)
                    .onChange(of: pickerDate) { _, d in
                        customDate = d
                        showDatePicker = false
                    }
            }

            if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                KeyCap(text: "⏎")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(theme.subtleFill)
    }

    private func submit() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.saveMilestone(Milestone(projectId: projectId, title: trimmed, dueDate: targetDate))
        title = ""
        customDate = nil
    }
}

// MARK: - Inline 1-Line Quick Calendar Event Bar (Zero Modal)

struct InlineQuickEventBar: View {
    @Bindable var store: AppStore
    let targetDay: Date?

    @State private var title = ""
    @State private var timePreset: Int = 0 // 0 = 09:00, 1 = 14:00, 2 = 16:00, 3 = All Day
    @State private var selectedProjectId: UUID? = nil

    private var baseDay: Date { targetDay ?? Date() }

    private var timeLabel: String {
        switch timePreset {
        case 0: return "09:00"
        case 1: return "14:00"
        case 2: return "16:00"
        default: return "Cả ngày"
        }
    }

    var body: some View {
        HairlineSurface(cornerRadius: 10) {
            HStack(spacing: 10) {
                Image(systemName: "calendar.badge.plus")
                    .font(.system(size: 14))
                    .foregroundStyle(store.accentColor)

                TextField("Thêm nhanh sự kiện ngày \(UIStyle.dayMonth(baseDay)), nhấn Enter...", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .onSubmit { submit() }

                StyledMenu(alignment: .trailing, entries: {
                    [
                        .item(title: "09:00 – 10:00", isSelected: timePreset == 0) { timePreset = 0 },
                        .item(title: "14:00 – 15:00", isSelected: timePreset == 1) { timePreset = 1 },
                        .item(title: "16:00 – 17:00", isSelected: timePreset == 2) { timePreset = 2 },
                        .item(title: "Cả ngày", isSelected: timePreset == 3) { timePreset = 3 }
                    ]
                }) {
                    Text("\(UIStyle.dayMonth(baseDay)) · \(timeLabel)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(store.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(store.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(store.accentColor.opacity(0.22), lineWidth: 0.65)
                        )
                }
                .fixedSize()

                if !store.projects.isEmpty {
                    StyledMenu(alignment: .trailing, entries: {
                        var list: [StyledMenuEntry] = [
                            .item(title: "Không gắn dự án", systemImage: "folder", isSelected: selectedProjectId == nil) {
                                selectedProjectId = nil
                            },
                            .divider
                        ]
                        list.append(contentsOf: store.projects.map { p in
                            .item(
                                title: p.code.isEmpty ? p.name : "\(p.code) · \(p.name)",
                                image: SharedProjectLogoCache.shared.menuIcon(for: p, size: 16, cornerRadius: 4),
                                isSelected: selectedProjectId == p.id
                            ) {
                                selectedProjectId = p.id
                            }
                        })
                        return list
                    }) {
                        HStack(spacing: 4) {
                            if let pid = selectedProjectId, let proj = store.project(for: pid) {
                                ProjectLogoView(project: proj, size: 15, cornerRadius: 3.5)
                                Text(proj.code.isEmpty ? proj.name : proj.code)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                            } else {
                                Image(systemName: "folder")
                                    .font(.system(size: 10.5))
                                Text("Dự án")
                                    .font(.system(size: 11))
                            }
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(UIStyle.hairline, lineWidth: 0.65)
                        )
                    }
                    .fixedSize()
                }

                if !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("Thêm") { submit() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func submit() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let cal = Calendar.current
        let isAllDay = timePreset == 3
        let hour = timePreset == 1 ? 14 : (timePreset == 2 ? 16 : 9)
        let start = cal.date(bySettingHour: isAllDay ? 9 : hour, minute: 0, second: 0, of: baseDay) ?? baseDay
        let end = start.addingTimeInterval(3600)

        store.saveCalendarEvent(CalendarEventRecord(
            projectId: selectedProjectId,
            source: .local,
            title: trimmed,
            startDate: start,
            endDate: end,
            isAllDay: isAllDay
        ))
        store.showToast("Đã thêm sự kiện \"\(trimmed)\"")
        title = ""
    }
}
