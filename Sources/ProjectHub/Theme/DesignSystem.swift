import AppKit
import PDFKit
import ProjectHubCore
import SwiftUI

// MARK: - Apple Fluid Motion Curves

enum AppleMotion {
    static let snappy = Animation.snappy(duration: 0.22, extraBounce: 0.0)
    static let smooth = Animation.smooth(duration: 0.26)
    static let hover = Animation.easeOut(duration: 0.10)
    static let tabSpring = Animation.spring(response: 0.26, dampingFraction: 0.88)
}

// MARK: - Zero-Lag Thread-Safe NSImage Icon Cache

final class SharedIconCache: @unchecked Sendable {
    static let shared = SharedIconCache()
    private let cache = NSCache<NSString, NSImage>()

    private init() {
        cache.countLimit = 500
    }

    func icon(forPath path: String) -> NSImage {
        let key = path as NSString
        if let existing = cache.object(forKey: key) {
            return existing
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 64, height: 64)
        cache.setObject(img, forKey: key)
        return img
    }

    /// Warms NSWorkspace icons on a utility background thread so lists & app pickers never stall the main thread.
    func prefetch(paths: [String]) {
        let uncached = paths.filter { !$0.isEmpty && cache.object(forKey: $0 as NSString) == nil }
        guard !uncached.isEmpty else { return }
        Task.detached(priority: .utility) { [cache] in
            for path in uncached {
                let key = path as NSString
                if cache.object(forKey: key) != nil { continue }
                let img = NSWorkspace.shared.icon(forFile: path)
                img.size = NSSize(width: 64, height: 64)
                cache.setObject(img, forKey: key)
            }
        }
    }
}

// MARK: - Zero-Lag Project Logo Image Cache

@MainActor
final class SharedProjectLogoCache {
    static let shared = SharedProjectLogoCache()

    private struct Entry {
        let dataCount: Int
        let dataHash: Int
        let image: NSImage
    }

    private struct MenuIconEntry {
        let fingerprint: String
        let image: NSImage
    }

    private var entries: [String: Entry] = [:]
    private var menuEntries: [String: MenuIconEntry] = [:]

    private init() {}

    func image(forKey key: String, data: Data?) -> NSImage? {
        guard let data, !data.isEmpty else {
            entries.removeValue(forKey: key)
            return nil
        }
        let count = data.count
        let hash = data.hashValue
        if let cached = entries[key], cached.dataCount == count, cached.dataHash == hash {
            return cached.image
        }
        guard let decoded = NSImage(data: data) else { return nil }
        if entries.count > 150 {
            entries.removeAll(keepingCapacity: true)
        }
        entries[key] = Entry(dataCount: count, dataHash: hash, image: decoded)
        return decoded
    }

    /// Renders a crisp Retina-scaled rounded `NSImage` sized specifically for native `NSMenuItem` icons.
    func menuIcon(for project: Project, size: CGFloat = 16, cornerRadius: CGFloat = 4) -> NSImage {
        let dataCount = project.logoImageData?.count ?? 0
        let dataHash = project.logoImageData?.hashValue ?? 0
        let symbol = UIStyle.resolvedProjectSymbol(project.iconName)
        let fingerprint = "\(dataCount)|\(dataHash)|\(symbol)|\(project.colorHex)|\(size)|\(cornerRadius)"
        let cacheKey = "\(project.id.uuidString)-\(Int(size))"
        if let cached = menuEntries[cacheKey], cached.fingerprint == fingerprint {
            return cached.image
        }

        let scale: CGFloat = 2.0
        let px = Int((size * scale).rounded())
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
            return NSImage(systemSymbolName: symbol, accessibilityDescription: project.name) ?? NSImage()
        }
        rep.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .high
            let bounds = NSRect(x: 0, y: 0, width: size, height: size)
            let clipPath = NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius)
            let accentColor = NSColor(Color(hex: project.colorHex))

            if let logoImg = image(forKey: project.id.uuidString, data: project.logoImageData) {
                NSGraphicsContext.saveGraphicsState()
                clipPath.addClip()
                NSColor.controlBackgroundColor.setFill()
                bounds.fill()

                let srcSize = logoImg.size
                if srcSize.width > 0 && srcSize.height > 0 {
                    let fillScale = max(size / srcSize.width, size / srcSize.height)
                    let drawW = srcSize.width * fillScale
                    let drawH = srcSize.height * fillScale
                    let drawRect = NSRect(
                        x: (size - drawW) / 2.0,
                        y: (size - drawH) / 2.0,
                        width: drawW,
                        height: drawH
                    )
                    logoImg.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
                }
                NSGraphicsContext.restoreGraphicsState()

                accentColor.withAlphaComponent(0.28).setStroke()
                let borderPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.375, dy: 0.375), xRadius: cornerRadius, yRadius: cornerRadius)
                borderPath.lineWidth = 0.75
                borderPath.stroke()
            } else {
                accentColor.withAlphaComponent(0.16).setFill()
                clipPath.fill()

                accentColor.withAlphaComponent(0.26).setStroke()
                let borderPath = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.375, dy: 0.375), xRadius: cornerRadius, yRadius: cornerRadius)
                borderPath.lineWidth = 0.75
                borderPath.stroke()

                if let symImg = NSImage(systemSymbolName: symbol, accessibilityDescription: project.name) {
                    let symCfg = NSImage.SymbolConfiguration(pointSize: max(8.5, size * 0.50), weight: .semibold)
                        .applying(.init(paletteColors: [accentColor]))
                    let configured = symImg.withSymbolConfiguration(symCfg) ?? symImg
                    let symSize = configured.size
                    let drawRect = NSRect(
                        x: (size - symSize.width) / 2.0,
                        y: (size - symSize.height) / 2.0,
                        width: symSize.width,
                        height: symSize.height
                    )
                    configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()

        let finalImage = NSImage(size: NSSize(width: size, height: size))
        finalImage.addRepresentation(rep)
        finalImage.isTemplate = false

        if menuEntries.count > 180 {
            menuEntries.removeAll(keepingCapacity: true)
        }
        menuEntries[cacheKey] = MenuIconEntry(fingerprint: fingerprint, image: finalImage)
        return finalImage
    }
}

// MARK: - Color, Theme Engine & Unrestricted Palette System

extension Color {
    init(hex: String) {
        if let rgb = ColorHex.rgb(from: hex) {
            self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1.0)
        } else {
            self.init(.sRGB, red: 47.0 / 255.0, green: 102.0 / 255.0, blue: 208.0 / 255.0, opacity: 1.0)
        }
    }

    var hexString: String? {
        guard let srgb = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        return ColorHex.fromRGB(
            r: Double(srgb.redComponent),
            g: Double(srgb.greenComponent),
            b: Double(srgb.blueComponent)
        )
    }

    static func contrastingForeground(forHex hex: String) -> Color {
        ColorHex.isLight(hex) ? Color.black.opacity(0.84) : Color.white
    }

    static func systemAccentHex() -> String {
        if let srgb = NSColor.controlAccentColor.usingColorSpace(.sRGB) {
            return ColorHex.fromRGB(
                r: Double(srgb.redComponent),
                g: Double(srgb.greenComponent),
                b: Double(srgb.blueComponent)
            )
        }
        return "#2F66D0"
    }
}

