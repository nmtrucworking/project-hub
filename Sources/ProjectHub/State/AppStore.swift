import AppKit
import Foundation
import Observation
import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

public enum SidebarSection: Hashable, Sendable {
    case dashboard
    case allTasks
    case calendar
    case reports
    case integrations
    case profile
    case project(UUID)
}

public struct ToastBanner: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let message: String
    public let isError: Bool
    public let actionTitle: String?

    public init(message: String, isError: Bool = false, actionTitle: String? = nil) {
        self.message = message
        self.isError = isError
        self.actionTitle = actionTitle
    }
}

@MainActor
@Observable
public final class AppStore {
    public let database: SQLiteDatabase
    public let oneDriveService: OneDriveService
    public let googleService: GoogleService
    public let systemCache: SystemCache

    public var projects: [Project] = []
    public var tasks: [TaskItem] = []
    public var subtasks: [TaskSubtask] = []
    public var milestones: [Milestone] = []
    public var shortcuts: [FinderShortcut] = []
    public var launchers: [AppLauncher] = []
    public var cloudLinks: [CloudLink] = []
    public var calendarEvents: [CalendarEventRecord] = []
    public var activityLogs: [ActivityLog] = []
    public var oauthSettings: OAuthSettings = OAuthSettings()
    public var userProfile: UserProfile = UserProfile.systemDefault()
    public private(set) var avatarNSImage: NSImage? = nil

    /// Precomputed O(1) lookup indices, per-project buckets & counters so views never do O(N*M) scans during scrolling/hover.
    public private(set) var projectsById: [UUID: Project] = [:]
    public private(set) var tasksById: [UUID: TaskItem] = [:]
    public private(set) var tasksByProject: [UUID: [TaskItem]] = [:]
    public private(set) var milestonesByProject: [UUID: [Milestone]] = [:]
    public private(set) var shortcutsByProject: [UUID: [FinderShortcut]] = [:]
    public private(set) var launchersByProject: [UUID: [AppLauncher]] = [:]
    public private(set) var cloudLinksByProject: [UUID: [CloudLink]] = [:]
    public private(set) var eventsByProject: [UUID: [CalendarEventRecord]] = [:]
    public private(set) var metricsByProject: [UUID: ProjectMetrics] = [:]
    public private(set) var allProjectMetrics: [ProjectMetrics] = []
    public private(set) var subtasksByTask: [UUID: [TaskSubtask]] = [:]
    public private(set) var openTasksCount: Int = 0
    public private(set) var overdueTasksCount: Int = 0
    public private(set) var completedTasksCount: Int = 0
    public private(set) var activeProjectsCount: Int = 0
    public private(set) var upcomingEventsCount: Int = 0
    public private(set) var dataRevision: Int = 0

    public var selectedSection: SidebarSection? = .dashboard
    public var isCommandPalettePresented: Bool = false
    public var isNewProjectSheetPresented: Bool = false
    public var isQuickTaskSheetPresented: Bool = false
    public var projectPendingDeletion: Project?
    public var activeTimer: ActiveTaskTimer?
    public var toast: ToastBanner?

    // Update Notification State
    public let currentAppVersion: String
    public let currentAppBuild: String
    public var availableUpdate: AppUpdateInfo?
    public var isUpdateBannerDismissed: Bool = false
    public var isUpdateSheetPresented: Bool = false
    public var isCheckingUpdates: Bool = false
    public var lastUpdateCheckSummary: String?

    public var installedApps: [InstalledAppInfo] = []
    public var localOneDriveRoots: [URL] = []

    public var oneDriveToken: OAuthTokenBundle?
    public var googleToken: OAuthTokenBundle?
    public var isSyncingCloud: Bool = false
    public var oneDriveRemoteItems: [RemoteFileItem] = []
    public var googleDriveRemoteItems: [RemoteFileItem] = []

    @ObservationIgnored
    private var toastDismissTask: Task<Void, Never>?

    @ObservationIgnored
    private var toastAction: (@MainActor () -> Void)?

    @ObservationIgnored
    private var previousStatusBeforeDone: [UUID: TaskStatus] = [:]

    @ObservationIgnored
    private let launchBundleSnapshot: LocalBundleSnapshot?

    @ObservationIgnored
    private var lastNotifiedUpdateId: String?

    @ObservationIgnored
    private var updateMonitorTask: Task<Void, Never>?

