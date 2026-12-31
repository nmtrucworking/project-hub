import AppKit
import Foundation
import Observation
import ProjectHubCore

public struct CachedShortcutInfo: Sendable, Equatable {
    public let resolvedPath: String
    public let exists: Bool
    public let isDirectory: Bool
    public let metaBadge: String?
    public let isStale: Bool

    public static func placeholder(for shortcut: FinderShortcut) -> CachedShortcutInfo {
        CachedShortcutInfo(
            resolvedPath: shortcut.path,
            exists: true,
            isDirectory: shortcut.kind != .file,
            metaBadge: nil,
            isStale: false
        )
    }
}

/// Zero-jank RAM cache for macOS NSWorkspace icons and off-main-thread Finder metadata.
@MainActor
@Observable
public final class SystemCache {
    public private(set) var shortcutMeta: [UUID: CachedShortcutInfo] = [:]
    public private(set) var recentBackups: [BackupFileInfo] = []

    public var recentOneDriveBackups: [URL] {
        recentBackups.map(\.url)
    }

    @ObservationIgnored
    private var resolveTask: Task<Void, Never>?

    @ObservationIgnored
    private var backupScanTask: Task<Void, Never>?

    public init() {}

    /// O(1) cached NSWorkspace icon lookup — shared with `SharedIconCache`.
    public func icon(forPath path: String) -> NSImage {
        SharedIconCache.shared.icon(forPath: path)
    }

    public func info(for shortcut: FinderShortcut) -> CachedShortcutInfo {
        shortcutMeta[shortcut.id] ?? .placeholder(for: shortcut)
    }

    /// Resolves a single Finder shortcut off the main thread without re-scanning every shortcut in the database.
    public func prefetchShortcut(_ shortcut: FinderShortcut) {
        Task.detached(priority: .utility) {
            let info = Self.computeShortcutInfo(for: shortcut)
            SharedIconCache.shared.prefetch(paths: [info.resolvedPath])
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.shortcutMeta[shortcut.id] = info
            }
        }
    }

    /// Resolves Finder bookmarks & directory/file sizes off the main thread.
    public func prefetchShortcuts(_ shortcuts: [FinderShortcut]) {
        resolveTask?.cancel()
        let snapshot = shortcuts
        resolveTask = Task.detached(priority: .utility) {
            var computed: [UUID: CachedShortcutInfo] = [:]
            computed.reserveCapacity(snapshot.count)
            var iconPaths: [String] = []
            iconPaths.reserveCapacity(snapshot.count)

            for sc in snapshot {
                if Task.isCancelled { return }
                let info = Self.computeShortcutInfo(for: sc)
                computed[sc.id] = info
                iconPaths.append(info.resolvedPath)
            }

            SharedIconCache.shared.prefetch(paths: iconPaths)
            let finalMap = computed
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.shortcutMeta = finalMap
            }
        }
    }

    private nonisolated static func computeShortcutInfo(for sc: FinderShortcut) -> CachedShortcutInfo {
        let fm = FileManager.default
        let resolved = MacOSBridge.resolveShortcut(sc)
        var badge: String? = nil
        if resolved.exists {
            if resolved.isDirectory {
                if let items = try? fm.contentsOfDirectory(atPath: resolved.url.path) {
                    let visible = items.filter { !$0.hasPrefix(".") }.count
                    badge = "\(visible) mục"
                }
            } else if let attrs = try? fm.attributesOfItem(atPath: resolved.url.path),
                      let size = attrs[.size] as? Int64 {
                badge = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            }
        }
        return CachedShortcutInfo(
            resolvedPath: resolved.url.path,
            exists: resolved.exists,
            isDirectory: resolved.isDirectory,
            metaBadge: badge,
            isStale: resolved.isStale
        )
    }

    public func refreshRecentOneDriveBackups(customFolder: String? = nil) {
        backupScanTask?.cancel()
        backupScanTask = Task.detached(priority: .utility) {
            guard let dir = MacOSBridge.defaultOneDriveBackupDirectory(customFolder: customFolder),
                  let items = try? FileManager.default.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                  ) else {
                await MainActor.run { [weak self] in self?.recentBackups = [] }
                return
            }
            let infos: [BackupFileInfo] = items
                .filter { $0.pathExtension == "sqlite" }
                .map { url in
                    let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                    return BackupFileInfo(
                        url: url,
                        fileName: url.lastPathComponent,
                        sizeBytes: Int64(values?.fileSize ?? 0),
                        modifiedAt: values?.contentModificationDate
                    )
                }
                .sorted { lhs, rhs in
                    let d1 = lhs.modifiedAt ?? .distantPast
                    let d2 = rhs.modifiedAt ?? .distantPast
                    if d1 != d2 { return d1 > d2 }
                    return lhs.fileName > rhs.fileName
                }
            await MainActor.run { [weak self] in
                self?.recentBackups = infos
            }
        }
    }
}