struct AppThemePalette: Equatable, Sendable {
    let theme: AppColorTheme
    let vibrancy: ColorVibrancy
    let isDark: Bool
    let accentHex: String
    let accent: Color
    let canvasBg: Color
    let surfaceBg: Color
    let elevatedBg: Color
    let kanbanColumnBg: Color
    let hairline: Color
    let strongHairline: Color
    let subtleFill: Color
    let hoverFill: Color
    let headerTintOpacity: Double
    let cardTintOpacity: Double
    let colorfulTags: Bool

    static let defaultLight = AppThemePalette(
        theme: .native,
        vibrancy: .balanced,
        isDark: false,
        accentHex: "#2F66D0",
        accent: Color(hex: "#2F66D0"),
        canvasBg: Color(nsColor: .windowBackgroundColor),
        surfaceBg: Color(nsColor: .controlBackgroundColor),
        elevatedBg: Color(nsColor: .textBackgroundColor),
        kanbanColumnBg: Color.primary.opacity(0.035),
        hairline: Color.primary.opacity(0.08),
        strongHairline: Color.primary.opacity(0.14),
        subtleFill: Color.primary.opacity(0.035),
        hoverFill: Color.primary.opacity(0.055),
        headerTintOpacity: 0.08,
        cardTintOpacity: 0.045,
        colorfulTags: true
    )

    static func resolve(profile: UserProfile, colorScheme: ColorScheme) -> AppThemePalette {
        let isDark = colorScheme == .dark
        let accentHex = profile.useSystemAccentColor
            ? Color.systemAccentHex()
            : (ColorHex.normalize(profile.accentColorHex) ?? "#2F66D0")
        let accentColor = profile.useSystemAccentColor
            ? Color(nsColor: .controlAccentColor)
            : Color(hex: accentHex)
        let vibrancy = profile.colorVibrancy

        let headerTint: Double
        let cardTint: Double
        switch vibrancy {
        case .subtle:
            headerTint = isDark ? 0.05 : 0.035
            cardTint = 0.025
        case .balanced:
            headerTint = isDark ? 0.11 : 0.075
            cardTint = 0.05
        case .expressive:
            headerTint = isDark ? 0.19 : 0.135
            cardTint = 0.095
        }

        let canvasBg: Color
        let surfaceBg: Color
        let elevatedBg: Color
        let kanbanColBg: Color
        let hairline: Color
        let strongHairline: Color
        let subtleFill: Color
        let hoverFill: Color

        switch profile.colorTheme {
        case .native:
            canvasBg = Color(nsColor: .windowBackgroundColor)
            surfaceBg = Color(nsColor: .controlBackgroundColor)
            elevatedBg = Color(nsColor: .textBackgroundColor)
            kanbanColBg = Color.primary.opacity(isDark ? 0.045 : 0.035)
            hairline = Color.primary.opacity(isDark ? 0.10 : 0.08)
            strongHairline = Color.primary.opacity(isDark ? 0.18 : 0.14)
            subtleFill = Color.primary.opacity(isDark ? 0.045 : 0.035)
            hoverFill = Color.primary.opacity(isDark ? 0.075 : 0.055)

        case .tinted:
            let baseCanvas = isDark ? "#1B1C20" : "#F3F4F6"
            let baseSurface = isDark ? "#24262B" : "#FFFFFF"
            let baseElevated = isDark ? "#2D3037" : "#FFFFFF"
            let cRatio: Double = isDark
                ? (vibrancy == .subtle ? 0.05 : (vibrancy == .balanced ? 0.09 : 0.15))
                : (vibrancy == .subtle ? 0.035 : (vibrancy == .balanced ? 0.065 : 0.115))
            let sRatio = cRatio * (isDark ? 0.72 : 0.38)
            let eRatio = cRatio * (isDark ? 0.55 : 0.16)

            canvasBg = Color(hex: ColorHex.blend(baseCanvas, with: accentHex, ratio: cRatio))
            surfaceBg = Color(hex: ColorHex.blend(baseSurface, with: accentHex, ratio: sRatio))
            elevatedBg = Color(hex: ColorHex.blend(baseElevated, with: accentHex, ratio: eRatio))
            kanbanColBg = accentColor.opacity(isDark ? (0.06 + cardTint * 0.5) : (0.032 + cardTint * 0.45))
            hairline = isDark ? accentColor.opacity(0.18) : accentColor.opacity(0.14)
            strongHairline = isDark ? accentColor.opacity(0.30) : accentColor.opacity(0.24)
            subtleFill = accentColor.opacity(isDark ? 0.075 : 0.045)
            hoverFill = accentColor.opacity(isDark ? 0.12 : 0.075)

        case .warmPaper, .nordic, .botanical, .midnight, .roseQuartz:
            let t = profile.colorTheme
            let rawCanvas = isDark ? t.darkCanvasHex : t.lightCanvasHex
            let rawSurface = isDark ? t.darkSurfaceHex : t.lightSurfaceHex
            let rawElevated = isDark ? t.darkElevatedHex : t.lightElevatedHex
            let neutralCanvas = isDark ? "#1E1E20" : "#F5F5F7"
            let neutralSurface = isDark ? "#27272A" : "#FFFFFF"

            let finalCanvas: String
            let finalSurface: String
            switch vibrancy {
            case .subtle:
                finalCanvas = ColorHex.blend(rawCanvas, with: neutralCanvas, ratio: 0.42)
                finalSurface = ColorHex.blend(rawSurface, with: neutralSurface, ratio: 0.45)
            case .balanced:
                finalCanvas = rawCanvas
                finalSurface = rawSurface
            case .expressive:
                finalCanvas = ColorHex.blend(rawCanvas, with: t.suggestedAccentHex, ratio: isDark ? 0.08 : 0.055)
                finalSurface = ColorHex.blend(rawSurface, with: t.suggestedAccentHex, ratio: isDark ? 0.045 : 0.025)
            }

            canvasBg = Color(hex: finalCanvas)
            surfaceBg = Color(hex: finalSurface)
            elevatedBg = Color(hex: rawElevated)
            let themeTint = Color(hex: t.suggestedAccentHex)
            kanbanColBg = themeTint.opacity(isDark ? 0.075 : 0.048)
            hairline = isDark ? Color.white.opacity(0.10) : themeTint.opacity(0.15)
            strongHairline = isDark ? Color.white.opacity(0.18) : themeTint.opacity(0.26)
            subtleFill = isDark ? Color.white.opacity(0.05) : themeTint.opacity(0.055)
            hoverFill = isDark ? Color.white.opacity(0.085) : themeTint.opacity(0.085)

        case .customSurface:
            let derived = ColorHex.deriveAdaptiveSurfaces(
                from: profile.customSurfaceHex,
                isDark: isDark,
                vibrancy: vibrancy
            )
            canvasBg = Color(hex: derived.canvas)
            surfaceBg = Color(hex: derived.surface)
            elevatedBg = Color(hex: derived.elevated)
            let customHue = Color(hex: profile.customSurfaceHex)
            kanbanColBg = isDark ? Color.white.opacity(0.05) : customHue.opacity(0.14)
            hairline = Color.primary.opacity(isDark ? 0.11 : 0.09)
            strongHairline = Color.primary.opacity(isDark ? 0.20 : 0.16)
            subtleFill = Color.primary.opacity(isDark ? 0.055 : 0.042)
            hoverFill = Color.primary.opacity(isDark ? 0.09 : 0.068)
        }

        return AppThemePalette(
            theme: profile.colorTheme,
            vibrancy: vibrancy,
            isDark: isDark,
            accentHex: accentHex,
            accent: accentColor,
            canvasBg: canvasBg,
            surfaceBg: surfaceBg,
            elevatedBg: elevatedBg,
            kanbanColumnBg: kanbanColBg,
            hairline: hairline,
            strongHairline: strongHairline,
            subtleFill: subtleFill,
            hoverFill: hoverFill,
            headerTintOpacity: headerTint,
            cardTintOpacity: cardTint,
            colorfulTags: profile.colorfulTagsEnabled
        )
    }

