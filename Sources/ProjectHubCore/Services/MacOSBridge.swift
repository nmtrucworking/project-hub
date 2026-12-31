import AppKit
import Foundation
import UniformTypeIdentifiers

public struct InstalledAppInfo: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public let name: String
    public let path: String
    public let category: String

    public init(name: String, path: String, category: String) {
        self.name = name
        self.path = path
        self.category = category
    }
}

public struct ResolvedShortcut: Sendable {
    public let url: URL
    public let isStale: Bool
    public let exists: Bool
    public let isDirectory: Bool
    public let refreshedBookmark: Data?
}

public enum MacOSBridgeError: LocalizedError, Sendable {
    case fileNotFound(String)
    case invalidURL(String)
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "Không tìm thấy tệp hoặc thư mục tại: \(path)"
        case .invalidURL(let url):
            return "Đường dẫn không hợp lệ: \(url)"
        case .launchFailed(let msg):
            return "Không thể khởi chạy: \(msg)"
        }
    }
}

public enum MacOSBridge {
    // MARK: - Finder Bookmarks & Resolution

    public static func createBookmark(for url: URL) -> Data? {
        try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    public static func resolveShortcut(_ shortcut: FinderShortcut) -> ResolvedShortcut {
        var resolvedURL = URL(fileURLWithPath: shortcut.path)
        var isStale = false
        var refreshedBookmark: Data?

        if let data = shortcut.bookmarkData {
            if let bookmarkedURL = try? URL(
                resolvingBookmarkData: data,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                resolvedURL = bookmarkedURL
                if isStale {
                    refreshedBookmark = createBookmark(for: bookmarkedURL)
                }
            }
        }

        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: resolvedURL.path, isDirectory: &isDir)
        return ResolvedShortcut(
            url: resolvedURL,
            isStale: isStale,
            exists: exists,
            isDirectory: isDir.boolValue,
            refreshedBookmark: refreshedBookmark
        )
    }

    public static func detectShortcutKind(for url: URL) -> ShortcutKind {
        let lowerPath = url.path.lowercased()
        if lowerPath.contains("onedrive") {
            return .oneDriveLocal
        }
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        return isDir.boolValue ? .folder : .file
    }

    // MARK: - Opening Files, Finder, Terminal

    @MainActor
    public static func openShortcut(_ shortcut: FinderShortcut) throws {
        let resolved = resolveShortcut(shortcut)
        guard resolved.exists else {
            throw MacOSBridgeError.fileNotFound(resolved.url.path)
        }
        if let appPath = shortcut.openWithAppPath, !appPath.isEmpty,
           FileManager.default.fileExists(atPath: appPath) {
            let appURL = URL(fileURLWithPath: appPath)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.open([resolved.url], withApplicationAt: appURL, configuration: config)
        } else {
            NSWorkspace.shared.open(resolved.url)
        }
    }

    @MainActor
    public static func revealInFinder(path: String) throws {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            throw MacOSBridgeError.fileNotFound(path)
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @MainActor
    public static func revealShortcutInFinder(_ shortcut: FinderShortcut) throws {
        let resolved = resolveShortcut(shortcut)
        guard resolved.exists else {
            throw MacOSBridgeError.fileNotFound(resolved.url.path)
        }
        NSWorkspace.shared.activateFileViewerSelecting([resolved.url])
    }

    @MainActor
    public static func openTerminal(at path: String) throws {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else {
            throw MacOSBridgeError.fileNotFound(path)
        }
        let targetDir = isDir.boolValue ? URL(fileURLWithPath: path) : URL(fileURLWithPath: path).deletingLastPathComponent()
        let terminalURL = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([targetDir], withApplicationAt: terminalURL, configuration: config)
    }

    @MainActor
    public static func openURLString(_ rawURL: String) throws {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: normalized) else {
            throw MacOSBridgeError.invalidURL(rawURL)
        }
        NSWorkspace.shared.open(url)
    }

    @MainActor
    public static func copyToClipboard(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }

    // MARK: - App Launcher Execution