    public init() {
        let db: SQLiteDatabase
        do {
            let dbURL = try SQLiteDatabase.defaultDatabaseURL()
            let opened = try SQLiteDatabase(path: dbURL.path)
            try SampleDataSeeder.seedIfEmpty(database: opened)
            db = opened
        } catch {
            db = try! SQLiteDatabase(path: ":memory:")
        }
        self.database = db
        self.oneDriveService = OneDriveService()
        self.googleService = GoogleService()
        self.systemCache = SystemCache()
        self.currentAppVersion = UpdateService.currentAppVersion()
        self.currentAppBuild = UpdateService.currentAppBuild()
        self.launchBundleSnapshot = UpdateService.captureLaunchSnapshot()
        self.oneDriveToken = oneDriveService.currentToken()
        self.googleToken = googleService.currentToken()

        reloadAll()
        selectedSection = Self.sidebarSection(for: userProfile.defaultStartSection)
        applyAppearance()

        // Discover installed apps & local OneDrive folders off the main thread so startup is instantaneous
        let launcherAppPaths = launchers.filter { $0.kind == .macApp }.map(\.appPath)
        Task.detached(priority: .utility) {
            let apps = MacOSBridge.discoverInstalledApplications()
            let odRoots = MacOSBridge.discoverLocalOneDriveRoots()
            SharedIconCache.shared.prefetch(paths: launcherAppPaths + apps.prefix(50).map(\.path))
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.installedApps = apps
                self.localOneDriveRoots = odRoots
                self.systemCache.refreshRecentOneDriveBackups(customFolder: self.oauthSettings.preferredBackupFolder)
                self.runAutoBackupIfNeeded()
                self.startUpdateMonitor()
            }
        }
    }

    public func reloadAll() {
        do {
            projects = try database.fetchProjects()
            tasks = try database.fetchTasks()
            subtasks = try database.fetchSubtasks()
            milestones = try database.fetchMilestones()
            shortcuts = try database.fetchFinderShortcuts()
            launchers = try database.fetchAppLaunchers()
            cloudLinks = try database.fetchCloudLinks()
            calendarEvents = try database.fetchCalendarEvents()
            activityLogs = try database.fetchRecentActivity(limit: 40)
            oauthSettings = try database.loadOAuthSettings()
            userProfile = try database.loadUserProfile()
            avatarNSImage = userProfile.avatarImageData.flatMap { NSImage(data: $0) }
            applyAppearance()
            rebuildMetricsCache()
            systemCache.prefetchShortcuts(shortcuts)
        } catch {
            showToast("Lỗi tải dữ liệu: \(error.localizedDescription)", isError: true)
        }
    }

    public static func sidebarSection(for start: DefaultStartSection) -> SidebarSection {
        switch start {
        case .dashboard: return .dashboard
        case .allTasks: return .allTasks
        case .calendar: return .calendar
        case .reports: return .reports
        }
    }

    public var resolvedAccentHex: String {
        if userProfile.useSystemAccentColor {
            if let srgb = NSColor.controlAccentColor.usingColorSpace(.sRGB) {
                return ColorHex.fromRGB(
                    r: Double(srgb.redComponent),
                    g: Double(srgb.greenComponent),
                    b: Double(srgb.blueComponent)
                )
            }
        }
        return ColorHex.normalize(userProfile.accentColorHex) ?? "#2F66D0"
    }

    public var accentColor: Color {
        if userProfile.useSystemAccentColor {
            return Color(nsColor: .controlAccentColor)
        }
        return Color(hex: userProfile.accentColorHex)
    }

    public var preferredColorScheme: ColorScheme? {
        switch userProfile.appearanceMode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public func applyAppearance() {
        let targetName: NSAppearance.Name?
        switch userProfile.appearanceMode {
        case .system:
            targetName = nil
        case .light:
            targetName = .aqua
        case .dark:
            targetName = .darkAqua
        }
        guard NSApplication.shared.appearance?.name != targetName else { return }
        NSApplication.shared.appearance = targetName.flatMap { NSAppearance(named: $0) }
    }

    // MARK: - User Profile & Personalization

    public func saveUserProfile(_ profile: UserProfile, silent: Bool = false) {
        var updated = profile
        updated.updatedAt = Date()
        let avatarChanged = updated.avatarImageData != userProfile.avatarImageData
        do {
            try database.saveUserProfile(updated)
            userProfile = updated
            if avatarChanged {
                avatarNSImage = updated.avatarImageData.flatMap { NSImage(data: $0) }
            }
            applyAppearance()
            dataRevision &+= 1
            if !silent {
                showToast("Đã lưu cá nhân hóa hồ sơ")
            }
        } catch {
            showToast("Lỗi lưu hồ sơ: \(error.localizedDescription)", isError: true)
        }
    }

    public func pickAndSetAvatarFromFile() {
        guard let url = MacOSBridge.pickAvatarImage() else { return }
        setAvatar(fromImageURL: url)
    }

    public func setAvatar(fromImageURL url: URL) {
        guard let processed = MacOSBridge.processAvatarImage(from: url, maxDimension: 256) else {
            showToast("Không thể đọc tệp ảnh này. Hãy chọn PNG, JPEG hoặc HEIC.", isError: true)
            return
        }
        var updated = userProfile
        updated.avatarImageData = processed
        updated.avatarKind = .photo
        saveUserProfile(updated, silent: true)
        appendActivity(projectId: nil, action: "Hồ sơ", detail: "Cập nhật ảnh đại diện mới")
        showToast("Đã cập nhật ảnh đại diện")
    }

    public func setAvatar(fromImageData data: Data) {
        guard let processed = MacOSBridge.processAvatarImage(from: data, maxDimension: 256) else {
            showToast("Không thể xử lý dữ liệu ảnh này.", isError: true)
            return
        }
        var updated = userProfile
        updated.avatarImageData = processed
        updated.avatarKind = .photo
        saveUserProfile(updated, silent: true)
        appendActivity(projectId: nil, action: "Hồ sơ", detail: "Cập nhật ảnh đại diện mới")
        showToast("Đã cập nhật ảnh đại diện")
    }

    public func setAvatarFromPasteboard() {
        guard let img = MacOSBridge.avatarImageFromPasteboard(),
              let processed = MacOSBridge.processAvatarImage(nsImage: img, maxDimension: 256) else {
            showToast("Clipboard hiện không có ảnh để dán.", isError: true)
            return
        }
        var updated = userProfile
        updated.avatarImageData = processed
        updated.avatarKind = .photo
        saveUserProfile(updated, silent: true)
        appendActivity(projectId: nil, action: "Hồ sơ", detail: "Cập nhật ảnh đại diện từ Clipboard")
        showToast("Đã dán ảnh đại diện từ Clipboard")
    }

    public func removeAvatarPhoto() {
        var updated = userProfile
        updated.avatarImageData = nil
        if updated.avatarKind == .photo {
            updated.avatarKind = .initials
        }
        saveUserProfile(updated, silent: true)
        showToast("Đã gỡ ảnh đại diện")
    }

    public func setQuickStatus(emoji: String, text: String) {
        var updated = userProfile
        updated.statusEmoji = emoji
        updated.statusText = text
        saveUserProfile(updated, silent: true)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            showToast("Đã xóa trạng thái hiện tại")
        } else {
            showToast("Trạng thái: \(emoji) \(text)")
        }
    }

    public func setAppearanceMode(_ mode: AppAppearanceMode) {
        var updated = userProfile
        updated.appearanceMode = mode
        saveUserProfile(updated, silent: true)
        showToast("Giao diện: \(mode.displayName)")
    }

    public func setColorTheme(_ theme: AppColorTheme, applySuggestedAccent: Bool = false) {
        var updated = userProfile
        updated.colorTheme = theme
        if applySuggestedAccent && theme != .native && theme != .tinted && theme != .customSurface {
            updated.useSystemAccentColor = false
            updated.accentColorHex = theme.suggestedAccentHex
        }
        saveUserProfile(updated, silent: true)
        showToast("Chủ đề màu: \(theme.displayName)")
    }

    public func setColorVibrancy(_ vibrancy: ColorVibrancy) {
        var updated = userProfile
        updated.colorVibrancy = vibrancy
        saveUserProfile(updated, silent: true)
        showToast("Độ phủ màu: \(vibrancy.displayName)")
    }

    public func recordRecentColor(_ rawHex: String) {
        guard let normalized = ColorHex.normalize(rawHex) else { return }
        // Skip writing if it's already the first recent color
        if userProfile.recentColorsHex.first?.caseInsensitiveCompare(normalized) == .orderedSame {
            return
        }
        var updated = userProfile
        updated.recordRecentColor(normalized)
        saveUserProfile(updated, silent: true)
    }

    public func syncProfileFromConnectedAccounts() {
        let sourceName = googleToken?.accountName ?? oneDriveToken?.accountName
        let sourceEmail = googleToken?.accountEmail ?? oneDriveToken?.accountEmail
        guard sourceName != nil || sourceEmail != nil else {
            showToast("Chưa có tài khoản Google hoặc OneDrive nào đang đăng nhập.", isError: true)
            return
        }
        var updated = userProfile
        if let name = sourceName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updated.displayName = name
        }
        if let email = sourceEmail, !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updated.email = email
        }
        saveUserProfile(updated, silent: true)
        showToast("Đã đồng bộ tên & email từ tài khoản Cloud")
    }

    public func resetUserProfileToDefault() {
        let defaults = UserProfile.systemDefault()
        saveUserProfile(defaults, silent: true)
        showToast("Đã khôi phục cấu hình cá nhân mặc định")
    }

    private func rebuildMetricsCache() {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let now = Date()

        projectsById = Dictionary(uniqueKeysWithValues: projects.map { ($0.id, $0) })
        tasksById = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        tasksByProject = Dictionary(grouping: tasks, by: \.projectId)
        milestonesByProject = Dictionary(grouping: milestones, by: \.projectId)
        shortcutsByProject = Dictionary(grouping: shortcuts, by: \.projectId)
        launchersByProject = Dictionary(grouping: launchers, by: \.projectId)
        cloudLinksByProject = Dictionary(grouping: cloudLinks, by: \.projectId)
        var evMap: [UUID: [CalendarEventRecord]] = [:]
        var upcoming = 0
        for ev in calendarEvents {
            if let pid = ev.projectId {
                evMap[pid, default: []].append(ev)
            }
            if ev.endDate >= now {
                upcoming += 1
            }
        }
        eventsByProject = evMap
        upcomingEventsCount = upcoming

        var map: [UUID: ProjectMetrics] = [:]
        map.reserveCapacity(projects.count)
        var orderedMetrics: [ProjectMetrics] = []
        orderedMetrics.reserveCapacity(projects.count)
        var activeProjs = 0
        for p in projects {
            if p.status == .active { activeProjs += 1 }
            let m = ProjectMetrics(
                project: p,
                tasks: tasksByProject[p.id] ?? [],
                milestones: milestonesByProject[p.id] ?? [],
                shortcuts: shortcutsByProject[p.id] ?? [],
                launchers: launchersByProject[p.id] ?? [],
                cloudLinks: cloudLinksByProject[p.id] ?? [],
                startOfToday: startOfToday
            )
            map[p.id] = m
            orderedMetrics.append(m)
        }
        metricsByProject = map
        allProjectMetrics = orderedMetrics
        activeProjectsCount = activeProjs
        subtasksByTask = Dictionary(grouping: subtasks, by: \.taskId)
        recomputeGlobalTaskCounters(startOfToday: startOfToday)
        dataRevision &+= 1
    }

    /// Surgical O(items in 1 project) cache refresh when mutating tasks/milestones/shortcuts/launchers/cloudLinks.
    private func rebuildProjectIndex(for projectId: UUID) {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let pTasks = tasks.filter { $0.projectId == projectId }
        let pMilestones = milestones.filter { $0.projectId == projectId }
        let pShortcuts = shortcuts.filter { $0.projectId == projectId }
        let pLaunchers = launchers.filter { $0.projectId == projectId }
        let pCloudLinks = cloudLinks.filter { $0.projectId == projectId }

        tasksByProject[projectId] = pTasks
        milestonesByProject[projectId] = pMilestones
        shortcutsByProject[projectId] = pShortcuts
        launchersByProject[projectId] = pLaunchers
        cloudLinksByProject[projectId] = pCloudLinks

        if let p = projectsById[projectId] {
            let updatedMetrics = ProjectMetrics(
                project: p,
                tasks: pTasks,
                milestones: pMilestones,
                shortcuts: pShortcuts,
                launchers: pLaunchers,
                cloudLinks: pCloudLinks,
                startOfToday: startOfToday
            )
            metricsByProject[projectId] = updatedMetrics
            if let idx = allProjectMetrics.firstIndex(where: { $0.project.id == projectId }) {
                allProjectMetrics[idx] = updatedMetrics
            } else {
                allProjectMetrics = projects.compactMap { metricsByProject[$0.id] }
            }
        }
        recomputeGlobalTaskCounters(startOfToday: startOfToday)
        dataRevision &+= 1
    }

    private func recomputeGlobalTaskCounters(startOfToday: Date = Calendar.current.startOfDay(for: Date())) {
        var open = 0
        var overdue = 0
        var done = 0
        for t in tasks {
            if t.status == .done {
                done += 1
            } else {
                open += 1
                if t.isOverdue(relativeTo: startOfToday) {
                    overdue += 1
                }
            }
        }
        openTasksCount = open
        overdueTasksCount = overdue
        completedTasksCount = done
    }

    private func rebuildCalendarIndex() {
        let now = Date()
        var evMap: [UUID: [CalendarEventRecord]] = [:]
        var upcoming = 0
        for ev in calendarEvents {
            if let pid = ev.projectId {
                evMap[pid, default: []].append(ev)
            }
            if ev.endDate >= now {
                upcoming += 1
            }
        }
        eventsByProject = evMap
        upcomingEventsCount = upcoming
    }

    private func appendActivity(projectId: UUID?, action: String, detail: String) {
        try? database.logActivity(projectId: projectId, action: action, detail: detail)
        let entry = ActivityLog(projectId: projectId, action: action, detail: detail)
        activityLogs.insert(entry, at: 0)
        if activityLogs.count > 40 {
            activityLogs.removeLast(activityLogs.count - 40)
        }
    }

    public func showToast(
        _ message: String,
        isError: Bool = false,
        actionTitle: String? = nil,
        action: (@MainActor () -> Void)? = nil
    ) {
        toastDismissTask?.cancel()
        toastAction = action
        toast = ToastBanner(message: message, isError: isError, actionTitle: actionTitle)
        let duration: Double = actionTitle != nil ? 4.8 : 3.4
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.toast = nil
            self?.toastAction = nil
        }
    }

    public func triggerToastAction() {
        let pending = toastAction
        toastDismissTask?.cancel()
        toastAction = nil
        toast = nil
        pending?()
    }

    public func dismissToast() {
        toastDismissTask?.cancel()
        toastAction = nil
        toast = nil
    }

    // MARK: - Queries & Metrics (O(1) Cached)

    public func project(for id: UUID) -> Project? {
        projectsById[id]
    }

    public func tasks(for projectId: UUID) -> [TaskItem] {
        tasksByProject[projectId] ?? []
    }

    public func subtasks(for taskId: UUID) -> [TaskSubtask] {
        subtasksByTask[taskId] ?? []
    }

    public func task(for id: UUID) -> TaskItem? {
        tasksById[id]
    }

    public var activeTimerTask: TaskItem? {
        guard let timer = activeTimer else { return nil }
        return task(for: timer.taskId)
    }

    public var brokenShortcutCount: Int {
        shortcuts.filter { !systemCache.info(for: $0).exists }.count
    }

    public func milestones(for projectId: UUID) -> [Milestone] {
        milestonesByProject[projectId] ?? []
    }

    public func shortcuts(for projectId: UUID) -> [FinderShortcut] {
        shortcutsByProject[projectId] ?? []
    }

    public func launchers(for projectId: UUID) -> [AppLauncher] {
        launchersByProject[projectId] ?? []
    }

    public func cloudLinks(for projectId: UUID) -> [CloudLink] {
        cloudLinksByProject[projectId] ?? []
    }

    public func events(for projectId: UUID) -> [CalendarEventRecord] {
        eventsByProject[projectId] ?? []
    }

    public func metrics(for project: Project) -> ProjectMetrics {
        if let cached = metricsByProject[project.id] {
            return cached
        }
        return ProjectMetrics(project: project, tasks: [], milestones: [], shortcuts: [], launchers: [], cloudLinks: [])
    }

    // MARK: - Project CRUD (Instant In-Memory + Surgical SQLite)

    public func saveProject(_ project: Project, selectAfterSave: Bool = false, silent: Bool = false) {
        var updated = project
        updated.updatedAt = Date()
        do {
            try database.saveProject(updated)
            if let idx = projects.firstIndex(where: { $0.id == updated.id }) {
                projects[idx] = updated
            } else {
                projects.insert(updated, at: 0)
            }
            rebuildMetricsCache()
            if !silent {
                appendActivity(projectId: updated.id, action: "Dự án", detail: "Lưu dự án \"\(updated.name)\"")
                showToast("Đã lưu dự án \(updated.name)")
            }
            if selectAfterSave {
                selectedSection = .project(updated.id)
            }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func requestDeleteProject(_ project: Project) {
        projectPendingDeletion = project
    }

    public func updateProjectNotes(projectId: UUID, notes: String) {
        do {
            try database.updateProjectNotes(id: projectId, notes: notes)
            if let idx = projects.firstIndex(where: { $0.id == projectId }) {
                projects[idx].notes = notes
                projects[idx].updatedAt = Date()
                projectsById[projectId] = projects[idx]
            }
            dataRevision &+= 1
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    @discardableResult
    public func createProject(
        from template: ProjectTemplate,
        name: String,
        code: String,
        summary: String,
        clientOrOwner: String,
        status: ProjectStatus,
        priority: PriorityLevel,
        colorHex: String,
        iconName: String,
        logoImageData: Data? = nil,
        dueDate: Date?,
        initialFolderURL: URL? = nil
    ) -> Project? {
        let now = Date()
        let cal = Calendar.current
        let resolvedCode = code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SmartProjectCodeGenerator.suggest(from: name)
            : code.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = Project(
            name: name,
            code: resolvedCode,
            summary: summary,
            notes: template.starterNotes,
            status: status,
            priority: priority,
            colorHex: colorHex,
            iconName: iconName,
            logoImageData: logoImageData,
            clientOrOwner: clientOrOwner,
            startDate: now,
            dueDate: dueDate
        )

        do {
            try database.saveProject(project)
            for (idx, item) in template.starterTasks.enumerated() {
                let t = TaskItem(
                    projectId: project.id,
                    title: item.title,
                    status: .todo,
                    priority: item.priority,
                    tags: item.tags,
                    dueDate: cal.date(byAdding: .day, value: (idx + 1) * 2, to: now),
                    estimatedHours: item.estimatedHours,
                    sortOrder: idx
                )
                try database.saveTask(t)
            }
            for ms in template.starterMilestones {
                let m = Milestone(
                    projectId: project.id,
                    title: ms.title,
                    dueDate: cal.date(byAdding: .day, value: ms.daysFromNow, to: now) ?? now
                )
                try database.saveMilestone(m)
            }
            if let folderURL = initialFolderURL {
                let kind = MacOSBridge.detectShortcutKind(for: folderURL)
                let shortcut = FinderShortcut(
                    projectId: project.id,
                    label: folderURL.lastPathComponent,
                    path: folderURL.path,
                    bookmarkData: MacOSBridge.createBookmark(for: folderURL),
                    kind: kind,
                    category: kind == .oneDriveLocal ? "OneDrive" : "Thư mục gốc",
                    autoLaunch: true
                )
                try database.saveFinderShortcut(shortcut)
            }
            reloadAll()
            appendActivity(projectId: project.id, action: "Dự án", detail: "Tạo dự án \"\(project.name)\" từ mẫu \(template.displayName)")
            selectedSection = .project(project.id)
            showToast(initialFolderURL != nil ? "Đã tạo dự án \(project.name) kèm thư mục Finder" : "Đã tạo dự án \(project.name)")
            return project
        } catch {
            showToast(error.localizedDescription, isError: true)
            return nil
        }
    }

    public func duplicateProject(_ project: Project) {
        do {
            let copy = try database.duplicateProject(sourceId: project.id)
            reloadAll()
            appendActivity(projectId: copy.id, action: "Dự án", detail: "Nhân bản từ \"\(project.name)\"")
            selectedSection = .project(copy.id)
            showToast("Đã nhân bản thành \"\(copy.name)\"")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteProject(_ project: Project) {
        do {
            try database.deleteProject(id: project.id)
            let deletedTaskIds = Set(tasks.filter { $0.projectId == project.id }.map(\.id))
            if let timer = activeTimer, timer.projectId == project.id {
                activeTimer = nil
            }
            projects.removeAll { $0.id == project.id }
            tasks.removeAll { $0.projectId == project.id }
            subtasks.removeAll { deletedTaskIds.contains($0.taskId) }
            milestones.removeAll { $0.projectId == project.id }
            shortcuts.removeAll { $0.projectId == project.id }
            launchers.removeAll { $0.projectId == project.id }
            cloudLinks.removeAll { $0.projectId == project.id }
            for idx in calendarEvents.indices where calendarEvents[idx].projectId == project.id {
                calendarEvents[idx].projectId = nil
            }
            if selectedSection == .project(project.id) {
                selectedSection = .dashboard
            }
            if projectPendingDeletion?.id == project.id {
                projectPendingDeletion = nil
            }
            rebuildMetricsCache()
            showToast("Đã xóa dự án \(project.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Task CRUD (Zero-Lag Surgical In-Memory Update)

    public func saveTask(_ task: TaskItem) {
        var updated = task
        updated.updatedAt = Date()
        let previousProjectId = tasksById[updated.id]?.projectId
        do {
            try database.saveTask(updated)
            if let idx = tasks.firstIndex(where: { $0.id == updated.id }) {
                tasks[idx] = updated
            } else {
                tasks.insert(updated, at: 0)
            }
            tasksById[updated.id] = updated
            if let previousProjectId, previousProjectId != updated.projectId {
                rebuildProjectIndex(for: previousProjectId)
            }
            rebuildProjectIndex(for: updated.projectId)
            appendActivity(projectId: updated.projectId, action: "Công việc", detail: "\(updated.title) → \(updated.status.displayName)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func updateTaskStatus(_ task: TaskItem, to status: TaskStatus) {
        if status == .done, activeTimer?.taskId == task.id {
            stopAndLogTimer()
        }
        var copy = self.task(for: task.id) ?? task
        copy.status = status
        saveTask(copy)
    }

    public func updateTaskPriority(_ task: TaskItem, to priority: PriorityLevel) {
        guard task.priority != priority else { return }
        var copy = task
        copy.priority = priority
        saveTask(copy)
    }

    public func updateTaskDueDate(_ task: TaskItem, to dueDate: Date?) {
        var copy = task
        copy.dueDate = dueDate
        saveTask(copy)
    }

    /// Parses inline quick-add shorthand (`!cao`, `@mai`, `#Tag`, `~2h`) and saves a task in one step.
    @discardableResult
    public func createQuickTask(
        rawInput: String,
        projectId: UUID,
        defaultStatus: TaskStatus = .todo,
        defaultPriority: PriorityLevel = .medium,
        defaultDueDate: Date? = nil
    ) -> TaskItem? {
        let parsed = QuickTaskParser.parse(rawInput)
        guard !parsed.title.isEmpty else { return nil }
        let task = TaskItem(
            projectId: projectId,
            title: parsed.title,
            status: defaultStatus,
            priority: parsed.priority ?? defaultPriority,
            tags: parsed.tagsCSV,
            dueDate: parsed.dueDate ?? defaultDueDate,
            estimatedHours: parsed.estimatedHours ?? 1.0
        )
        saveTask(task)
        return task
    }

    /// Creates a project immediately from a dropped Finder folder (auto-generates code & attaches folder shortcut).
    @discardableResult
    public func createProjectFromDroppedFolder(_ folderURL: URL) -> Project? {
        let folderName = folderURL.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folderName.isEmpty else { return nil }

        let owner = userProfile.defaultOwnerForNewProjects
            ? userProfile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        let colorHex = userProfile.accentColorHex.isEmpty ? "#2F66D0" : userProfile.accentColorHex
        let project = Project(
            name: folderName,
            code: SmartProjectCodeGenerator.suggest(from: folderName),
            summary: UIStyle.prettyPath(folderURL.path),
            status: .active,
            priority: .medium,
            colorHex: colorHex,
            iconName: "folder.fill",
            clientOrOwner: owner,
            startDate: Date(),
            dueDate: nil
        )
        do {
            try database.saveProject(project)
            let kind = MacOSBridge.detectShortcutKind(for: folderURL)
            let shortcut = FinderShortcut(
                projectId: project.id,
                label: folderName,
                path: folderURL.path,
                bookmarkData: MacOSBridge.createBookmark(for: folderURL),
                kind: kind,
                category: kind == .oneDriveLocal ? "OneDrive" : "Thư mục gốc",
                autoLaunch: true
            )
            try database.saveFinderShortcut(shortcut)
            projects.insert(project, at: 0)
            shortcuts.insert(shortcut, at: 0)
            rebuildMetricsCache()
            systemCache.prefetchShortcut(shortcut)
            appendActivity(projectId: project.id, action: "Dự án", detail: "Tạo nhanh từ thư mục \"\(folderName)\"")
            selectedSection = .project(project.id)
            showToast("Đã tạo dự án \"\(folderName)\" kèm thư mục Finder")
            return project
        } catch {
            showToast("Lỗi tạo dự án từ thư mục: \(error.localizedDescription)", isError: true)
            return nil
        }
    }

    /// Toggles completion while remembering prior status, auto-stopping any active timer on this task, and offering Undo.
    @discardableResult
    public func toggleTaskCompletion(_ task: TaskItem, showUndoToast: Bool = true) -> TaskStatus {
        if task.status == .done {
            let restored = previousStatusBeforeDone.removeValue(forKey: task.id) ?? .todo
            updateTaskStatus(task, to: restored)
            return restored
        } else {
            let prior = task.status
            let hadActiveTimer = activeTimer?.taskId == task.id
            previousStatusBeforeDone[task.id] = prior
            updateTaskStatus(task, to: .done)
            if showUndoToast {
                let taskId = task.id
                let title = task.title
                let msg = hadActiveTimer
                    ? "Đã hoàn thành & lưu giờ cho \"\(title)\""
                    : "Đã hoàn thành \"\(title)\""
                showToast(msg, actionTitle: "Hoàn tác") { [weak self] in
                    guard let self, let latest = self.task(for: taskId) else { return }
                    self.previousStatusBeforeDone.removeValue(forKey: taskId)
                    self.updateTaskStatus(latest, to: prior)
                }
            }
            return .done
        }
    }

    public func deleteTask(_ task: TaskItem) {
        do {
            try database.deleteTask(id: task.id)
            if activeTimer?.taskId == task.id {
                activeTimer = nil
            }
            previousStatusBeforeDone.removeValue(forKey: task.id)
            tasks.removeAll { $0.id == task.id }
            tasksById.removeValue(forKey: task.id)
            subtasks.removeAll { $0.taskId == task.id }
            subtasksByTask.removeValue(forKey: task.id)
            rebuildProjectIndex(for: task.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Subtask CRUD

    public func saveSubtask(_ subtask: TaskSubtask) {
        do {
            try database.saveSubtask(subtask)
            if let idx = subtasks.firstIndex(where: { $0.id == subtask.id }) {
                subtasks[idx] = subtask
            } else {
                subtasks.append(subtask)
            }
            subtasksByTask[subtask.taskId] = subtasks.filter { $0.taskId == subtask.taskId }
            dataRevision &+= 1
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func toggleSubtask(_ subtask: TaskSubtask) {
        var copy = subtask
        copy.isCompleted.toggle()
        saveSubtask(copy)
    }

    public func deleteSubtask(_ subtask: TaskSubtask) {
        do {
            try database.deleteSubtask(id: subtask.id)
            subtasks.removeAll { $0.id == subtask.id }
            let remaining = subtasks.filter { $0.taskId == subtask.taskId }
            if remaining.isEmpty {
                subtasksByTask.removeValue(forKey: subtask.taskId)
            } else {
                subtasksByTask[subtask.taskId] = remaining
            }
            dataRevision &+= 1
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Live Task Time Tracker

    public func startTimer(for task: TaskItem) {
        if let existing = activeTimer {
            if existing.taskId == task.id {
                if existing.isPaused {
                    togglePauseTimer()
                }
                return
            }
            stopAndLogTimer()
        }

        if task.status == .todo {
            updateTaskStatus(task, to: .inProgress)
        }
        activeTimer = ActiveTaskTimer(taskId: task.id, projectId: task.projectId, startedAt: Date(), accumulatedSeconds: 0, isPaused: false)
        showToast("Bắt đầu bấm giờ: \(task.title)")
    }

    public func togglePauseTimer() {
        guard var timer = activeTimer else { return }
        if timer.isPaused {
            timer.startedAt = Date()
            timer.isPaused = false
        } else {
            timer.accumulatedSeconds = timer.elapsedSeconds()
            timer.isPaused = true
        }
        activeTimer = timer
    }

    public func stopAndLogTimer() {
        guard let timer = activeTimer else { return }
        let elapsed = timer.elapsedSeconds()
        let formatted = timer.formattedElapsed()
        activeTimer = nil

        guard var target = task(for: timer.taskId) else { return }
        // Minimum 0.05h if >= 30s so short focus sprints are accurately reflected in reports
        let rawHours = elapsed / 3600.0
        let addedHours: Double
        if elapsed < 30 {
            addedHours = 0
        } else {
            addedHours = max(0.05, (rawHours * 100.0).rounded() / 100.0)
        }

        if addedHours > 0 {
            target.actualHours = ((target.actualHours + addedHours) * 100.0).rounded() / 100.0
            saveTask(target)
            appendActivity(
                projectId: target.projectId,
                action: "Bấm giờ",
                detail: "Ghi nhận \(formatted) (+\(String(format: "%.2fh", addedHours))) cho \"\(target.title)\""
            )
            showToast("Đã ghi nhận \(formatted) vào \"\(target.title)\"")
        } else {
            showToast("Đã dừng bấm giờ (dưới 30 giây, chưa cộng giờ)")
        }
    }

    public func discardTimer() {
        guard activeTimer != nil else { return }
        activeTimer = nil
        showToast("Đã hủy phiên bấm giờ")
    }

    // MARK: - Milestone CRUD

    public func saveMilestone(_ milestone: Milestone) {
        do {
            try database.saveMilestone(milestone)
            if let idx = milestones.firstIndex(where: { $0.id == milestone.id }) {
                milestones[idx] = milestone
            } else {
                milestones.append(milestone)
                milestones.sort { $0.dueDate < $1.dueDate }
            }
            rebuildProjectIndex(for: milestone.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func toggleMilestone(_ milestone: Milestone) {
        var copy = milestone
        copy.isCompleted.toggle()
        saveMilestone(copy)
    }

    public func deleteMilestone(_ milestone: Milestone) {
        do {
            try database.deleteMilestone(id: milestone.id)
            milestones.removeAll { $0.id == milestone.id }
            rebuildProjectIndex(for: milestone.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Finder Shortcuts

    public func addFinderShortcuts(urls: [URL], to projectId: UUID, category: String = "Tài liệu") {
        var added: [FinderShortcut] = []
        for url in urls {
            let kind = MacOSBridge.detectShortcutKind(for: url)
            let shortcut = FinderShortcut(
                projectId: projectId,
                label: url.lastPathComponent,
                path: url.path,
                bookmarkData: MacOSBridge.createBookmark(for: url),
                kind: kind,
                category: kind == .oneDriveLocal ? "OneDrive" : category
            )
            do {
                try database.saveFinderShortcut(shortcut)
                added.append(shortcut)
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
        if !added.isEmpty {
            shortcuts.insert(contentsOf: added, at: 0)
            rebuildProjectIndex(for: projectId)
            for sc in added {
                systemCache.prefetchShortcut(sc)
            }
            appendActivity(projectId: projectId, action: "Finder", detail: "Đã gắn \(added.count) shortlink mới")
            showToast("Đã gắn \(added.count) shortlink Finder")
        }
    }

    public func saveFinderShortcut(_ shortcut: FinderShortcut) {
        do {
            try database.saveFinderShortcut(shortcut)
            if let idx = shortcuts.firstIndex(where: { $0.id == shortcut.id }) {
                shortcuts[idx] = shortcut
            } else {
                shortcuts.insert(shortcut, at: 0)
            }
            rebuildProjectIndex(for: shortcut.projectId)
            systemCache.prefetchShortcut(shortcut)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteFinderShortcut(_ shortcut: FinderShortcut) {
        do {
            try database.deleteFinderShortcut(id: shortcut.id)
            shortcuts.removeAll { $0.id == shortcut.id }
            rebuildProjectIndex(for: shortcut.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func openShortcut(_ shortcut: FinderShortcut) {
        let resolved = MacOSBridge.resolveShortcut(shortcut)
        if let refreshed = resolved.refreshedBookmark {
            var updated = shortcut
            updated.path = resolved.url.path
            updated.bookmarkData = refreshed
            saveFinderShortcut(updated)
        }
        do {
            try MacOSBridge.openShortcut(shortcut)
            showToast("Đang mở \(shortcut.label)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func revealShortcut(_ shortcut: FinderShortcut) {
        do {
            try MacOSBridge.revealShortcutInFinder(shortcut)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func openTerminalForShortcut(_ shortcut: FinderShortcut) {
        let info = systemCache.info(for: shortcut)
        do {
            try MacOSBridge.openTerminal(at: info.resolvedPath)
            showToast("Đã mở Terminal tại \(shortcut.label)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func relocateShortcut(_ shortcut: FinderShortcut) {
        let picked = MacOSBridge.pickFilesOrFolders(
            allowFiles: true,
            allowDirectories: true,
            allowsMultiple: false,
            prompt: "Chọn lại vị trí mới"
        )
        guard let url = picked.first else { return }
        var updated = shortcut
        updated.path = url.path
        updated.bookmarkData = MacOSBridge.createBookmark(for: url)
        updated.kind = MacOSBridge.detectShortcutKind(for: url)
        saveFinderShortcut(updated)
        showToast("Đã cập nhật vị trí mới cho \(shortcut.label)")
    }

    public func createProjectFolderAndAttach(named folderName: String, in parentDir: URL, projectId: UUID) {
        do {
            let folderURL = try MacOSBridge.createSubfolder(named: folderName, in: parentDir)
            addFinderShortcuts(urls: [folderURL], to: projectId)
            NSWorkspace.shared.activateFileViewerSelecting([folderURL])
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - App Launchers

    public func saveAppLauncher(_ launcher: AppLauncher) {
        do {
            try database.saveAppLauncher(launcher)
            if let idx = launchers.firstIndex(where: { $0.id == launcher.id }) {
                launchers[idx] = launcher
            } else {
                launchers.append(launcher)
            }
            if launcher.kind == .macApp {
                SharedIconCache.shared.prefetch(paths: [launcher.appPath])
            }
            rebuildProjectIndex(for: launcher.projectId)
            appendActivity(projectId: launcher.projectId, action: "App", detail: "Lưu nút mở nhanh: \(launcher.label)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteAppLauncher(_ launcher: AppLauncher) {
        do {
            try database.deleteAppLauncher(id: launcher.id)
            launchers.removeAll { $0.id == launcher.id }
            rebuildProjectIndex(for: launcher.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func triggerLauncher(_ launcher: AppLauncher) {
        do {
            try MacOSBridge.launch(launcher)
            showToast("Đang khởi chạy \(launcher.label)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    /// Batch-pins multiple macOS apps to a project in 1 click (skips duplicates already pinned).
    @discardableResult
    public func addAppLaunchers(_ apps: [InstalledAppInfo], to projectId: UUID, autoLaunch: Bool = true) -> Int {
        let existingPaths = Set(launchers(for: projectId).filter { $0.kind == .macApp }.map(\.appPath))
        var added: [AppLauncher] = []
        for app in apps where !existingPaths.contains(app.path) {
            let item = AppLauncher(
                projectId: projectId,
                label: app.name,
                appPath: app.path,
                kind: .macApp,
                autoLaunch: autoLaunch
            )
            do {
                try database.saveAppLauncher(item)
                added.append(item)
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
        guard !added.isEmpty else { return 0 }
        launchers.append(contentsOf: added)
        SharedIconCache.shared.prefetch(paths: added.map(\.appPath))
        rebuildProjectIndex(for: projectId)
        appendActivity(projectId: projectId, action: "App", detail: "Ghim \(added.count) ứng dụng vào dự án")
        showToast(added.count == 1 ? "Đã ghim \(added[0].label)" : "Đã ghim \(added.count) ứng dụng")
        return added.count
    }

    /// Smart drop/paste router: `.app` -> AppLauncher, web URL -> CloudLink, files/folders -> FinderShortcut.
    @discardableResult
    public func attachSmartItems(urls: [URL], rawTextStrings: [String] = [], to projectId: UUID) -> Int {
        var appInfos: [InstalledAppInfo] = []
        var finderURLs: [URL] = []
        var webStrings: [String] = rawTextStrings

        for url in urls {
            if url.isFileURL {
                if url.pathExtension.lowercased() == "app" {
                    let name = url.deletingPathExtension().lastPathComponent
                    appInfos.append(InstalledAppInfo(name: name, path: url.path, category: "Ứng dụng"))
                } else {
                    finderURLs.append(url)
                }
            } else if let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                webStrings.append(url.absoluteString)
            }
        }

        var totalAdded = 0
        if !appInfos.isEmpty {
            totalAdded += addAppLaunchers(appInfos, to: projectId, autoLaunch: true)
        }
        if !finderURLs.isEmpty {
            addFinderShortcuts(urls: finderURLs, to: projectId)
            totalAdded += finderURLs.count
        }

        var addedLinks: [CloudLink] = []
        let existingURLs = Set(cloudLinks(for: projectId).map { $0.webURL.lowercased() })
        for raw in webStrings {
            guard let classified = SmartURLClassifier.classify(raw) else { continue }
            guard !existingURLs.contains(classified.urlString.lowercased()) else { continue }
            let link = CloudLink(
                projectId: projectId,
                provider: classified.provider,
                title: classified.title,
                webURL: classified.urlString
            )
            do {
                try database.saveCloudLink(link)
                addedLinks.append(link)
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
        if !addedLinks.isEmpty {
            cloudLinks.insert(contentsOf: addedLinks, at: 0)
            rebuildProjectIndex(for: projectId)
            totalAdded += addedLinks.count
            let first = addedLinks[0]
            if addedLinks.count == 1 {
                showToast("Đã gắn liên kết: \(first.title)", actionTitle: "Hoàn tác") { [weak self] in
                    self?.deleteCloudLink(first)
                }
            } else {
                showToast("Đã gắn \(addedLinks.count) liên kết Web/Cloud")
            }
        }
        return totalAdded
    }

    /// Reads Clipboard (Finder files/folders, `.app`, or URL) and attaches directly into the target project with 0 modals.
    @discardableResult
    public func smartPasteFromClipboard(into projectId: UUID) -> Bool {
        let fileURLs = MacOSBridge.clipboardFileURLs()
        if !fileURLs.isEmpty {
            let added = attachSmartItems(urls: fileURLs, to: projectId)
            if added > 0 { return true }
        }
        if let text = MacOSBridge.clipboardString(), SmartURLClassifier.classify(text) != nil {
            let added = attachSmartItems(urls: [], rawTextStrings: [text], to: projectId)
            if added > 0 { return true }
            showToast("Liên kết này đã có trong dự án.")
            return true
        }
        showToast("Clipboard chưa có tệp Finder, ứng dụng hoặc đường dẫn URL hợp lệ.", isError: false)
        return false
    }

    public func launchWorkspace(for projectId: UUID) {
        let projLaunchers = launchers(for: projectId)
        let projShortcuts = shortcuts(for: projectId)
        let totalCount = projLaunchers.count + projShortcuts.count
        guard totalCount > 0 else {
            showToast("Dự án chưa có App hoặc Finder shortlink — kéo thả vào cửa sổ này để gắn ngay.")
            return
        }
        let autoCount = projLaunchers.filter(\.autoLaunch).count + projShortcuts.filter(\.autoLaunch).count
        let onlyAuto = autoCount > 0
        let result = MacOSBridge.launchProjectWorkspace(
            launchers: projLaunchers,
            shortcuts: projShortcuts,
            onlyAutoLaunch: onlyAuto
        )
        if result.errors.isEmpty {
            if onlyAuto {
                showToast("Đã mở bộ công cụ gồm \(result.launchedCount) mục")
            } else {
                showToast("Đã mở toàn bộ \(result.launchedCount) công cụ & thư mục (bật tia sét nếu muốn chọn lọc)")
            }
        } else {
            showToast("Đã mở \(result.launchedCount) mục (\(result.errors.count) lỗi): \(result.errors.first ?? "")", isError: true)
        }
    }

    // MARK: - Cloud Links

    public func saveCloudLink(_ link: CloudLink) {
        do {
            try database.saveCloudLink(link)
            if let idx = cloudLinks.firstIndex(where: { $0.id == link.id }) {
                cloudLinks[idx] = link
            } else {
                cloudLinks.insert(link, at: 0)
            }
            rebuildProjectIndex(for: link.projectId)
            showToast("Đã gắn liên kết \(link.title)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteCloudLink(_ link: CloudLink) {
        do {
            try database.deleteCloudLink(id: link.id)
            cloudLinks.removeAll { $0.id == link.id }
            rebuildProjectIndex(for: link.projectId)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func openCloudLink(_ link: CloudLink) {
        if let local = link.localPath, !local.isEmpty, FileManager.default.fileExists(atPath: local) {
            NSWorkspace.shared.open(URL(fileURLWithPath: local))
            return
        }
        do {
            try MacOSBridge.openURLString(link.webURL)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Calendar Events

    public func saveCalendarEvent(_ event: CalendarEventRecord) {
        do {
            try database.saveCalendarEvent(event)
            if let idx = calendarEvents.firstIndex(where: { $0.id == event.id }) {
                calendarEvents[idx] = event
            } else {
                calendarEvents.append(event)
                calendarEvents.sort { $0.startDate < $1.startDate }
            }
            rebuildCalendarIndex()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteCalendarEvent(_ event: CalendarEventRecord) {
        do {
            try database.deleteCalendarEvent(id: event.id)
            calendarEvents.removeAll { $0.id == event.id }
            rebuildCalendarIndex()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func assignProject(_ projectId: UUID?, to event: CalendarEventRecord) {
        var copy = event
        copy.projectId = projectId
        saveCalendarEvent(copy)
        if let pid = projectId, let proj = project(for: pid) {
            showToast("Đã gắn sự kiện vào dự án \(proj.name)")
        } else {
            showToast("Đã gỡ dự án khỏi sự kiện")
        }
    }

    public func pushTaskDeadlineToCalendar(_ task: TaskItem, target: CalendarSource? = nil) async {
        let due = task.dueDate ?? Date().addingTimeInterval(3600)
        let projectName = project(for: task.projectId)?.name ?? "ProjectHub"
        let title = "[\(projectName)] \(task.title)"

        let resolvedTarget: CalendarSource
        if let target {
            resolvedTarget = target
        } else if googleService.isSignedIn() && !oauthSettings.googleClientId.isEmpty {
            resolvedTarget = .googleCalendar
        } else {
            resolvedTarget = .local
        }

        switch resolvedTarget {
        case .googleCalendar:
            guard googleService.isSignedIn() && !oauthSettings.googleClientId.isEmpty else {
                showToast("Chưa đăng nhập Google Calendar trong mục Tích hợp.", isError: true)
                return
            }
            isSyncingCloud = true
            defer { isSyncingCloud = false }
            do {
                let created = try await googleService.createGoogleCalendarEvent(
                    clientId: oauthSettings.googleClientId,
                    clientSecret: oauthSettings.googleClientSecret,
                    projectId: task.projectId,
                    title: title,
                    notes: task.details,
                    startDate: due,
                    endDate: due.addingTimeInterval(3600),
                    isAllDay: false
                )
                saveCalendarEvent(created)
                var updatedTask = task
                updatedTask.calendarEventId = created.externalId
                saveTask(updatedTask)
                showToast("Đã đẩy deadline lên Google Calendar")
            } catch {
                showToast("Lỗi đẩy lên Google Calendar: \(error.localizedDescription)", isError: true)
            }

        case .appleCalendar:
            isSyncingCloud = true
            defer { isSyncingCloud = false }
            do {
                let created = try await AppleCalendarService.createEvent(
                    projectId: task.projectId,
                    title: title,
                    notes: task.details,
                    startDate: due,
                    endDate: due.addingTimeInterval(3600),
                    isAllDay: false
                )
                saveCalendarEvent(created)
                var updatedTask = task
                updatedTask.calendarEventId = created.externalId
                saveTask(updatedTask)
                showToast("Đã đẩy deadline lên Apple Calendar")
            } catch {
                showToast("Lỗi đẩy lên Apple Calendar: \(error.localizedDescription)", isError: true)
            }

        case .local:
            let localEvent = CalendarEventRecord(
                projectId: task.projectId,
                source: .local,
                title: title,
                notes: task.details,
                startDate: due,
                endDate: due.addingTimeInterval(3600)
            )
            saveCalendarEvent(localEvent)
            var updatedTask = task
            updatedTask.calendarEventId = localEvent.id.uuidString
            saveTask(updatedTask)
            showToast("Đã thêm vào Lịch nội bộ ProjectHub")
        }
    }

    public func pushMilestoneToCalendar(_ milestone: Milestone, target: CalendarSource? = nil) async {
        let projectName = project(for: milestone.projectId)?.name ?? "ProjectHub"
        let title = "🏁 [\(projectName)] \(milestone.title)"

        let resolvedTarget: CalendarSource
        if let target {
            resolvedTarget = target
        } else if googleService.isSignedIn() && !oauthSettings.googleClientId.isEmpty {
            resolvedTarget = .googleCalendar
        } else {
            resolvedTarget = .local
        }

        switch resolvedTarget {
        case .googleCalendar:
            guard googleService.isSignedIn() && !oauthSettings.googleClientId.isEmpty else {
                showToast("Chưa đăng nhập Google Calendar trong mục Tích hợp.", isError: true)
                return
            }
            isSyncingCloud = true
            defer { isSyncingCloud = false }
            do {
                let created = try await googleService.createGoogleCalendarEvent(
                    clientId: oauthSettings.googleClientId,
                    clientSecret: oauthSettings.googleClientSecret,
                    projectId: milestone.projectId,
                    title: title,
                    notes: milestone.details,
                    startDate: milestone.dueDate,
                    endDate: milestone.dueDate.addingTimeInterval(3600),
                    isAllDay: true
                )
                saveCalendarEvent(created)
                var updated = milestone
                updated.calendarEventId = created.externalId
                saveMilestone(updated)
                showToast("Đã đẩy mốc quan trọng lên Google Calendar")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }

        case .appleCalendar:
            isSyncingCloud = true
            defer { isSyncingCloud = false }
            do {
                let created = try await AppleCalendarService.createEvent(
                    projectId: milestone.projectId,
                    title: title,
                    notes: milestone.details,
                    startDate: milestone.dueDate,
                    endDate: milestone.dueDate.addingTimeInterval(3600),
                    isAllDay: true
                )
                saveCalendarEvent(created)
                var updated = milestone
                updated.calendarEventId = created.externalId
                saveMilestone(updated)
                showToast("Đã đẩy mốc quan trọng lên Apple Calendar")
            } catch {
                showToast(error.localizedDescription, isError: true)
            }

        case .local:
            let localEvent = CalendarEventRecord(
                projectId: milestone.projectId,
                source: .local,
                title: title,
                notes: milestone.details,
                startDate: milestone.dueDate,
                endDate: milestone.dueDate.addingTimeInterval(3600),
                isAllDay: true
            )
            saveCalendarEvent(localEvent)
            var updated = milestone
            updated.calendarEventId = localEvent.id.uuidString
            saveMilestone(updated)
            showToast("Đã thêm mốc quan trọng vào Lịch nội bộ")
        }
    }

    // MARK: - Settings & OAuth Integrations

    public func saveOAuthSettings(_ settings: OAuthSettings, silent: Bool = false) {
        do {
            try database.saveOAuthSettings(settings)
            self.oauthSettings = settings
            systemCache.refreshRecentOneDriveBackups(customFolder: settings.preferredBackupFolder)
            if !silent {
                showToast("Đã lưu cấu hình tích hợp")
            }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func signInOneDrive() async {
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let token = try await oneDriveService.signIn(
                clientId: oauthSettings.microsoftClientId,
                tenantId: oauthSettings.microsoftTenantId
            )
            self.oneDriveToken = token
            showToast("Đã đăng nhập OneDrive (\(token.accountEmail ?? token.accountName ?? "OK"))")
            await refreshOneDriveCloudItems()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func signOutOneDrive() {
        try? oneDriveService.signOut()
        oneDriveToken = nil
        oneDriveRemoteItems = []
        showToast("Đã đăng xuất Microsoft OneDrive Cloud")
    }

    public func refreshOneDriveCloudItems(folderId: String? = nil, query: String? = nil) async {
        guard oneDriveService.isCloudSignedIn() else { return }
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            if let q = query, !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                oneDriveRemoteItems = try await oneDriveService.searchCloudItems(
                    clientId: oauthSettings.microsoftClientId,
                    tenantId: oauthSettings.microsoftTenantId,
                    query: q
                )
            } else {
                oneDriveRemoteItems = try await oneDriveService.listCloudItems(
                    clientId: oauthSettings.microsoftClientId,
                    tenantId: oauthSettings.microsoftTenantId,
                    folderId: folderId
                )
            }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func signInGoogle() async {
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let token = try await googleService.signIn(
                clientId: oauthSettings.googleClientId,
                clientSecret: oauthSettings.googleClientSecret
            )
            self.googleToken = token
            showToast("Đã kết nối Google (\(token.accountEmail ?? "OK"))")
            await syncGoogleCalendar()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func signOutGoogle() {
        try? googleService.signOut()
        googleToken = nil
        googleDriveRemoteItems = []
        showToast("Đã đăng xuất Google")
    }

    public func syncGoogleCalendar() async {
        guard googleService.isSignedIn() else {
            showToast("Vui lòng đăng nhập Google trước khi đồng bộ lịch.", isError: true)
            return
        }
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let fetched = try await googleService.fetchUpcomingCalendarEvents(
                clientId: oauthSettings.googleClientId,
                clientSecret: oauthSettings.googleClientSecret,
                daysAhead: 45
            )
            try database.upsertExternalCalendarEvents(fetched, source: .googleCalendar)
            calendarEvents = try database.fetchCalendarEvents()
            rebuildCalendarIndex()
            showToast("Đã đồng bộ \(fetched.count) sự kiện từ Google Calendar")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func syncAppleCalendar() async {
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            let fetched = try await AppleCalendarService.fetchUpcomingEvents(daysAhead: 45)
            try database.upsertExternalCalendarEvents(fetched, source: .appleCalendar)
            calendarEvents = try database.fetchCalendarEvents()
            rebuildCalendarIndex()
            showToast("Đã đồng bộ \(fetched.count) sự kiện từ Apple Calendar")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func refreshGoogleDriveFiles(query: String? = nil) async {
        guard googleService.isSignedIn() else { return }
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        do {
            googleDriveRemoteItems = try await googleService.listDriveFiles(
                clientId: oauthSettings.googleClientId,
                clientSecret: oauthSettings.googleClientSecret,
                query: query
            )
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Backup & Restore (Zero Main-Thread Disk I/O + Auto-Backup + Safety Pre-Restore)

    public func backupDirectoryURL() -> URL? {
        let custom = oauthSettings.preferredBackupFolder.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        guard let root = localOneDriveRoots.first else { return nil }
        return root.appendingPathComponent("ProjectHub-Backups", isDirectory: true)
    }

    public func runAutoBackupIfNeeded() {
        guard oauthSettings.autoBackupToOneDrive,
              let backupDir = backupDirectoryURL() else { return }

        if let last = oauthSettings.lastAutoBackupAt,
           Date().timeIntervalSince(last) < 12 * 3600 {
            return
        }

        let stamp = Self.fileStamp()
        let dest = backupDir.appendingPathComponent("projecthub-auto-\(stamp).sqlite")
        let db = self.database
        let customFolder = oauthSettings.preferredBackupFolder

        Task.detached(priority: .utility) {
            do {
                try db.backup(to: dest)
                SQLiteDatabase.pruneBackups(in: backupDir, prefix: "projecthub-auto-", keepLatest: 15)
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    var updated = self.oauthSettings
                    updated.lastAutoBackupAt = Date()
                    self.saveOAuthSettings(updated, silent: true)
                    self.appendActivity(projectId: nil, action: "Tự sao lưu", detail: "Sao lưu tự động: \(dest.lastPathComponent)")
                    self.systemCache.refreshRecentOneDriveBackups(customFolder: customFolder)
                }
            } catch {
                // Silent failure for background auto-backup to avoid interrupting startup
            }
        }
    }

    public func backupToLocalOneDrive() {
        guard let backupDir = backupDirectoryURL() else {
            showToast("Không tìm thấy thư mục OneDrive hoặc thư mục sao lưu. Hãy chọn thư mục trong Tích hợp hoặc dùng Lưu ra Finder.", isError: true)
            return
        }
        let stamp = Self.fileStamp()
        let dest = backupDir.appendingPathComponent("projecthub-\(stamp).sqlite")
        let db = self.database
        let customFolder = oauthSettings.preferredBackupFolder
        Task.detached(priority: .userInitiated) {
            do {
                try db.backup(to: dest)
                SQLiteDatabase.pruneBackups(in: backupDir, prefix: "projecthub-", keepLatest: 25)
                await MainActor.run { [weak self] in
                    self?.appendActivity(projectId: nil, action: "Sao lưu", detail: "Backup SQLite: \(dest.lastPathComponent)")
                    self?.systemCache.refreshRecentOneDriveBackups(customFolder: customFolder)
                    self?.showToast("Đã sao lưu SQLite (\(dest.lastPathComponent))")
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.showToast(error.localizedDescription, isError: true)
                }
            }
        }
    }

    public func backupToFinder() {
        let defaultName = "projecthub-\(Self.fileStamp()).sqlite"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .data,
            initialDirectory: backupDirectoryURL()
        ) else { return }
        let db = self.database
        Task.detached(priority: .userInitiated) {
            do {
                try db.backup(to: url)
                await MainActor.run { [weak self] in
                    self?.showToast("Đã sao lưu SQLite tới \(url.lastPathComponent)")
                }
            } catch {
                await MainActor.run { [weak self] in
                    self?.showToast(error.localizedDescription, isError: true)
                }
            }
        }
    }

    public func backupToOneDriveCloud() async {
        guard oneDriveService.isCloudSignedIn() else {
            showToast("Chưa đăng nhập OneDrive Cloud API.", isError: true)
            return
        }
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("projecthub-\(Self.fileStamp()).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        do {
            try database.backup(to: tempURL)
            let data = try Data(contentsOf: tempURL)
            _ = try await oneDriveService.uploadFileToCloud(
                clientId: oauthSettings.microsoftClientId,
                tenantId: oauthSettings.microsoftTenantId,
                folderPath: "ProjectHub-Backups",
                fileName: tempURL.lastPathComponent,
                data: data
            )
            showToast("Đã tải bản sao lưu SQLite lên OneDrive Cloud")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func backupToGoogleDrive() async {
        guard googleService.isSignedIn() else {
            showToast("Chưa đăng nhập Google.", isError: true)
            return
        }
        isSyncingCloud = true
        defer { isSyncingCloud = false }
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("projecthub-\(Self.fileStamp()).sqlite")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        do {
            try database.backup(to: tempURL)
            let data = try Data(contentsOf: tempURL)
            _ = try await googleService.uploadFileToDrive(
                clientId: oauthSettings.googleClientId,
                clientSecret: oauthSettings.googleClientSecret,
                fileName: tempURL.lastPathComponent,
                mimeType: "application/vnd.sqlite3",
                fileData: data
            )
            showToast("Đã tải bản sao lưu SQLite lên Google Drive")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func exportJSONSnapshot() {
        let defaultName = "projecthub-snapshot-\(Self.fileStamp()).json"
        guard let url = MacOSBridge.pickSaveURL(defaultName: defaultName, contentType: .json) else { return }
        do {
            let data = try database.exportSnapshotJSON()
            try data.write(to: url)
            showToast("Đã xuất toàn bộ dữ liệu ra \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    private func createPreRestoreSafetyBackup() {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        let safetyDir = appSupport.appendingPathComponent("ProjectHub/SafetyBackups", isDirectory: true)
        let safetyURL = safetyDir.appendingPathComponent("pre-restore-\(Self.fileStamp()).sqlite")
        try? database.backup(to: safetyURL)
        SQLiteDatabase.pruneBackups(in: safetyDir, prefix: "pre-restore-", keepLatest: 5)
    }

    public func restoreFromBackupURL(_ url: URL) {
        do {
            createPreRestoreSafetyBackup()
            try database.restore(from: url)
            activeTimer = nil
            reloadAll()
            showToast("Đã khôi phục dữ liệu từ \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func restoreFromSQLiteFile() {
        guard let url = MacOSBridge.pickSQLiteFileForRestore(initialDirectory: backupDirectoryURL()) else { return }
        restoreFromBackupURL(url)
    }

    public func deleteBackupFile(_ info: BackupFileInfo) {
        do {
            try FileManager.default.removeItem(at: info.url)
            systemCache.refreshRecentOneDriveBackups(customFolder: oauthSettings.preferredBackupFolder)
            showToast("Đã xóa bản sao lưu \(info.fileName)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func importJSONSnapshot(replaceExisting: Bool = true) {
        guard let url = MacOSBridge.pickJSONFileForImport() else { return }
        do {
            let data = try Data(contentsOf: url)
            createPreRestoreSafetyBackup()
            let counts = try database.importSnapshotJSON(data, replaceExisting: replaceExisting)
            activeTimer = nil
            reloadAll()
            appendActivity(projectId: nil, action: "Nhập dữ liệu", detail: "Nhập JSON (\(counts.projects) dự án, \(counts.tasks) việc)")
            showToast("Đã nhập \(counts.projects) dự án và \(counts.tasks) công việc từ JSON")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Reporting

    public func buildReportBundle(projectId: UUID? = nil, onlyActiveProjects: Bool = false, extraNote: String = "") -> ReportBundle {
        let targetProjects: [Project]
        let title: String
        if let projectId, let p = project(for: projectId) {
            targetProjects = [p]
            title = "Báo cáo Dự án: \(p.name)"
        } else if onlyActiveProjects {
            targetProjects = projects.filter { $0.status == .active || $0.status == .planning }
            title = "Báo cáo Dự án Đang thực hiện"
        } else {
            targetProjects = projects
            title = "Báo cáo Tổng hợp Danh mục Dự án"
        }

        let metricsList = targetProjects.map { metrics(for: $0) }
        var tasksMap: [UUID: [TaskItem]] = [:]
        var msMap: [UUID: [Milestone]] = [:]
        var scMap: [UUID: [FinderShortcut]] = [:]
        var clMap: [UUID: [CloudLink]] = [:]

        for p in targetProjects {
            tasksMap[p.id] = tasks(for: p.id)
            msMap[p.id] = milestones(for: p.id)
            scMap[p.id] = shortcuts(for: p.id)
            clMap[p.id] = cloudLinks(for: p.id)
        }

        let reportAuthor: ReportAuthor?
        if userProfile.includeAuthorInReports, !userProfile.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            reportAuthor = ReportAuthor(
                displayName: userProfile.displayName,
                roleTitle: userProfile.roleTitle,
                organization: userProfile.organization,
                email: userProfile.email,
                avatarImageData: userProfile.avatarKind == .photo ? userProfile.avatarImageData : nil,
                accentColorHex: resolvedAccentHex
            )
        } else {
            reportAuthor = nil
        }

        return ReportBundle(
            title: title,
            projects: metricsList,
            tasksByProject: tasksMap,
            subtasksByTask: subtasksByTask,
            milestonesByProject: msMap,
            shortcutsByProject: scMap,
            cloudLinksByProject: clMap,
            extraSummaryNote: extraNote,
            author: reportAuthor
        )
    }

    public func exportPDFReport(projectId: UUID? = nil, onlyActiveProjects: Bool = false, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, onlyActiveProjects: onlyActiveProjects, extraNote: extraNote)
        let defaultName = "BaoCao-\(Self.fileStamp()).pdf"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .pdf,
            initialDirectory: localOneDriveRoots.first
        ) else { return }
        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        do {
            try pdfData.write(to: url)
            showToast("Đã xuất báo cáo PDF: \(url.lastPathComponent)")
            NSWorkspace.shared.open(url)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func exportMarkdownReport(projectId: UUID? = nil, onlyActiveProjects: Bool = false, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, onlyActiveProjects: onlyActiveProjects, extraNote: extraNote)
        let md = ReportGenerator.generateMarkdown(bundle: bundle)
        let defaultName = "BaoCao-\(Self.fileStamp()).md"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .plainText,
            initialDirectory: localOneDriveRoots.first
        ) else { return }
        do {
            try md.write(to: url, atomically: true, encoding: .utf8)
            showToast("Đã xuất báo cáo Markdown: \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func exportCSVReport(projectId: UUID? = nil, onlyActiveProjects: Bool = false, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, onlyActiveProjects: onlyActiveProjects, extraNote: extraNote)
        let csvData = ReportGenerator.generateCSV(bundle: bundle)
        let defaultName = "BaoCao-\(Self.fileStamp()).csv"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .commaSeparatedText,
            initialDirectory: localOneDriveRoots.first
        ) else { return }
        do {
            try csvData.write(to: url)
            showToast("Đã xuất bảng CSV (chuẩn Excel tiếng Việt): \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func uploadPDFReportToOneDrive(projectId: UUID? = nil, onlyActiveProjects: Bool = false, extraNote: String = "") async {
        let bundle = buildReportBundle(projectId: projectId, onlyActiveProjects: onlyActiveProjects, extraNote: extraNote)
        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        let fileName = "BaoCao-\(Self.fileStamp()).pdf"

        if oneDriveService.isCloudSignedIn() {
            isSyncingCloud = true
            defer { isSyncingCloud = false }
            do {
                _ = try await oneDriveService.uploadFileToCloud(
                    clientId: oauthSettings.microsoftClientId,
                    tenantId: oauthSettings.microsoftTenantId,
                    folderPath: "ProjectHub-Reports",
                    fileName: fileName,
                    data: pdfData
                )
                showToast("Đã tải báo cáo \(fileName) lên OneDrive Cloud")
                return
            } catch {
                showToast(error.localizedDescription, isError: true)
                return
            }
        }

        if let root = localOneDriveRoots.first {
            let reportsDir = root.appendingPathComponent("ProjectHub-Reports", isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: reportsDir, withIntermediateDirectories: true)
                let dest = reportsDir.appendingPathComponent(fileName)
                try pdfData.write(to: dest)
                showToast("Đã lưu báo cáo vào OneDrive Local (\(fileName))")
                NSWorkspace.shared.activateFileViewerSelecting([dest])
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        } else {
            showToast("Chưa có OneDrive Local hoặc tài khoản OneDrive Cloud.", isError: true)
        }
    }

    // MARK: - App Update Monitor (Local Bundle + GitHub Releases + macOS Notifications)

    public func startUpdateMonitor() {
        updateMonitorTask?.cancel()
        updateMonitorTask = Task { [weak self] in
            // Gentle startup delay so initial launch stays instantaneous
            try? await Task.sleep(for: .seconds(3))
            guard let self, !Task.isCancelled else { return }

            if self.oauthSettings.autoCheckUpdates {
                await self.checkForUpdates(userInitiated: false)
            }

            var ticksSinceRemoteCheck = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                guard self.oauthSettings.autoCheckUpdates else { continue }

                // Lightweight local .app bundle check every 15s (detects rebuilds immediately)
                if let snapshot = self.launchBundleSnapshot {
                    let localUpdate = await Task.detached(priority: .utility) {
                        UpdateService.detectLocalBundleUpdate(launched: snapshot)
                    }.value
                    if let localUpdate {
                        self.applyDetectedUpdate(localUpdate, notifySystem: true)
                    }
                }

                // Remote GitHub Releases check every 6 hours (1440 ticks * 15s)
                ticksSinceRemoteCheck += 1
                if ticksSinceRemoteCheck >= 1440 {
                    ticksSinceRemoteCheck = 0
                    await self.checkForUpdates(userInitiated: false)
                }
            }
        }
    }

    public func checkForUpdates(userInitiated: Bool) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }

        // 1. Check local .app bundle first (highest priority: ready for immediate 1-click relaunch)
        if let snapshot = launchBundleSnapshot {
            let localUpdate = await Task.detached(priority: .utility) {
                UpdateService.detectLocalBundleUpdate(launched: snapshot)
            }.value
            if let localUpdate {
                applyDetectedUpdate(localUpdate, notifySystem: !userInitiated)
                if userInitiated {
                    isUpdateSheetPresented = true
                }
                return
            }
        }

        // 2. Check GitHub Releases API
        let repo = oauthSettings.updateGitHubRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !repo.isEmpty else {
            if userInitiated {
                showToast("Chưa cấu hình GitHub repository trong mục Tích hợp.", isError: true)
            }
            return
        }

        do {
            let remoteUpdate = try await UpdateService.checkGitHubRelease(
                repo: repo,
                currentVersion: currentAppVersion,
                token: oauthSettings.updateGitHubToken
            )

            var updatedSettings = oauthSettings
            updatedSettings.lastUpdateCheckAt = Date()
            saveOAuthSettings(updatedSettings, silent: true)

            if let remoteUpdate {
                if !userInitiated && oauthSettings.skippedUpdateVersion == remoteUpdate.latestVersion {
                    lastUpdateCheckSummary = "Đã bỏ qua v\(remoteUpdate.latestVersion)"
                    return
                }
                applyDetectedUpdate(remoteUpdate, notifySystem: !userInitiated)
                if userInitiated {
                    isUpdateSheetPresented = true
                }
            } else {
                lastUpdateCheckSummary = "Đang dùng bản mới nhất (v\(currentAppVersion))"
                if availableUpdate?.source == .gitHubRelease {
                    availableUpdate = nil
                }
                if userInitiated {
                    showToast("ProjectHub v\(currentAppVersion) đang là phiên bản mới nhất.")
                }
            }
        } catch {
            lastUpdateCheckSummary = "Không kiểm tra được GitHub Releases"
            if userInitiated {
                showToast(error.localizedDescription, isError: true)
            }
        }
    }

    private func applyDetectedUpdate(_ update: AppUpdateInfo, notifySystem: Bool) {
        let isBrandNew = availableUpdate?.id != update.id
        availableUpdate = update
        lastUpdateCheckSummary = "Có bản mới: v\(update.latestVersion)"
        if isBrandNew {
            isUpdateBannerDismissed = false
        }

        if notifySystem && lastNotifiedUpdateId != update.id {
            lastNotifiedUpdateId = update.id
            UpdateService.postUpdateNotification(for: update)
            if update.source == .localBundle {
                showToast("Phát hiện bản build mới v\(update.latestVersion) — Bấm \"Khởi động lại ngay\" để cập nhật!")
            } else {
                showToast("Có phiên bản mới ProjectHub v\(update.latestVersion) trên GitHub!")
            }
        }
    }

    public func relaunchToApplyUpdate() {
        if activeTimer != nil {
            stopAndLogTimer()
        }
        UpdateService.relaunchApplication(bundleURL: availableUpdate?.localBundleURL)
    }

    public func openUpdateInBrowser(_ update: AppUpdateInfo) {
        guard let url = update.downloadURL ?? update.releaseURL else { return }
        NSWorkspace.shared.open(url)
    }

    public func skipUpdateVersion(_ update: AppUpdateInfo) {
        if update.source == .gitHubRelease {
            var updated = oauthSettings
            updated.skippedUpdateVersion = update.latestVersion
            saveOAuthSettings(updated, silent: true)
        }
        availableUpdate = nil
        isUpdateSheetPresented = false
        showToast("Đã bỏ qua thông báo cho phiên bản v\(update.latestVersion)")
    }

    public func dismissUpdateBanner() {
        isUpdateBannerDismissed = true
    }

    private static func fileStamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmm"
        return df.string(from: Date())
    }
}