    func color(for status: ProjectStatus) -> Color {
        switch status {
        case .planning: return UIStyle.indigo
        case .active: return accent
        case .paused: return UIStyle.warning
        case .completed: return UIStyle.success
        case .archived: return .secondary
        }
    }

    func color(for status: TaskStatus) -> Color {
        switch status {
        case .todo: return .secondary
        case .inProgress: return accent
        case .review: return UIStyle.indigo
        case .done: return UIStyle.success
        }
    }

    func tagColor(for tag: String) -> Color {
        colorfulTags ? Color(hex: ColorHex.deterministicTagHex(for: tag)) : .secondary
    }

    func sidebarIconColor(for section: SidebarSection, isSelected: Bool) -> Color {
        if isSelected { return accent }
        if vibrancy == .subtle { return .secondary }
        let alpha: Double = vibrancy == .expressive ? 0.96 : 0.80
        switch section {
        case .dashboard: return accent.opacity(alpha)
        case .allTasks: return UIStyle.success.opacity(alpha)
        case .calendar: return UIStyle.warning.opacity(alpha)
        case .reports: return UIStyle.indigo.opacity(alpha)
        case .integrations: return Color(hex: "#198099").opacity(alpha)
        case .profile: return accent.opacity(alpha)
        case .project: return .secondary
        }
    }
}

private struct AppThemeKey: EnvironmentKey {
    static let defaultValue: AppThemePalette = .defaultLight
}

extension EnvironmentValues {
    var appTheme: AppThemePalette {
        get { self[AppThemeKey.self] }
        set { self[AppThemeKey.self] = newValue }
    }
}

struct ThemedHeaderBackground: View {
    var tintOverride: Color? = nil
    @Environment(\.appTheme) private var theme

