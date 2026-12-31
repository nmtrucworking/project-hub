import AppKit
import Foundation
import Observation
import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

public enum SidebarSection: Hashable, Sendable {
    case dashboard
    case calendar
    case reports
    case integrations
    case project(UUID)
}

public struct ToastBanner: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let message: String
    public let isError: Bool

    public init(message: String, isError: Bool = false) {
        self.message = message
        self.isError = isError
    }
}

@MainActor
@Observable
public final class AppStore {
    public let database: SQLiteDatabase
    public let oneDriveService: OneDriveService
    public let googleService: GoogleService

    public var projects: [Project] = []
    public var tasks: [TaskItem] = []
    public var milestones: [Milestone] = []
    public var shortcuts: [FinderShortcut] = []
    public var launchers: [AppLauncher] = []
    public var cloudLinks: [CloudLink] = []
    public var calendarEvents: [CalendarEventRecord] = []
    public var activityLogs: [ActivityLog] = []
    public var oauthSettings: OAuthSettings = OAuthSettings()

    public var selectedSection: SidebarSection? = .dashboard
    public var isCommandPalettePresented: Bool = false
    public var isNewProjectSheetPresented: Bool = false
    public var toast: ToastBanner?

    public var installedApps: [InstalledAppInfo] = []
    public var localOneDriveRoots: [URL] = []

    public var oneDriveToken: OAuthTokenBundle?
    public var googleToken: OAuthTokenBundle?
    public var isSyncingCloud: Bool = false
    public var oneDriveRemoteItems: [RemoteFileItem] = []
    public var googleDriveRemoteItems: [RemoteFileItem] = []

    private var toastDismissTask: Task<Void, Never>?

    public init() {
        let db: SQLiteDatabase
        do {
            let dbURL = try SQLiteDatabase.defaultDatabaseURL()
            let opened = try SQLiteDatabase(path: dbURL.path)
            try SampleDataSeeder.seedIfEmpty(database: opened)
            db = opened
        } catch {
            // Fallback in-memory if disk fails unexpectedly
            db = try! SQLiteDatabase(path: ":memory:")
        }
        self.database = db
        self.oneDriveService = OneDriveService()
        self.googleService = GoogleService()
        self.installedApps = MacOSBridge.discoverInstalledApplications()
        self.localOneDriveRoots = MacOSBridge.discoverLocalOneDriveRoots()
        self.oneDriveToken = oneDriveService.currentToken()
        self.googleToken = googleService.currentToken()
        reloadAll()
    }

    public func reloadAll() {
        do {
            projects = try database.fetchProjects()
            tasks = try database.fetchTasks()
            milestones = try database.fetchMilestones()
            shortcuts = try database.fetchFinderShortcuts()
            launchers = try database.fetchAppLaunchers()
            cloudLinks = try database.fetchCloudLinks()
            calendarEvents = try database.fetchCalendarEvents()
            activityLogs = try database.fetchRecentActivity(limit: 40)
            oauthSettings = try database.loadOAuthSettings()
            localOneDriveRoots = MacOSBridge.discoverLocalOneDriveRoots()
        } catch {
            showToast("Lỗi tải dữ liệu: \(error.localizedDescription)", isError: true)
        }
    }

