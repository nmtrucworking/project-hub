import AppKit
import Foundation
import UserNotifications

// MARK: - Semantic Version

public struct SemanticVersion: Comparable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
    }

    public init?(parsing raw: String) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        // Strip build metadata (+...)
        if let plusIdx = cleaned.firstIndex(of: "+") {
            cleaned = String(cleaned[..<plusIdx])
        }
        // Split optional prerelease (-beta.1)
        var pre: String? = nil
        if let dashIdx = cleaned.firstIndex(of: "-") {
            pre = String(cleaned[cleaned.index(after: dashIdx)...])
            cleaned = String(cleaned[..<dashIdx])
        }

        let parts = cleaned.split(separator: ".").compactMap { Int($0) }
        guard !parts.isEmpty else { return nil }
        self.major = parts[0]
        self.minor = parts.count > 1 ? parts[1] : 0
        self.patch = parts.count > 2 ? parts[2] : 0
        self.prerelease = pre?.isEmpty == false ? pre : nil
    }

    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        if let prerelease { return "\(base)-\(prerelease)" }
        return base
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil): return false
        case (_?, nil): return true   // 1.2.0-beta < 1.2.0
        case (nil, _?): return false  // 1.2.0 > 1.2.0-beta
        case (let l?, let r?): return l.localizedStandardCompare(r) == .orderedAscending
        }
    }
}

// MARK: - Update Models

public enum UpdateSource: String, Sendable, Hashable {
    case localBundle
    case gitHubRelease

    public var displayName: String {
        switch self {
        case .localBundle: return "Bản build mới trên máy"
        case .gitHubRelease: return "GitHub Releases"
        }
    }
}

public struct AppUpdateInfo: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let source: UpdateSource
    public let currentVersion: String
    public let latestVersion: String
    public let buildNumber: String?
    public let title: String
    public let releaseNotes: String
    public let releaseURL: URL?
    public let downloadURL: URL?
    public let localBundleURL: URL?
    public let publishedAt: Date?
    public let detectedAt: Date

    public init(
        id: String,
        source: UpdateSource,
        currentVersion: String,
        latestVersion: String,
        buildNumber: String? = nil,
        title: String,
        releaseNotes: String,
        releaseURL: URL? = nil,
        downloadURL: URL? = nil,
        localBundleURL: URL? = nil,
        publishedAt: Date? = nil,
        detectedAt: Date = Date()
    ) {
        self.id = id
        self.source = source
        self.currentVersion = currentVersion
        self.latestVersion = latestVersion
        self.buildNumber = buildNumber
        self.title = title
        self.releaseNotes = releaseNotes
        self.releaseURL = releaseURL
        self.downloadURL = downloadURL
        self.localBundleURL = localBundleURL
        self.publishedAt = publishedAt
        self.detectedAt = detectedAt
    }
}

public struct LocalBundleSnapshot: Equatable, Sendable {
    public let bundleURL: URL
    public let version: String
    public let buildNumber: String
    public let binaryModDate: Date?
    public let binaryInode: UInt64?

    public init(
        bundleURL: URL,
        version: String,
        buildNumber: String,
        binaryModDate: Date?,
        binaryInode: UInt64?
    ) {
        self.bundleURL = bundleURL
        self.version = version
        self.buildNumber = buildNumber
        self.binaryModDate = binaryModDate
        self.binaryInode = binaryInode
    }

    public var fingerprint: String {
        let ts = binaryModDate.map { String(Int($0.timeIntervalSince1970)) } ?? "0"
        let ino = binaryInode.map(String.init) ?? "0"
        return "\(version)-\(buildNumber)-\(ts)-\(ino)"
    }
}

public enum UpdateCheckError: LocalizedError, Sendable {
    case invalidRepository(String)
    case httpError(Int, String)

    public var errorDescription: String? {
        switch self {
        case .invalidRepository(let repo):
            return "Định dạng GitHub repository không hợp lệ (\(repo)). Dùng dạng owner/repo."
        case .httpError(let code, let detail):
            if code == 401 || code == 403 {
                return "Không có quyền truy cập GitHub Releases (HTTP \(code)). Nếu repo Private, hãy nhập GitHub Token trong mục Tích hợp."
            }
            return "Lỗi kiểm tra cập nhật GitHub (HTTP \(code)): \(detail)"
        }
    }
}

// MARK: - Update Service (Local Bundle Watcher + GitHub Releases API + macOS Notifications + 1-Click Relaunch)

public enum UpdateService {
    public static let fallbackVersion = "1.2.0"
    public static let fallbackBuild = "2"