    var body: some View {
        let tint = tintOverride ?? theme.accent
        ZStack {
            Rectangle().fill(.bar)
            LinearGradient(
                colors: [
                    tint.opacity(theme.headerTintOpacity),
                    tint.opacity(theme.headerTintOpacity * 0.28),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct TagPill: View {
    let text: String
    var fontSize: CGFloat = 10.5
    @Environment(\.appTheme) private var theme

    var body: some View {
        if theme.colorfulTags {
            let hue = Color(hex: ColorHex.deterministicTagHex(for: text))
            let bgOpacity: Double = {
                switch theme.vibrancy {
                case .subtle: return theme.isDark ? 0.13 : 0.08
                case .balanced: return theme.isDark ? 0.18 : 0.11
                case .expressive: return theme.isDark ? 0.24 : 0.16
                }
            }()
            Text(text)
                .font(.system(size: fontSize, weight: .medium))
                .foregroundStyle(theme.isDark ? hue.opacity(0.95) : hue)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(hue.opacity(bgOpacity), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .stroke(hue.opacity(theme.isDark ? 0.28 : 0.22), lineWidth: 0.6)
                )
        } else {
            Text(text)
                .font(.system(size: fontSize, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
        }
    }
}

// MARK: - Unrestricted Free Color Picker (Curated Families + macOS Color Wheel/Eyedropper + #Hex + Recent)

struct FreeColorPickerRow: View {
    @Binding var selectedHex: String
    var quickSwatches: [(name: String, hex: String)] = UIStyle.accentColors
    var recentColors: [String] = []
    var showSurfacePresets: Bool = false
    var showHexPill: Bool = true
    var onCommitColor: ((String) -> Void)? = nil
    var onRecordRecent: ((String) -> Void)? = nil

    @State private var isStudioPresented = false
    @Environment(\.appTheme) private var theme

    private var normalizedSelected: String {
        ColorHex.normalize(selectedHex) ?? "#2F66D0"
    }

    private var isCustomSelected: Bool {
        !quickSwatches.contains { $0.hex.caseInsensitiveCompare(normalizedSelected) == .orderedSame }
    }

    var body: some View {
        HStack(spacing: 7) {
            ForEach(quickSwatches, id: \.hex) { swatch in
                swatchCircle(
                    hex: swatch.hex,
                    tooltip: "\(swatch.name) (\(swatch.hex))",
                    isSelected: normalizedSelected.caseInsensitiveCompare(swatch.hex) == .orderedSame
                ) {
                    applyColor(swatch.hex, recordRecent: false)
                }
            }

            if isCustomSelected {
                swatchCircle(
                    hex: normalizedSelected,
                    tooltip: UIStyle.colorName(for: normalizedSelected) ?? "Màu tùy chỉnh (\(normalizedSelected))",
                    isSelected: true
                ) {
                    isStudioPresented = true
                }
            }

            Button {
                isStudioPresented.toggle()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(
                            AngularGradient(
                                colors: [
                                    Color(hex: "#EF4444"),
                                    Color(hex: "#F59E0B"),
                                    Color(hex: "#10B981"),
                                    Color(hex: "#0EA5E9"),
                                    Color(hex: "#6366F1"),
                                    Color(hex: "#EC4899"),
                                    Color(hex: "#EF4444")
                                ],
                                center: .center
                            )
                        )
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle()
                                .fill(Color(hex: normalizedSelected))
                                .frame(width: 7, height: 7)
                        )

                    if showHexPill {
                        Text(normalizedSelected)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.primary)
                    } else {
                        Text("Tự chọn")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.primary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    isStudioPresented ? theme.accent.opacity(0.14) : theme.subtleFill,
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(isStudioPresented ? theme.accent.opacity(0.5) : theme.strongHairline, lineWidth: 0.75)
                )
            }
            .buttonStyle(.plain)
            .help("Mở bảng chọn màu tự do, bánh xe màu macOS, ống hút màu & nhập mã #Hex")
            .popover(isPresented: $isStudioPresented, arrowEdge: .bottom) {
                FreeColorStudioPopover(
                    selectedHex: $selectedHex,
                    recentColors: recentColors,
                    showSurfacePresets: showSurfacePresets,
                    onCommitColor: { hex in
                        selectedHex = hex
                        onCommitColor?(hex)
                    },
                    onRecordRecent: onRecordRecent
                )
            }
        }
    }

    private func applyColor(_ hex: String, recordRecent: Bool) {
        let norm = ColorHex.normalize(hex) ?? hex
        selectedHex = norm
        onCommitColor?(norm)
        if recordRecent {
            onRecordRecent?(norm)
        }
    }

    private func swatchCircle(hex: String, tooltip: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 22, height: 22)
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color.contrastingForeground(forHex: hex))
                    }
                }
                .overlay(
                    Circle()
                        .strokeBorder(
                            Color.primary.opacity(isSelected ? 0.35 : 0.14),
                            lineWidth: isSelected ? 1.5 : 0.75
                        )
                )
                .overlay(
                    Circle()
                        .stroke(isSelected ? Color(hex: hex).opacity(0.55) : Color.clear, lineWidth: 1.5)
                        .padding(-2.5)
                )
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}

private struct FreeColorStudioPopover: View {
    @Binding var selectedHex: String
    let recentColors: [String]
    let showSurfacePresets: Bool
    let onCommitColor: (String) -> Void
    let onRecordRecent: ((String) -> Void)?

    @State private var hexDraft: String = ""
    @State private var hexError: Bool = false
    @State private var copiedHex: Bool = false
    @State private var didPickCustom: Bool = false
    @Environment(\.appTheme) private var theme

    private var normalizedCurrent: String {
        ColorHex.normalize(selectedHex) ?? "#2F66D0"
    }

    private var colorPickerBinding: Binding<Color> {
        Binding(
            get: { Color(hex: normalizedCurrent) },
            set: { newColor in
                if let hex = newColor.hexString {
                    hexDraft = hex
                    hexError = false
                    didPickCustom = true
                    onCommitColor(hex)
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Top live preview + Hex editor + copy + randomize
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: normalizedCurrent))
                    .frame(width: 38, height: 38)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.75)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(UIStyle.colorName(for: normalizedCurrent) ?? "Màu tùy chỉnh")
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        TextField("#2F66D0", text: $hexDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5, design: .monospaced))
                            .frame(width: 96)
                            .controlSize(.small)
                            .onChange(of: hexDraft) { _, newValue in
                                if let norm = ColorHex.normalize(newValue) {
                                    hexError = false
                                    if norm.caseInsensitiveCompare(normalizedCurrent) != .orderedSame {
                                        didPickCustom = true
                                        onCommitColor(norm)
                                    }
                                } else {
                                    hexError = !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                }
                            }
                            .onSubmit {
                                if let norm = ColorHex.normalize(hexDraft) {
                                    hexDraft = norm
                                    hexError = false
                                    didPickCustom = true
                                    onCommitColor(norm)
                                    onRecordRecent?(norm)
                                }
                            }

                        Button {
                            MacOSBridge.copyToClipboard(normalizedCurrent)
                            copiedHex = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.2))
                                copiedHex = false
                            }
                        } label: {
                            Image(systemName: copiedHex ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 11))
                                .foregroundStyle(copiedHex ? UIStyle.success : .secondary)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Copy mã màu \(normalizedCurrent)")

                        Button {
                            let randomHex = ColorHex.randomPleasantHex()
                            hexDraft = randomHex
                            hexError = false
                            didPickCustom = true
                            onCommitColor(randomHex)
                            onRecordRecent?(randomHex)
                        } label: {
                            Image(systemName: "die.face.5")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Gợi ý ngẫu nhiên một tông màu hài hòa")
                    }
                }
            }

            if hexError {
                Text("Mã Hex hợp lệ dạng #RRGGBB hoặc #RGB (VD: #3B82F6)")
                    .font(.caption2)
                    .foregroundStyle(UIStyle.danger)
            }

            // Native macOS ColorPicker (Color Wheel, RGB/HSB/CMYK Sliders, Pencils, Eyedropper)
            HStack {
                ColorPicker(selection: colorPickerBinding, supportsOpacity: false) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Bảng màu macOS & Ống hút màu")
                            .font(.system(size: 12, weight: .medium))
                        Text("Bánh xe màu, RGB/HSB và hút màu từ màn hình")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(theme.hairline, lineWidth: 0.75))

            if !recentColors.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("MÀU ĐÃ DÙNG GẦN ĐÂY")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 7) {
                        ForEach(recentColors.prefix(9), id: \.self) { hex in
                            miniColorDot(hex: hex, name: hex) {
                                hexDraft = hex
                                hexError = false
                                onCommitColor(hex)
                            }
                        }
                    }
                }
            }

            Divider()

            if showSurfacePresets {
                VStack(alignment: .leading, spacing: 8) {
                    Text("GỢI Ý MÀU NỀN KHÔNG GIAN")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 6)], spacing: 6) {
                        ForEach(UIStyle.surfacePresets, id: \.hex) { item in
                            let active = normalizedCurrent.caseInsensitiveCompare(item.hex) == .orderedSame
                            Button {
                                hexDraft = item.hex
                                hexError = false
                                onCommitColor(item.hex)
                                onRecordRecent?(item.hex)
                            } label: {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(Color(hex: item.hex))
                                        .frame(width: 16, height: 16)
                                        .overlay(Circle().stroke(Color.primary.opacity(0.18), lineWidth: 0.75))
                                    Text(item.name)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(active ? theme.accent.opacity(0.13) : theme.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(active ? theme.accent : theme.hairline, lineWidth: active ? 1.2 : 0.75))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(UIStyle.colorFamilies, id: \.title) { family in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(family.title.uppercased())
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                ForEach(family.swatches, id: \.hex) { swatch in
                                    miniColorDot(hex: swatch.hex, name: "\(swatch.name) (\(swatch.hex))") {
                                        hexDraft = swatch.hex
                                        hexError = false
                                        didPickCustom = false
                                        onCommitColor(swatch.hex)
                                        onRecordRecent?(swatch.hex)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 288)
        .onAppear {
            hexDraft = normalizedCurrent
            hexError = false
            didPickCustom = false
        }
        .onDisappear {
            if didPickCustom, let norm = ColorHex.normalize(selectedHex) {
                onRecordRecent?(norm)
            }
        }
    }

    private func miniColorDot(hex: String, name: String, action: @escaping () -> Void) -> some View {
        let isSelected = normalizedCurrent.caseInsensitiveCompare(hex) == .orderedSame
        return Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 24, height: 24)
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.contrastingForeground(forHex: hex))
                    }
                }
                .overlay(
                    Circle()
                        .strokeBorder(Color.primary.opacity(isSelected ? 0.35 : 0.14), lineWidth: isSelected ? 1.5 : 0.75)
                )
        }
        .buttonStyle(.plain)
        .help(name)
    }
}