    @MainActor
    public static func launch(_ launcher: AppLauncher) throws {
        switch launcher.kind {
        case .macApp:
            let appURL = URL(fileURLWithPath: launcher.appPath)
            guard FileManager.default.fileExists(atPath: appURL.path) else {
                throw MacOSBridgeError.fileNotFound(appURL.path)
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            if !launcher.arguments.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                config.arguments = launcher.arguments
                    .split(separator: " ")
                    .map(String.init)
            }
            if let target = launcher.targetPath, !target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let targetURL = URL(fileURLWithPath: target)
                NSWorkspace.shared.open([targetURL], withApplicationAt: appURL, configuration: config)
            } else {
                NSWorkspace.shared.openApplication(at: appURL, configuration: config)
            }

        case .webURL:
            let target = !launcher.appPath.isEmpty ? launcher.appPath : (launcher.targetPath ?? "")
            try openURLString(target)

        case .shellCommand:
            let command = !launcher.arguments.isEmpty ? launcher.arguments : launcher.appPath
            guard !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw MacOSBridgeError.launchFailed("Lệnh trống")
            }
            try runInTerminal(command: command, workingDirectory: launcher.targetPath)
        }
    }

    @MainActor
    public static func runInTerminal(command: String, workingDirectory: String? = nil) throws {
        let fullCmd: String
        if let dir = workingDirectory, !dir.isEmpty {
            let escapedDir = dir.replacingOccurrences(of: "'", with: "'\\''")
            fullCmd = "cd '\(escapedDir)' && \(command)"
        } else {
            fullCmd = command
        }
        let escapedForAppleScript = fullCmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\(escapedForAppleScript)"
        end tell
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        do {
            try process.run()
        } catch {
            throw MacOSBridgeError.launchFailed(error.localizedDescription)
        }
    }

    @MainActor
    public static func launchProjectWorkspace(
        launchers: [AppLauncher],
        shortcuts: [FinderShortcut],
        onlyAutoLaunch: Bool = true
    ) -> (launchedCount: Int, errors: [String]) {
        var count = 0
        var errors: [String] = []

        for launcher in launchers where (!onlyAutoLaunch || launcher.autoLaunch) {
            do {
                try launch(launcher)
                count += 1
            } catch {
                errors.append("\(launcher.label): \(error.localizedDescription)")
            }
        }

        for shortcut in shortcuts where (!onlyAutoLaunch || shortcut.autoLaunch) {
            do {
                try openShortcut(shortcut)
                count += 1
            } catch {
                errors.append("\(shortcut.label): \(error.localizedDescription)")
            }
        }

        return (count, errors)
    }

    /// Returns regular GUI apps currently open on this Mac (excluding ProjectHub & Finder) for 1-click pinning.
    @MainActor
    public static func runningRegularApplications() -> [InstalledAppInfo] {
        let selfBundle = Bundle.main.bundleURL.standardizedFileURL.path
        var seen = Set<String>()
        var results: [InstalledAppInfo] = []
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let url = app.bundleURL else { continue }
            let path = url.standardizedFileURL.path
            if path == selfBundle || path.hasSuffix("/Finder.app") || seen.contains(path) {
                continue
            }
            seen.insert(path)
            let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
            results.append(InstalledAppInfo(name: name, path: path, category: "Đang mở"))
        }
        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @MainActor
    public static func clipboardFileURLs() -> [URL] {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            return urls
        }
        return []
    }

    @MainActor
    public static func clipboardString() -> String? {
        NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Discovery: Installed Apps & Local OneDrive

    public static func discoverInstalledApplications() -> [InstalledAppInfo] {
        let fm = FileManager.default
        let roots: [(URL, String)] = [
            (URL(fileURLWithPath: "/Applications"), "Ứng dụng"),
            (fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications"), "Cá nhân"),
            (URL(fileURLWithPath: "/System/Applications"), "Hệ thống macOS"),
            (URL(fileURLWithPath: "/System/Applications/Utilities"), "Tiện ích")
        ]

        var seen = Set<String>()
        var results: [InstalledAppInfo] = []

        for (dir, category) in roots {
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
                continue
            }
            for item in items where item.pathExtension.lowercased() == "app" {
                let path = item.path
                guard !seen.contains(path) else { continue }
                seen.insert(path)
                let name = item.deletingPathExtension().lastPathComponent
                results.append(InstalledAppInfo(name: name, path: path, category: category))
            }
        }

        return results.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func discoverLocalOneDriveRoots() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var roots: [URL] = []

        let cloudStorage = home.appendingPathComponent("Library/CloudStorage")
        if let items = try? fm.contentsOfDirectory(at: cloudStorage, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for item in items where item.lastPathComponent.lowercased().contains("onedrive") {
                roots.append(item)
            }
        }

        if let homeItems = try? fm.contentsOfDirectory(at: home, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for item in homeItems where item.lastPathComponent.lowercased().hasPrefix("onedrive") {
                if !roots.contains(where: { $0.path == item.path }) {
                    roots.append(item)
                }
            }
        }

        return roots.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public static func defaultOneDriveBackupDirectory(customFolder: String? = nil) -> URL? {
        if let custom = customFolder?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        guard let root = discoverLocalOneDriveRoots().first else { return nil }
        return root.appendingPathComponent("ProjectHub-Backups", isDirectory: true)
    }

    public static func createSubfolder(named rawName: String, in parentDir: URL) throws -> URL {
        let cleaned = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        guard !cleaned.isEmpty else {
            throw MacOSBridgeError.launchFailed("Tên thư mục không hợp lệ")
        }
        let target = parentDir.appendingPathComponent(cleaned, isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        return target
    }

    // MARK: - Native Icons & Panels

    @MainActor
    public static func icon(forPath path: String) -> NSImage {
        NSWorkspace.shared.icon(forFile: path)
    }

    @MainActor
    public static func pickFilesOrFolders(
        allowFiles: Bool = true,
        allowDirectories: Bool = true,
        allowsMultiple: Bool = true,
        initialDirectory: URL? = nil,
        prompt: String = "Chọn gắn Shortlink"
    ) -> [URL] {
        let panel = NSOpenPanel()
        panel.canChooseFiles = allowFiles
        panel.canChooseDirectories = allowDirectories
        panel.allowsMultipleSelection = allowsMultiple
        panel.resolvesAliases = true
        panel.prompt = prompt
        panel.directoryURL = initialDirectory
        return panel.runModal() == .OK ? panel.urls : []
    }

    @MainActor
    public static func pickApplication() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Chọn ứng dụng"
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    public static func pickSaveURL(defaultName: String, contentType: UTType, initialDirectory: URL? = nil) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        panel.allowedContentTypes = [contentType]
        panel.canCreateDirectories = true
        panel.directoryURL = initialDirectory
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    public static func pickSQLiteFileForRestore(initialDirectory: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Khôi phục bản sao lưu"
        panel.directoryURL = initialDirectory ?? defaultOneDriveBackupDirectory()
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    public static func pickJSONFileForImport() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.prompt = "Nhập JSON Snapshot"
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    public static func pickBackupDirectory(initialDirectory: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Chọn thư mục sao lưu"
        panel.directoryURL = initialDirectory ?? discoverLocalOneDriveRoots().first
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - User Avatar Image Selection & Processing

    @MainActor
    public static func pickAvatarImage(prompt: String = "Chọn ảnh đại diện") -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        panel.prompt = prompt
        panel.directoryURL = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        return panel.runModal() == .OK ? panel.url : nil
    }

    @MainActor
    public static func avatarImageFromPasteboard() -> NSImage? {
        let pb = NSPasteboard.general
        if let objects = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let first = objects.first {
            return first
        }
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let firstURL = urls.first,
           let img = NSImage(contentsOf: firstURL) {
            return img
        }
        return nil
    }

    /// Center-crops any image to a square and downscales cleanly to at most `maxDimension` px for crisp, lightweight SQLite storage.
    public static func processAvatarImage(from url: URL, maxDimension: CGFloat = 256) -> Data? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        return processAvatarImage(nsImage: image, maxDimension: maxDimension)
    }

    public static func processAvatarImage(from data: Data, maxDimension: CGFloat = 256) -> Data? {
        guard let image = NSImage(data: data) else { return nil }
        return processAvatarImage(nsImage: image, maxDimension: maxDimension)
    }

    public static func processAvatarImage(nsImage: NSImage, maxDimension: CGFloat = 256) -> Data? {
        var proposedRect = NSRect(origin: .zero, size: nsImage.size)
        guard let cgImage = nsImage.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return nil
        }

        let srcW = CGFloat(cgImage.width)
        let srcH = CGFloat(cgImage.height)
        guard srcW > 0, srcH > 0 else { return nil }

        let side = min(srcW, srcH)
        let cropRect = CGRect(
            x: floor((srcW - side) / 2.0),
            y: floor((srcH - side) / 2.0),
            width: floor(side),
            height: floor(side)
        )
        guard let cropped = cgImage.cropping(to: cropRect) else { return nil }

        let targetPx = Int(min(maxDimension, max(64, side)).rounded())
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetPx,
            pixelsHigh: targetPx,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = NSSize(width: targetPx, height: targetPx)

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return nil
        }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        let drawRect = NSRect(x: 0, y: 0, width: targetPx, height: targetPx)
        NSImage(cgImage: cropped, size: drawRect.size).draw(
            in: drawRect,
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        // Preserve transparency for PNG logos/stickers if reasonably small; otherwise compact high-quality JPEG.
        let hasAlpha: Bool
        switch cropped.alphaInfo {
        case .premultipliedFirst, .premultipliedLast, .first, .last:
            hasAlpha = true
        default:
            hasAlpha = false
        }

        if hasAlpha, let png = rep.representation(using: .png, properties: [:]), png.count <= 180_000 {
            return png
        }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.86])
            ?? rep.representation(using: .png, properties: [:])
    }

    /// Aspect-fits any brand logo into a square canvas (preserving wide/tall logos without clipping edges or text).
    public static func processLogoImage(from url: URL, maxDimension: CGFloat = 256) -> Data? {
        guard let image = NSImage(contentsOf: url) else { return nil }
        return processLogoImage(nsImage: image, maxDimension: maxDimension)
    }

    public static func processLogoImage(from data: Data, maxDimension: CGFloat = 256) -> Data? {
        guard let image = NSImage(data: data) else { return nil }
        return processLogoImage(nsImage: image, maxDimension: maxDimension)
    }

    public static func processLogoImage(nsImage: NSImage, maxDimension: CGFloat = 256) -> Data? {
        var proposedRect = NSRect(origin: .zero, size: nsImage.size)
        guard let cgImage = nsImage.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else {
            return nil
        }

        let srcW = CGFloat(cgImage.width)
        let srcH = CGFloat(cgImage.height)
        guard srcW > 0, srcH > 0 else { return nil }

        // If already nearly square (within 5%), fill cleanly; otherwise aspect-fit onto a transparent square canvas.
        let longest = max(srcW, srcH)
        let targetPx = Int(min(maxDimension, max(64, longest)).rounded())
        let scale = CGFloat(targetPx) / longest
        let drawW = (srcW * scale).rounded()
        let drawH = (srcH * scale).rounded()
        let drawX = floor((CGFloat(targetPx) - drawW) / 2.0)
        let drawY = floor((CGFloat(targetPx) - drawH) / 2.0)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: targetPx,
            pixelsHigh: targetPx,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = NSSize(width: targetPx, height: targetPx)

        NSGraphicsContext.saveGraphicsState()
        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return nil
        }
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        NSColor.clear.setFill()
        NSRect(x: 0, y: 0, width: targetPx, height: targetPx).fill()

        let drawRect = NSRect(x: drawX, y: drawY, width: drawW, height: drawH)
        NSImage(cgImage: cgImage, size: NSSize(width: srcW, height: srcH)).draw(
            in: drawRect,
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        let isSquareOpaque: Bool
        switch cgImage.alphaInfo {
        case .premultipliedFirst, .premultipliedLast, .first, .last:
            isSquareOpaque = false
        default:
            isSquareOpaque = abs(srcW - srcH) / longest < 0.02
        }

        if !isSquareOpaque, let png = rep.representation(using: .png, properties: [:]), png.count <= 220_000 {
            return png
        }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])
            ?? rep.representation(using: .png, properties: [:])
    }
}