    public static var isRunningInsideAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    public static func currentAppVersion() -> String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? fallbackVersion
    }

    public static func currentAppBuild() -> String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? fallbackBuild
    }

    /// Reads Info.plist and main executable metadata directly from disk (bypasses in-memory Bundle cache).
    public static func readBundleSnapshot(at bundleURL: URL) -> LocalBundleSnapshot? {
        let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let plistData = try? Data(contentsOf: infoURL),
              let plistObj = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
              let dict = plistObj as? [String: Any] else {
            return nil
        }

        let version = (dict["CFBundleShortVersionString"] as? String) ?? fallbackVersion
        let build = (dict["CFBundleVersion"] as? String) ?? fallbackBuild
        let execName = (dict["CFBundleExecutable"] as? String) ?? "ProjectHub"
        let execURL = bundleURL.appendingPathComponent("Contents/MacOS/\(execName)")

        guard FileManager.default.isExecutableFile(atPath: execURL.path) else {
            return nil
        }

        let attrs = try? FileManager.default.attributesOfItem(atPath: execURL.path)
        let modDate = attrs?[.modificationDate] as? Date
        let inode = (attrs?[.systemFileNumber] as? NSNumber)?.uint64Value

        return LocalBundleSnapshot(
            bundleURL: bundleURL,
            version: version,
            buildNumber: build,
            binaryModDate: modDate,
            binaryInode: inode
        )
    }

    public static func captureLaunchSnapshot() -> LocalBundleSnapshot? {
        guard isRunningInsideAppBundle else { return nil }
        return readBundleSnapshot(at: Bundle.main.bundleURL)
    }

    /// Compares a previously captured launch snapshot against what is currently on disk in the `.app` bundle.
    public static func detectLocalBundleUpdate(
        launched: LocalBundleSnapshot,
        bundleURL: URL? = nil
    ) -> AppUpdateInfo? {
        let targetURL = bundleURL ?? launched.bundleURL
        guard let onDisk = readBundleSnapshot(at: targetURL) else {
            return nil
        }

        // Wait until the rebuilt binary is at least 1 second old so we don't trigger mid-copy/codesign
        if let mod = onDisk.binaryModDate, Date().timeIntervalSince(mod) < 1.0 {
            return nil
        }

        let launchedSem = SemanticVersion(parsing: launched.version)
        let diskSem = SemanticVersion(parsing: onDisk.version)
        let isNewerSemVer = (launchedSem != nil && diskSem != nil) ? (diskSem! > launchedSem!) : (onDisk.version != launched.version)

        let launchedBuildInt = Int(launched.buildNumber) ?? 0
        let diskBuildInt = Int(onDisk.buildNumber) ?? 0
        let isNewerBuild = diskBuildInt > launchedBuildInt

        let isRebuiltBinary: Bool = {
            if let oldDate = launched.binaryModDate, let newDate = onDisk.binaryModDate,
               newDate.timeIntervalSince(oldDate) > 2.0 {
                return true
            }
            if let oldIno = launched.binaryInode, let newIno = onDisk.binaryInode, oldIno != newIno {
                return true
            }
            return false
        }()

        guard isNewerSemVer || isNewerBuild || isRebuiltBinary else {
            return nil
        }

        let notes: String
        if isNewerSemVer {
            notes = """
            ## Đã sẵn sàng bản cập nhật cục bộ v\(onDisk.version)
            - Phiên bản đang chạy trong RAM: **v\(launched.version) (Build \(launched.buildNumber))**
            - Phiên bản mới phát hiện trên ổ đĩa: **v\(onDisk.version) (Build \(onDisk.buildNumber))**
            - Đường dẫn ứng dụng: `\(targetURL.path)`

            Bấm **Khởi động lại ngay** để đóng bản cũ an toàn (giữ nguyên dữ liệu SQLite) và mở phiên bản mới.
            """
        } else {
            notes = """
            ## Phát hiện bản build mới của ProjectHub (v\(onDisk.version))
            - Tệp ứng dụng tại `\(targetURL.path)` vừa được cập nhật mới hơn phiên bản đang mở.
            - Bấm **Khởi động lại ngay** để tải bản mới nhất vào bộ nhớ.
            """
        }

        return AppUpdateInfo(
            id: "local-\(onDisk.fingerprint)",
            source: .localBundle,
            currentVersion: launched.version,
            latestVersion: onDisk.version,
            buildNumber: onDisk.buildNumber,
            title: isNewerSemVer
                ? "ProjectHub v\(onDisk.version) đã sẵn sàng trên máy"
                : "Bản build mới của ProjectHub đã sẵn sàng",
            releaseNotes: notes,
            releaseURL: nil,
            downloadURL: nil,
            localBundleURL: targetURL,
            publishedAt: onDisk.binaryModDate
        )
    }

    // MARK: - GitHub Releases Check

    public static func checkGitHubRelease(
        repo: String,
        currentVersion: String,
        token: String = ""
    ) async throws -> AppUpdateInfo? {
        let trimmedRepo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmedRepo.split(separator: "/")
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw UpdateCheckError.invalidRepository(trimmedRepo)
        }

        guard let url = URL(string: "https://api.github.com/repos/\(trimmedRepo)/releases/latest") else {
            throw UpdateCheckError.invalidRepository(trimmedRepo)
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.setValue("ProjectHub-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedToken.isEmpty {
            req.setValue("Bearer \(trimmedToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 404 {
                // Repo has no published releases yet (or private repo without token)
                return nil
            }
            guard (200...299).contains(http.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw UpdateCheckError.httpError(http.statusCode, body)
            }
        }

        return try parseGitHubRelease(data: data, currentVersion: currentVersion)
    }

    private struct GitHubReleaseAssetDTO: Decodable {
        let name: String
        let browser_download_url: String
    }

    private struct GitHubReleaseDTO: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String?
        let draft: Bool?
        let prerelease: Bool?
        let published_at: String?
        let assets: [GitHubReleaseAssetDTO]?
    }

    public static func parseGitHubRelease(data: Data, currentVersion: String) throws -> AppUpdateInfo? {
        let dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        if dto.draft == true || dto.prerelease == true {
            return nil
        }

        guard let remoteSem = SemanticVersion(parsing: dto.tag_name),
              let localSem = SemanticVersion(parsing: currentVersion) else {
            return nil
        }

        guard remoteSem > localSem else {
            return nil
        }

        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso = ISO8601DateFormatter()
        let pubDate = dto.published_at.flatMap { isoFrac.date(from: $0) ?? iso.date(from: $0) }

        let preferredExtensions = [".dmg", ".zip", ".pkg"]
        let matchedAsset = (dto.assets ?? []).first { asset in
            let lower = asset.name.lowercased()
            return preferredExtensions.contains { lower.hasSuffix($0) }
        }
        let downloadURL = matchedAsset.flatMap { URL(string: $0.browser_download_url) }
            ?? dto.html_url.flatMap { URL(string: $0) }

        let cleanNotes = (dto.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return AppUpdateInfo(
            id: "github-\(remoteSem.description)",
            source: .gitHubRelease,
            currentVersion: localSem.description,
            latestVersion: remoteSem.description,
            buildNumber: nil,
            title: (dto.name?.isEmpty == false ? dto.name! : "ProjectHub v\(remoteSem.description)"),
            releaseNotes: cleanNotes.isEmpty ? "Phiên bản **v\(remoteSem.description)** đã được phát hành trên GitHub." : cleanNotes,
            releaseURL: dto.html_url.flatMap { URL(string: $0) },
            downloadURL: downloadURL,
            localBundleURL: nil,
            publishedAt: pubDate
        )
    }

    // MARK: - 1-Click Safe macOS Relaunch

    @MainActor
    public static func relaunchApplication(bundleURL: URL? = nil) {
        let target = bundleURL ?? Bundle.main.bundleURL
        guard target.pathExtension == "app" else { return }

        let escapedPath = target.path.replacingOccurrences(of: "'", with: "'\\''")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "sleep 0.6 && open -n '\(escapedPath)'"]
        try? proc.run()

        NSApplication.shared.terminate(nil)
    }

    // MARK: - Native macOS Notification Center (Safe-Guarded for .app Bundles Only)

    public static func requestNotificationPermissionIfBundled() {
        guard isRunningInsideAppBundle else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    public static func postUpdateNotification(for update: AppUpdateInfo) {
        guard isRunningInsideAppBundle else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = update.source == .localBundle
                ? "ProjectHub đã có bản cập nhật mới!"
                : "ProjectHub v\(update.latestVersion) đã phát hành!"
            content.subtitle = update.title
            content.body = update.source == .localBundle
                ? "Mở ProjectHub và bấm \"Khởi động lại ngay\" để áp dụng bản mới."
                : "Phiên bản mới hơn bản hiện tại (v\(update.currentVersion)). Mở ProjectHub để xem chi tiết & tải về."
            content.sound = .default

            let req = UNNotificationRequest(
                identifier: "projecthub.update.\(update.id)",
                content: content,
                trigger: nil
            )
            center.add(req)
        }
    }
}