enum UIStyle {
    static let projectColors: [(name: String, hex: String)] = [
        ("Cobalt", "#2F66D0"),
        ("Rừng thông", "#1F8A65"),
        ("Chàm", "#5B5CE6"),
        ("Hổ phách", "#C97A18"),
        ("San hô", "#E85D4A"),
        ("Đỏ rượu", "#C93B52"),
        ("Xanh đá", "#198099"),
        ("Than chì", "#525B6B")
    ]

    static let accentColors: [(name: String, hex: String)] = [
        ("Cobalt", "#2F66D0"),
        ("Rừng thông", "#1F8A65"),
        ("Chàm", "#5B5CE6"),
        ("Hổ phách", "#C97A18"),
        ("San hô", "#E85D4A"),
        ("Đỏ rượu", "#C93B52"),
        ("Xanh đá", "#198099"),
        ("Hồng mận", "#C23B85")
    ]

    static let colorFamilies: [(title: String, swatches: [(name: String, hex: String)])] = [
        ("Cổ điển & Chuyên nghiệp", [
            ("Cobalt", "#2F66D0"),
            ("Chàm", "#5B5CE6"),
            ("Xanh biển", "#0EA5E9"),
            ("Xanh đá", "#198099"),
            ("Rừng thông", "#1F8A65"),
            ("Than chì", "#525B6B")
        ]),
        ("Ấm áp & Nổi bật", [
            ("San hô", "#E85D4A"),
            ("Đỏ rượu", "#C93B52"),
            ("Cam đất", "#D97706"),
            ("Hổ phách", "#C97A18"),
            ("Vàng nghệ", "#CA8A04"),
            ("Nâu cacao", "#8B5E3C")
        ]),
        ("Sáng tạo & Hiện đại", [
            ("Oải hương", "#7C5CE6"),
            ("Tím lan", "#A855F7"),
            ("Hồng mận", "#C23B85"),
            ("Hồng phấn", "#EC4899"),
            ("Ngọc bích", "#10B981"),
            ("Lá mạ", "#65A30D")
        ]),
        ("Dịu nhẹ & Pastel", [
            ("Xanh sương", "#60A5FA"),
            ("Tím sương", "#A78BFA"),
            ("Bạc hà", "#34D399"),
            ("Đào dịu", "#FB923C"),
            ("Hoa hồng", "#F472B6"),
            ("Cát ấm", "#C8A27A")
        ])
    ]

    static let surfacePresets: [(name: String, hex: String)] = [
        ("Giấy ngà", "#F7F3EA"),
        ("Sương lam", "#EDF3FA"),
        ("Lá trà", "#EFF6F1"),
        ("Oải hương", "#F3F1FB"),
        ("Hồng phấn", "#FBF1F5"),
        ("Cát ấm", "#F5EDE2"),
        ("Đêm mực", "#151926"),
        ("Than trầm", "#1F1D1B")
    ]

    static func colorName(for hex: String) -> String? {
        guard let norm = ColorHex.normalize(hex) else { return nil }
        for family in colorFamilies {
            if let found = family.swatches.first(where: { $0.hex.caseInsensitiveCompare(norm) == .orderedSame }) {
                return found.name
            }
        }
        if let found = surfacePresets.first(where: { $0.hex.caseInsensitiveCompare(norm) == .orderedSame }) {
            return found.name
        }
        return nil
    }

    static let avatarEmojis: [String] = [
        "🚀", "👨‍💻", "👩‍💻", "🎨", "🧠", "⚡️", "🌿", "🦊",
        "☕️", "🎯", "🔥", "✨", "📐", "🎧", "🏔️", "🌊",
        "🦉", "🐉", "🍀", "💎"
    ]

    static let avatarSymbols: [String] = [
        "person.fill",
        "sparkles",
        "laptopcomputer",
        "terminal.fill",
        "paintbrush.pointed.fill",
        "bolt.fill",
        "leaf.fill",
        "star.fill",
        "crown.fill",
        "flame.fill",
        "cube.fill",
        "globe.asia.australia.fill"
    ]

    static let projectIcons: [String] = [
        "square.grid.2x2.fill",
        "folder.fill",
        "chart.bar.doc.horizontal.fill",
        "hammer.fill",
        "square.3.layers.3d",
        "laptopcomputer",
        "briefcase.fill",
        "tray.full.fill",
        "cube.fill",
        "doc.text.fill"
    ]

    @MainActor private static var symbolResolutionCache: [String: String] = [:]

    /// Maps legacy/non-existent SF Symbol names (e.g. `layers.fill`) to guaranteed valid macOS SF Symbols.
    @MainActor static func resolvedProjectSymbol(_ rawName: String) -> String {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "square.grid.2x2.fill" }
        if let cached = symbolResolutionCache[trimmed] {
            return cached
        }
        let aliasMap: [String: String] = [
            "layers.fill": "square.3.layers.3d",
            "layers": "square.3.layers.3d"
        ]
        let candidate = aliasMap[trimmed] ?? trimmed
        let resolved = NSImage(systemSymbolName: candidate, accessibilityDescription: nil) != nil
            ? candidate
            : "square.grid.2x2.fill"
        symbolResolutionCache[trimmed] = resolved
        return resolved
    }

    static let cobalt = Color(hex: "#2F66D0")
    static let success = Color(hex: "#1F8A65")
    static let warning = Color(hex: "#C97A18")
    static let danger = Color(hex: "#D13B3B")
    static let indigo = Color(hex: "#7C5CE6")
    static let slate = Color(hex: "#4B6B9B")

    static let canvasBg = Color(nsColor: .windowBackgroundColor)
    static let surfaceBg = Color(nsColor: .controlBackgroundColor)
    static let elevatedBg = Color(nsColor: .textBackgroundColor)
    static let hairline = Color.primary.opacity(0.08)
    static let strongHairline = Color.primary.opacity(0.14)
    static let subtleFill = Color.primary.opacity(0.035)
    static let hoverFill = Color.primary.opacity(0.055)

    // Pre-allocated cached formatters (never allocate DateFormatter inside SwiftUI body!)
    @MainActor private static let shortDateFmt: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM/yyyy"
        return df
    }()

    @MainActor private static let dayMonthFmt: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM"
        return df
    }()

    @MainActor private static let dateTimeFmt: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM · HH:mm"
        return df
    }()

    @MainActor private static let fullDateFmt: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "EEEE, d 'tháng' M, yyyy"
        return df
    }()

    @MainActor private static let monthYearFmt: DateFormatter = {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "MMMM, yyyy"
        return df
    }()

    private static let homePath = FileManager.default.homeDirectoryForCurrentUser.path

    static func color(for status: ProjectStatus) -> Color {
        switch status {
        case .planning: return indigo
        case .active: return cobalt
        case .paused: return warning
        case .completed: return success
        case .archived: return .secondary
        }
    }

    static func color(for status: TaskStatus) -> Color {
        switch status {
        case .todo: return .secondary
        case .inProgress: return cobalt
        case .review: return indigo
        case .done: return success
        }
    }

    static func color(for priority: PriorityLevel) -> Color {
        switch priority {
        case .low: return .secondary
        case .medium: return slate
        case .high: return warning
        case .urgent: return danger
        }
    }

    @MainActor static func shortDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return shortDateFmt.string(from: date)
    }

    @MainActor static func compactDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Hôm nay" }
        if cal.isDateInTomorrow(date) { return "Ngày mai" }
        if cal.isDateInYesterday(date) { return "Hôm qua" }
        return dayMonthFmt.string(from: date)
    }

    @MainActor static func fullVietnameseDate(_ date: Date = Date()) -> String {
        let s = fullDateFmt.string(from: date)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    @MainActor static func monthYear(_ date: Date) -> String {
        let s = monthYearFmt.string(from: date)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    @MainActor static func dateTime(_ date: Date) -> String {
        dateTimeFmt.string(from: date)
    }

    @MainActor static func dayMonth(_ date: Date) -> String {
        dayMonthFmt.string(from: date)
    }

    static func prettyPath(_ rawPath: String) -> String {
        var display = rawPath
        if let range = display.range(of: "/Library/CloudStorage/") {
            display = String(display[range.upperBound...])
        } else if display.hasPrefix(homePath) {
            display = "~" + display.dropFirst(homePath.count)
        }
        return display.replacingOccurrences(of: "/", with: " › ")
    }
}

// MARK: - Tactile Apple Button Style

struct TactileTileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.982 : 1.0)
            .opacity(configuration.isPressed ? 0.88 : 1.0)
            .animation(AppleMotion.snappy, value: configuration.isPressed)
    }
}