    public func showToast(_ message: String, isError: Bool = false) {
        toastDismissTask?.cancel()
        toast = ToastBanner(message: message, isError: isError)
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: - Queries & Metrics

    public func project(for id: UUID) -> Project? {
        projects.first { $0.id == id }
    }

    public func tasks(for projectId: UUID) -> [TaskItem] {
        tasks.filter { $0.projectId == projectId }
    }

    public func milestones(for projectId: UUID) -> [Milestone] {
        milestones.filter { $0.projectId == projectId }
    }

    public func shortcuts(for projectId: UUID) -> [FinderShortcut] {
        shortcuts.filter { $0.projectId == projectId }
    }

    public func launchers(for projectId: UUID) -> [AppLauncher] {
        launchers.filter { $0.projectId == projectId }
    }

    public func cloudLinks(for projectId: UUID) -> [CloudLink] {
        cloudLinks.filter { $0.projectId == projectId }
    }

    public func events(for projectId: UUID) -> [CalendarEventRecord] {
        calendarEvents.filter { $0.projectId == projectId }
    }

    public func metrics(for project: Project) -> ProjectMetrics {
        ProjectMetrics(
            project: project,
            tasks: tasks(for: project.id),
            milestones: milestones(for: project.id),
            shortcuts: shortcuts(for: project.id),
            launchers: launchers(for: project.id),
            cloudLinks: cloudLinks(for: project.id)
        )
    }

    public var allProjectMetrics: [ProjectMetrics] {
        projects.map { metrics(for: $0) }
    }

    // MARK: - Project CRUD

    public func saveProject(_ project: Project, selectAfterSave: Bool = false) {
        do {
            try database.saveProject(project)
            try database.logActivity(projectId: project.id, action: "Dự án", detail: "Lưu dự án \"\(project.name)\"")
            reloadAll()
            if selectAfterSave {
                selectedSection = .project(project.id)
            }
            showToast("Đã lưu dự án \(project.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteProject(_ project: Project) {
        do {
            try database.deleteProject(id: project.id)
            if selectedSection == .project(project.id) {
                selectedSection = .dashboard
            }
            reloadAll()
            showToast("Đã xóa dự án \(project.name)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Task CRUD

    public func saveTask(_ task: TaskItem) {
        do {
            try database.saveTask(task)
            try database.logActivity(projectId: task.projectId, action: "Công việc", detail: "Cập nhật: \(task.title) (\(task.status.displayName))")
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func updateTaskStatus(_ task: TaskItem, to status: TaskStatus) {
        var copy = task
        copy.status = status
        copy.updatedAt = Date()
        saveTask(copy)
    }

    public func deleteTask(_ task: TaskItem) {
        do {
            try database.deleteTask(id: task.id)
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Milestone CRUD

    public func saveMilestone(_ milestone: Milestone) {
        do {
            try database.saveMilestone(milestone)
            reloadAll()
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
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Finder Shortcuts

    public func addFinderShortcuts(urls: [URL], to projectId: UUID, category: String = "Tài liệu") {
        var added = 0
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
                added += 1
            } catch {
                showToast(error.localizedDescription, isError: true)
            }
        }
        if added > 0 {
            try? database.logActivity(projectId: projectId, action: "Finder", detail: "Đã gắn \(added) shortlink mới")
            reloadAll()
            showToast("Đã gắn \(added) shortlink Finder")
        }
    }

    public func saveFinderShortcut(_ shortcut: FinderShortcut) {
        do {
            try database.saveFinderShortcut(shortcut)
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteFinderShortcut(_ shortcut: FinderShortcut) {
        do {
            try database.deleteFinderShortcut(id: shortcut.id)
            reloadAll()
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
            try? database.saveFinderShortcut(updated)
            reloadAll()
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
        let resolved = MacOSBridge.resolveShortcut(shortcut)
        do {
            try MacOSBridge.openTerminal(at: resolved.url.path)
            showToast("Đã mở Terminal tại \(resolved.url.lastPathComponent)")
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

    // MARK: - App Launchers

    public func saveAppLauncher(_ launcher: AppLauncher) {
        do {
            try database.saveAppLauncher(launcher)
            try database.logActivity(projectId: launcher.projectId, action: "App Launcher", detail: "Lưu nút mở nhanh: \(launcher.label)")
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteAppLauncher(_ launcher: AppLauncher) {
        do {
            try database.deleteAppLauncher(id: launcher.id)
            reloadAll()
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

    public func launchWorkspace(for projectId: UUID) {
        let projLaunchers = launchers(for: projectId)
        let projShortcuts = shortcuts(for: projectId)
        let autoCount = projLaunchers.filter(\.autoLaunch).count + projShortcuts.filter(\.autoLaunch).count
        guard autoCount > 0 else {
            showToast("Hãy bật biểu tượng tia sét (Tự mở) trên các App hoặc Shortlink bạn muốn khởi chạy cùng lúc.", isError: false)
            return
        }
        let result = MacOSBridge.launchProjectWorkspace(launchers: projLaunchers, shortcuts: projShortcuts)
        if result.errors.isEmpty {
            showToast("Đã mở bộ công cụ gồm \(result.launchedCount) mục!")
        } else {
            showToast("Đã mở \(result.launchedCount) mục (\(result.errors.count) lỗi): \(result.errors.first ?? "")", isError: true)
        }
    }

    // MARK: - Cloud Links

    public func saveCloudLink(_ link: CloudLink) {
        do {
            try database.saveCloudLink(link)
            reloadAll()
            showToast("Đã gắn liên kết \(link.title)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteCloudLink(_ link: CloudLink) {
        do {
            try database.deleteCloudLink(id: link.id)
            reloadAll()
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
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func deleteCalendarEvent(_ event: CalendarEventRecord) {
        do {
            try database.deleteCalendarEvent(id: event.id)
            reloadAll()
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func pushTaskDeadlineToCalendar(_ task: TaskItem) async {
        let due = task.dueDate ?? Date().addingTimeInterval(3600)
        let projectName = project(for: task.projectId)?.name ?? "ProjectHub"
        let title = "[\(projectName)] \(task.title)"

        if googleService.isSignedIn() && !oauthSettings.googleClientId.isEmpty {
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
                try database.saveCalendarEvent(created)
                var updatedTask = task
                updatedTask.calendarEventId = created.externalId
                try database.saveTask(updatedTask)
                reloadAll()
                showToast("Đã đẩy deadline lên Google Calendar!")
                return
            } catch {
                showToast("Lỗi đẩy lên Google Calendar: \(error.localizedDescription)", isError: true)
                return
            }
        }

        // Fallback: save to local Calendar Hub (and offer Apple Calendar / Google sign-in)
        let localEvent = CalendarEventRecord(
            projectId: task.projectId,
            source: .local,
            title: title,
            notes: task.details,
            startDate: due,
            endDate: due.addingTimeInterval(3600)
        )
        saveCalendarEvent(localEvent)
        showToast("Đã thêm vào Lịch nội bộ. Kết nối Google Calendar ở mục Tích hợp để đồng bộ tự động.")
    }

    // MARK: - Settings & OAuth Integrations

    public func saveOAuthSettings(_ settings: OAuthSettings) {
        do {
            try database.saveOAuthSettings(settings)
            self.oauthSettings = settings
            showToast("Đã lưu cấu hình tích hợp")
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
            reloadAll()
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
            reloadAll()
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

    // MARK: - Backup & Restore

    public func backupToLocalOneDrive() {
        guard let backupDir = MacOSBridge.defaultOneDriveBackupDirectory() else {
            showToast("Không tìm thấy thư mục OneDrive cục bộ. Hãy dùng Sao lưu ra Finder.", isError: true)
            return
        }
        let stamp = Self.fileStamp()
        let dest = backupDir.appendingPathComponent("projecthub-\(stamp).sqlite")
        do {
            try database.backup(to: dest)
            try database.logActivity(projectId: nil, action: "Sao lưu", detail: "Backup SQLite vào OneDrive Local: \(dest.lastPathComponent)")
            reloadAll()
            showToast("Đã sao lưu SQLite vào OneDrive (\(dest.lastPathComponent))")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func backupToFinder() {
        let defaultName = "projecthub-\(Self.fileStamp()).sqlite"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .data,
            initialDirectory: MacOSBridge.defaultOneDriveBackupDirectory()
        ) else { return }
        do {
            try database.backup(to: url)
            showToast("Đã sao lưu SQLite tới \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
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
            showToast("Đã tải bản sao lưu SQLite lên OneDrive Cloud!")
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
            showToast("Đã tải bản sao lưu SQLite lên Google Drive!")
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

    public func restoreFromSQLiteFile() {
        guard let url = MacOSBridge.pickSQLiteFileForRestore() else { return }
        do {
            try database.restore(from: url)
            reloadAll()
            showToast("Đã khôi phục dữ liệu từ \(url.lastPathComponent)")
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    // MARK: - Reporting

    public func buildReportBundle(projectId: UUID? = nil, extraNote: String = "") -> ReportBundle {
        let targetProjects: [Project]
        let title: String
        if let projectId, let p = project(for: projectId) {
            targetProjects = [p]
            title = "Báo cáo Dự án: \(p.name)"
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

        return ReportBundle(
            title: title,
            projects: metricsList,
            tasksByProject: tasksMap,
            milestonesByProject: msMap,
            shortcutsByProject: scMap,
            cloudLinksByProject: clMap,
            extraSummaryNote: extraNote
        )
    }

    public func exportPDFReport(projectId: UUID? = nil, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, extraNote: extraNote)
        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        let defaultName = "BaoCao-\(Self.fileStamp()).pdf"
        guard let url = MacOSBridge.pickSaveURL(
            defaultName: defaultName,
            contentType: .pdf,
            initialDirectory: localOneDriveRoots.first
        ) else { return }
        do {
            try pdfData.write(to: url)
            showToast("Đã xuất báo cáo PDF: \(url.lastPathComponent)")
            NSWorkspace.shared.open(url)
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    public func exportMarkdownReport(projectId: UUID? = nil, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, extraNote: extraNote)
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

    public func exportCSVReport(projectId: UUID? = nil, extraNote: String = "") {
        let bundle = buildReportBundle(projectId: projectId, extraNote: extraNote)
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

    public func uploadPDFReportToOneDrive(projectId: UUID? = nil, extraNote: String = "") async {
        let bundle = buildReportBundle(projectId: projectId, extraNote: extraNote)
        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        let fileName = "BaoCao-\(Self.fileStamp()).pdf"

        // If cloud API signed in, upload via Graph; else save into local OneDrive synced folder!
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
                showToast("Đã tải báo cáo \(fileName) lên OneDrive Cloud!")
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

    private static func fileStamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmm"
        return df.string(from: Date())
    }
}