// MARK: - Cached Native Visual Primitives

struct NativeFileIcon: View, Equatable {
    let path: String
    var size: CGFloat = 28

    var body: some View {
        Image(nsImage: SharedIconCache.shared.icon(forPath: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

struct CircularProgressRing: View, Equatable {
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

struct QuietBadge: View {
    let text: String
    let color: Color
    var showDot: Bool = true
    var showChevron: Bool = false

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
                .lineLimit(1)
            if showChevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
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

struct PriorityIndicator: View, Equatable {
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
                    .font(.system(size: 11.5, weight: .semibold))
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
            .padding(.bottom, 1)

            content()
        }
    }
}

struct HairlineSurface<Content: View>: View {
    var cornerRadius: CGFloat = 10
    var padding: CGFloat = 0
    @ViewBuilder let content: () -> Content
    @Environment(\.appTheme) private var theme

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(theme.surfaceBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(theme.hairline, lineWidth: 0.75)
            )
    }
}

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

struct LinearSlimProgress: View, Equatable {
    let progress: Double
    let tint: Color
    var height: CGFloat = 4.5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(progress > 0 ? height : 0, geo.size.width * max(0, min(1, progress))))
                    .animation(AppleMotion.smooth, value: progress)
            }
        }
        .frame(height: height)
    }
}

// MARK: - Zero-Lag Debounced Async PDF Preview (Never blocks typing or tab switching!)

struct AsyncPDFPreview: View {
    let store: AppStore
    let projectId: UUID?
    var onlyActiveProjects: Bool = false
    let extraNote: String

    @State private var pdfData: Data?
    @State private var revision: Int = 0

    private var triggerKey: String {
        "\(projectId?.uuidString ?? "all")|\(onlyActiveProjects)|\(store.dataRevision)|\(extraNote)"
    }

    var body: some View {
        ZStack {
            if let pdfData {
                PDFPreviewRepresentable(data: pdfData, revision: revision)
            } else {
                ProgressView("Đang dựng bản in PDF...")
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .underPageBackgroundColor))
            }
        }
        .task(id: triggerKey) {
            // Debounce typing so keystrokes remain 120fps smooth
            if pdfData != nil {
                try? await Task.sleep(for: .milliseconds(220))
                if Task.isCancelled { return }
            }
            let bundle = store.buildReportBundle(
                projectId: projectId,
                onlyActiveProjects: onlyActiveProjects,
                extraNote: extraNote
            )
            let rendered = await Task.detached(priority: .userInitiated) {
                ReportGenerator.generatePDF(bundle: bundle)
            }.value
            guard !Task.isCancelled else { return }
            self.pdfData = rendered
            self.revision &+= 1
        }
    }
}

struct PDFPreviewRepresentable: NSViewRepresentable {
    let data: Data
    let revision: Int

    final class Coordinator {
        var lastRevision: Int = -1
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        view.backgroundColor = NSColor.underPageBackgroundColor
        view.document = PDFDocument(data: data)
        context.coordinator.lastRevision = revision
        return view
    }

    func updateNSView(_ nsView: PDFView, context: Context) {
        guard context.coordinator.lastRevision != revision else { return }
        context.coordinator.lastRevision = revision
        nsView.document = PDFDocument(data: data)
    }
}

// MARK: - Live Task Timer Toolbar Pill (Isolated TimelineView, Zero Parent Re-Renders)

struct LiveTimerToolbarPill: View {
    @Bindable var store: AppStore

    var body: some View {
        if let timer = store.activeTimer, let task = store.task(for: timer.taskId) {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                HStack(spacing: 7) {
                    Circle()
                        .fill(timer.isPaused ? Color(hex: "#C97A18") : Color(hex: "#D13B3B"))
                        .frame(width: 7, height: 7)

                    Text(timer.formattedElapsed(at: context.date))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.primary)

                    Text(task.title)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: 150, alignment: .leading)

                    Button {
                        store.togglePauseTimer()
                    } label: {
                        Image(systemName: timer.isPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .help(timer.isPaused ? "Tiếp tục bấm giờ" : "Tạm dừng")

                    Button {
                        store.stopAndLogTimer()
                    } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "#D13B3B"))
                    }
                    .buttonStyle(.plain)
                    .help("Dừng & lưu giờ làm việc")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(timer.isPaused ? Color(hex: "#C97A18").opacity(0.10) : Color(hex: "#D13B3B").opacity(0.10))
                )
                .overlay(
                    Capsule()
                        .stroke(timer.isPaused ? Color(hex: "#C97A18").opacity(0.28) : Color(hex: "#D13B3B").opacity(0.28), lineWidth: 0.75)
                )
            }
        }
    }
}

// MARK: - Clean Native Markdown Document Renderer (for Project Notes & Briefs)

struct MarkdownNotesPreview: View {
    let markdown: String
    var accent: Color = Color(hex: "#2F66D0")

    var body: some View {
        let lines = markdown.components(separatedBy: .newlines)
        VStack(alignment: .leading, spacing: 6) {
            if markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Chưa có ghi chú. Chuyển sang chế độ Soạn thảo hoặc chọn một mẫu ghi chú.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, rawLine in
                    markdownLineView(rawLine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func markdownLineView(_ rawLine: String) -> some View {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 2)
        } else if trimmed.hasPrefix("### ") {
            inlineMarkdownText(String(trimmed.dropFirst(4)))
                .font(.system(size: 13.5, weight: .semibold))
                .padding(.top, 4)
        } else if trimmed.hasPrefix("## ") {
            inlineMarkdownText(String(trimmed.dropFirst(3)))
                .font(.system(size: 14.5, weight: .bold))
                .padding(.top, 6)
        } else if trimmed.hasPrefix("# ") {
            inlineMarkdownText(String(trimmed.dropFirst(2)))
                .font(.system(size: 16.5, weight: .bold))
                .padding(.top, 6)
        } else if trimmed.hasPrefix("- [x] ") || trimmed.hasPrefix("- [X] ") {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "checkmark.square.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Color(hex: "#1F8A65"))
                    .padding(.top, 2)
                inlineMarkdownText(String(trimmed.dropFirst(6)))
                    .font(.system(size: 13))
                    .strikethrough(true)
                    .foregroundStyle(.secondary)
            }
        } else if trimmed.hasPrefix("- [ ] ") {
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "square")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                inlineMarkdownText(String(trimmed.dropFirst(6)))
                    .font(.system(size: 13))
            }
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .top, spacing: 7) {
                Circle()
                    .fill(accent.opacity(0.75))
                    .frame(width: 4.5, height: 4.5)
                    .padding(.top, 6)
                inlineMarkdownText(String(trimmed.dropFirst(2)))
                    .font(.system(size: 13))
            }
        } else if trimmed.hasPrefix("> ") {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(accent.opacity(0.55))
                    .frame(width: 3)
                inlineMarkdownText(String(trimmed.dropFirst(2)))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        } else if trimmed == "---" || trimmed == "***" {
            Divider().padding(.vertical, 4)
        } else {
            inlineMarkdownText(rawLine)
                .font(.system(size: 13))
                .lineSpacing(3)
        }
    }

    private func inlineMarkdownText(_ text: String) -> Text {
        if let attr = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attr)
        }
        return Text(text)
    }
}

struct SubtaskProgressPill: View, Equatable {
    let completed: Int
    let total: Int

    var body: some View {
        if total > 0 {
            HStack(spacing: 3) {
                Image(systemName: completed == total ? "checklist.checked" : "checklist")
                    .font(.system(size: 9.5))
                Text("\(completed)/\(total)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
            }
            .foregroundStyle(completed == total ? Color(hex: "#1F8A65") : .secondary)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(
                (completed == total ? Color(hex: "#1F8A65") : Color.primary).opacity(0.08),
                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
            )
        }
    }
}

// MARK: - User Avatar Component (Photo / Initials / Emoji / SF Symbol)

struct UserAvatarView: View {
    let profile: UserProfile
    let cachedImage: NSImage?
    var size: CGFloat = 34
    var showStatusBadge: Bool = false
    var showRing: Bool = false

    private var tintColor: Color {
        Color(hex: profile.avatarColorHex)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            avatarCore
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(
                            showRing ? tintColor.opacity(0.55) : Color.primary.opacity(0.10),
                            lineWidth: showRing ? max(1.5, size * 0.04) : 0.75
                        )
                )

            if showStatusBadge, profile.hasCustomStatus {
                let badgeSize = max(12, size * 0.36)
                ZStack {
                    Circle()
                        .fill(UIStyle.surfaceBg)
                    Circle()
                        .stroke(UIStyle.hairline, lineWidth: 0.75)
                    let em = profile.statusEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !em.isEmpty {
                        Text(em)
                            .font(.system(size: badgeSize * 0.62))
                    } else {
                        Circle()
                            .fill(Color(hex: "#1F8A65"))
                            .frame(width: badgeSize * 0.55, height: badgeSize * 0.55)
                    }
                }
                .frame(width: badgeSize, height: badgeSize)
                .offset(x: size * 0.06, y: size * 0.06)
            }
        }
    }

    @ViewBuilder
    private var avatarCore: some View {
        switch profile.avatarKind {
        case .photo:
            if let nsImg = cachedImage {
                Image(nsImage: nsImg)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                initialsCircle
            }

        case .initials:
            initialsCircle

        case .emoji:
            ZStack {
                LinearGradient(
                    colors: [tintColor.opacity(0.18), tintColor.opacity(0.32)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(profile.avatarEmoji.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "🚀" : profile.avatarEmoji)
                    .font(.system(size: size * 0.52))
            }

        case .sfSymbol:
            ZStack {
                LinearGradient(
                    colors: [tintColor.opacity(0.88), tintColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: profile.avatarSymbol.isEmpty ? "person.fill" : profile.avatarSymbol)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(Color.contrastingForeground(forHex: profile.avatarColorHex))
            }
        }
    }

    private var initialsCircle: some View {
        ZStack {
            LinearGradient(
                colors: [tintColor.opacity(0.84), tintColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Text(profile.initials)
                .font(.system(size: max(10, size * 0.39), weight: .semibold, design: .rounded))
                .foregroundStyle(Color.contrastingForeground(forHex: profile.avatarColorHex))
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Project Logo Badge (Custom Logo Image + Styled SF Symbol Fallback)

struct ProjectLogoView: View {
    let cacheKey: String
    let logoImageData: Data?
    let iconName: String
    let colorHex: String
    var size: CGFloat = 28
    var cornerRadius: CGFloat? = nil

    init(project: Project, size: CGFloat = 28, cornerRadius: CGFloat? = nil) {
        self.cacheKey = project.id.uuidString
        self.logoImageData = project.logoImageData
        self.iconName = project.iconName
        self.colorHex = project.colorHex
        self.size = size
        self.cornerRadius = cornerRadius
    }

    init(
        cacheKey: String = "draft",
        logoImageData: Data?,
        iconName: String,
        colorHex: String,
        size: CGFloat = 28,
        cornerRadius: CGFloat? = nil
    ) {
        self.cacheKey = cacheKey
        self.logoImageData = logoImageData
        self.iconName = iconName
        self.colorHex = colorHex
        self.size = size
        self.cornerRadius = cornerRadius
    }

    private var accent: Color { Color(hex: colorHex) }
    private var resolvedCorner: CGFloat { cornerRadius ?? max(4.5, size * 0.24) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: resolvedCorner, style: .continuous)
        Group {
            if let nsImg = SharedProjectLogoCache.shared.image(forKey: cacheKey, data: logoImageData) {
                ZStack {
                    shape.fill(UIStyle.elevatedBg)
                    Image(nsImage: nsImg)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                }
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay(shape.stroke(accent.opacity(0.28), lineWidth: 0.75))
            } else {
                ZStack {
                    shape.fill(
                        LinearGradient(
                            colors: [accent.opacity(0.18), accent.opacity(0.09)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    Image(systemName: UIStyle.resolvedProjectSymbol(iconName))
                        .font(.system(size: max(9, size * 0.46), weight: .semibold))
                        .foregroundStyle(accent)
                }
                .frame(width: size, height: size)
                .overlay(shape.stroke(accent.opacity(0.24), lineWidth: 0.75))
            }
        }
    }
}

struct ProjectIdentityChip: View {
    let project: Project
    var logoSize: CGFloat = 15

    var body: some View {
        HStack(spacing: 5) {
            ProjectLogoView(project: project, size: logoSize, cornerRadius: max(3.5, logoSize * 0.24))
            Text(project.name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if !project.code.isEmpty {
                Text(project.code)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - Adaptive Resizable macOS Modal System

private struct SheetWindowConfigurator: NSViewRepresentable {
    let minSize: NSSize
    let idealSize: NSSize
    let maxSize: NSSize
    let resizable: Bool

    final class Coordinator {
        var configuredWindowNumber: Int?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.isHidden = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            guard let window = nsView.window else { return }
            guard context.coordinator.configuredWindowNumber != window.windowNumber else { return }
            context.coordinator.configuredWindowNumber = window.windowNumber

            if resizable {
                window.styleMask.insert(.resizable)
            }

            let referenceFrame = window.sheetParent?.frame
                ?? window.screen?.visibleFrame
                ?? NSScreen.main?.visibleFrame
                ?? NSRect(x: 0, y: 0, width: 1280, height: 800)

            let boundedMaxW = min(maxSize.width, max(minSize.width, floor(referenceFrame.width * 0.90)))
            let boundedMaxH = min(maxSize.height, max(minSize.height, floor(referenceFrame.height * 0.86)))

            let clampedMin = NSSize(
                width: min(minSize.width, boundedMaxW),
                height: min(minSize.height, boundedMaxH)
            )
            let clampedIdeal = NSSize(
                width: min(max(idealSize.width, clampedMin.width), boundedMaxW),
                height: min(max(idealSize.height, clampedMin.height), boundedMaxH)
            )

            window.minSize = clampedMin
            window.maxSize = NSSize(width: min(maxSize.width, 2000), height: min(maxSize.height, 1600))

            let currentSize = window.contentLayoutRect.size
            if abs(currentSize.width - clampedIdeal.width) > 2 || abs(currentSize.height - clampedIdeal.height) > 2 {
                window.setContentSize(clampedIdeal)
            }
        }
    }
}

struct AdaptiveModalFrameModifier: ViewModifier {
    let minWidth: CGFloat
    let idealWidth: CGFloat
    let maxWidth: CGFloat
    let minHeight: CGFloat
    let idealHeight: CGFloat
    let maxHeight: CGFloat
    let resizable: Bool

    func body(content: Content) -> some View {
        content
            .frame(
                minWidth: minWidth,
                idealWidth: idealWidth,
                maxWidth: maxWidth,
                minHeight: minHeight,
                idealHeight: idealHeight,
                maxHeight: maxHeight
            )
            .background(
                SheetWindowConfigurator(
                    minSize: NSSize(width: minWidth, height: minHeight),
                    idealSize: NSSize(width: idealWidth, height: idealHeight),
                    maxSize: NSSize(width: maxWidth, height: maxHeight),
                    resizable: resizable
                )
                .allowsHitTesting(false)
            )
    }
}

extension View {
    /// Replaces rigid fixed-size sheet frames with responsive, screen-clamped, user-resizable macOS modal sizing.
    func adaptiveModalFrame(
        minWidth: CGFloat,
        idealWidth: CGFloat,
        maxWidth: CGFloat = 960,
        minHeight: CGFloat,
        idealHeight: CGFloat,
        maxHeight: CGFloat = 860,
        resizable: Bool = true
    ) -> some View {
        modifier(
            AdaptiveModalFrameModifier(
                minWidth: minWidth,
                idealWidth: idealWidth,
                maxWidth: maxWidth,
                minHeight: minHeight,
                idealHeight: idealHeight,
                maxHeight: maxHeight,
                resizable: resizable
            )
        )
    }
}

// MARK: - Unified macOS Modal Header & Footer

struct MacModalHeader<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var codeBadge: String? = nil
    let onClose: () -> Void
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.appTheme) private var theme

    init(
        title: String,
        subtitle: String? = nil,
        codeBadge: String? = nil,
        onClose: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.codeBadge = codeBadge
        self.onClose = onClose
        self.leading = leading
        self.trailing = trailing
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                leading()

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)

                    if (subtitle != nil && !(subtitle?.isEmpty ?? true)) || (codeBadge != nil && !(codeBadge?.isEmpty ?? true)) {
                        HStack(spacing: 6) {
                            if let subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            if let codeBadge, !codeBadge.isEmpty {
                                Text(codeBadge)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                        }
                    }
                }

                Spacer(minLength: 8)

                trailing()

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(UIStyle.subtleFill, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Đóng (ESC)")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)

            Divider()
        }
        .background(theme.surfaceBg.opacity(0.75))
    }
}

extension MacModalHeader where Trailing == EmptyView {
    init(
        title: String,
        subtitle: String? = nil,
        codeBadge: String? = nil,
        onClose: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.init(title: title, subtitle: subtitle, codeBadge: codeBadge, onClose: onClose, leading: leading, trailing: { EmptyView() })
    }
}

struct MacModalFooter<Leading: View>: View {
    let cancelTitle: String
    let primaryTitle: String
    let primaryDisabled: Bool
    var primaryTint: Color? = nil
    let onCancel: () -> Void
    let onPrimary: () -> Void
    @ViewBuilder let leading: () -> Leading
    @Environment(\.appTheme) private var theme

    init(
        cancelTitle: String = "Hủy",
        primaryTitle: String,
        primaryDisabled: Bool = false,
        primaryTint: Color? = nil,
        onCancel: @escaping () -> Void,
        onPrimary: @escaping () -> Void,
        @ViewBuilder leading: @escaping () -> Leading
    ) {
        self.cancelTitle = cancelTitle
        self.primaryTitle = primaryTitle
        self.primaryDisabled = primaryDisabled
        self.primaryTint = primaryTint
        self.onCancel = onCancel
        self.onPrimary = onPrimary
        self.leading = leading
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 10) {
                leading()
                Spacer()
                Button(cancelTitle, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button(primaryTitle, action: onPrimary)
                    .buttonStyle(.borderedProminent)
                    .tint(primaryTint)
                    .disabled(primaryDisabled)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .background(theme.surfaceBg.opacity(0.6))
    }
}

extension MacModalFooter where Leading == EmptyView {
    init(
        cancelTitle: String = "Hủy",
        primaryTitle: String,
        primaryDisabled: Bool = false,
        primaryTint: Color? = nil,
        onCancel: @escaping () -> Void,
        onPrimary: @escaping () -> Void
    ) {
        self.init(
            cancelTitle: cancelTitle,
            primaryTitle: primaryTitle,
            primaryDisabled: primaryDisabled,
            primaryTint: primaryTint,
            onCancel: onCancel,
            onPrimary: onPrimary,
            leading: { EmptyView() }
        )
    }
}
