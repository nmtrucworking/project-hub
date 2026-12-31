import Foundation

// MARK: - Enums

public enum ProjectStatus: String, CaseIterable, Codable, Sendable, Identifiable {
    case planning
    case active
    case paused
    case completed
    case archived

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .planning: return "Lên kế hoạch"
        case .active: return "Đang thực hiện"
        case .paused: return "Tạm dừng"
        case .completed: return "Hoàn thành"
        case .archived: return "Lưu trữ"
        }
    }

    public var systemImage: String {
        switch self {
        case .planning: return "doc.text.magnifyingglass"
        case .active: return "bolt.circle.fill"
        case .paused: return "pause.circle.fill"
        case .completed: return "checkmark.seal.fill"
        case .archived: return "archivebox.fill"
        }
    }
}

public enum PriorityLevel: String, CaseIterable, Codable, Sendable, Identifiable {
    case low
    case medium
    case high
    case urgent

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .low: return "Thấp"
        case .medium: return "Trung bình"
        case .high: return "Cao"
        case .urgent: return "Khẩn cấp"
        }
    }

    public var sortRank: Int {
        switch self {
        case .urgent: return 4
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        }
    }
}

public enum TaskStatus: String, CaseIterable, Codable, Sendable, Identifiable {
    case todo
    case inProgress
    case review
    case done

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .todo: return "Cần làm"
        case .inProgress: return "Đang làm"
        case .review: return "Chờ duyệt"
        case .done: return "Hoàn thành"
        }
    }

    public var systemImage: String {
        switch self {
        case .todo: return "circle"
        case .inProgress: return "play.circle.fill"
        case .review: return "eye.circle.fill"
        case .done: return "checkmark.circle.fill"
        }
    }
}

public enum ShortcutKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case folder
    case file
    case oneDriveLocal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .folder: return "Thư mục Finder"
        case .file: return "Tệp Finder"
        case .oneDriveLocal: return "OneDrive Local"
        }
    }
}

public enum LauncherKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case macApp
    case webURL
    case shellCommand

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .macApp: return "Ứng dụng macOS"
        case .webURL: return "Liên kết Web"
        case .shellCommand: return "Lệnh Terminal"
        }
    }
}

public enum CloudProvider: String, CaseIterable, Codable, Sendable, Identifiable {
    case oneDrive
    case googleDrive
    case web
    case notion

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .oneDrive: return "OneDrive"
        case .googleDrive: return "Google Drive"
        case .web: return "Web / Tài liệu"
        case .notion: return "Notion cũ"
        }
    }

    public var systemImage: String {
        switch self {
        case .oneDrive: return "icloud.fill"
        case .googleDrive: return "externaldrive.badge.icloud"
        case .web: return "globe"
        case .notion: return "doc.richtext"
        }
    }
}

public enum CalendarSource: String, CaseIterable, Codable, Sendable, Identifiable {
    case local
    case googleCalendar
    case appleCalendar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .local: return "Nội bộ ProjectHub"
        case .googleCalendar: return "Google Calendar"
        case .appleCalendar: return "Apple Calendar"
        }
    }
}

// MARK: - Domain Models

public struct Project: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var code: String
    public var summary: String
    public var notes: String
    public var status: ProjectStatus
    public var priority: PriorityLevel
    public var colorHex: String
    public var iconName: String
    public var clientOrOwner: String
    public var startDate: Date?
    public var dueDate: Date?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        code: String = "",
        summary: String = "",
        notes: String = "",
        status: ProjectStatus = .active,
        priority: PriorityLevel = .medium,
        colorHex: String = "#2563EB",
        iconName: String = "folder.fill",
        clientOrOwner: String = "",
        startDate: Date? = Date(),
        dueDate: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.code = code
        self.summary = summary
        self.notes = notes
        self.status = status
        self.priority = priority
        self.colorHex = colorHex
        self.iconName = iconName
        self.clientOrOwner = clientOrOwner
        self.startDate = startDate
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct TaskItem: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID
    public var title: String
    public var details: String
    public var status: TaskStatus
    public var priority: PriorityLevel
    public var tags: String
    public var dueDate: Date?
    public var estimatedHours: Double
    public var actualHours: Double
    public var sortOrder: Int
    public var calendarEventId: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID,
        title: String,
        details: String = "",
        status: TaskStatus = .todo,
        priority: PriorityLevel = .medium,
        tags: String = "",
        dueDate: Date? = nil,
        estimatedHours: Double = 0,
        actualHours: Double = 0,
        sortOrder: Int = 0,
        calendarEventId: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.title = title
        self.details = details
        self.status = status
        self.priority = priority
        self.tags = tags
        self.dueDate = dueDate
        self.estimatedHours = estimatedHours
        self.actualHours = actualHours
        self.sortOrder = sortOrder
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isOverdue: Bool {
        guard status != .done, let due = dueDate else { return false }
        return due < Calendar.current.startOfDay(for: Date())
    }

    public var tagList: [String] {
        tags.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

public struct Milestone: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID
    public var title: String
    public var details: String
    public var dueDate: Date
    public var isCompleted: Bool
    public var calendarEventId: String?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID,
        title: String,
        details: String = "",
        dueDate: Date,
        isCompleted: Bool = false,
        calendarEventId: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.title = title
        self.details = details
        self.dueDate = dueDate
        self.isCompleted = isCompleted
        self.calendarEventId = calendarEventId
        self.createdAt = createdAt
    }
}

public struct FinderShortcut: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID
    public var label: String
    public var path: String
    public var bookmarkData: Data?
    public var kind: ShortcutKind
    public var category: String
    public var openWithAppPath: String?
    public var autoLaunch: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID,
        label: String,
        path: String,
        bookmarkData: Data? = nil,
        kind: ShortcutKind = .folder,
        category: String = "Tài liệu",
        openWithAppPath: String? = nil,
        autoLaunch: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.label = label
        self.path = path
        self.bookmarkData = bookmarkData
        self.kind = kind
        self.category = category
        self.openWithAppPath = openWithAppPath
        self.autoLaunch = autoLaunch
        self.createdAt = createdAt
    }
}

public struct AppLauncher: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID
    public var label: String
    public var appPath: String
    public var targetPath: String?
    public var arguments: String
    public var kind: LauncherKind
    public var autoLaunch: Bool
    public var sortOrder: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID,
        label: String,
        appPath: String,
        targetPath: String? = nil,
        arguments: String = "",
        kind: LauncherKind = .macApp,
        autoLaunch: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.label = label
        self.appPath = appPath
        self.targetPath = targetPath
        self.arguments = arguments
        self.kind = kind
        self.autoLaunch = autoLaunch
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

public struct CloudLink: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID
    public var provider: CloudProvider
    public var title: String
    public var remoteId: String?
    public var webURL: String
    public var localPath: String?
    public var mimeType: String?
    public var notes: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID,
        provider: CloudProvider,
        title: String,
        remoteId: String? = nil,
        webURL: String,
        localPath: String? = nil,
        mimeType: String? = nil,
        notes: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.provider = provider
        self.title = title
        self.remoteId = remoteId
        self.webURL = webURL
        self.localPath = localPath
        self.mimeType = mimeType
        self.notes = notes
        self.createdAt = createdAt
    }
}

public struct CalendarEventRecord: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID?
    public var externalId: String?
    public var source: CalendarSource
    public var title: String
    public var notes: String
    public var startDate: Date
    public var endDate: Date
    public var locationOrLink: String
    public var isAllDay: Bool
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID? = nil,
        externalId: String? = nil,
        source: CalendarSource = .local,
        title: String,
        notes: String = "",
        startDate: Date,
        endDate: Date,
        locationOrLink: String = "",
        isAllDay: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.externalId = externalId
        self.source = source
        self.title = title
        self.notes = notes
        self.startDate = startDate
        self.endDate = endDate
        self.locationOrLink = locationOrLink
        self.isAllDay = isAllDay
        self.createdAt = createdAt
    }
}

public struct ActivityLog: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var projectId: UUID?
    public var action: String
    public var detail: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        projectId: UUID? = nil,
        action: String,
        detail: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.projectId = projectId
        self.action = action
        self.detail = detail
        self.createdAt = createdAt
    }
}

// MARK: - Analytics & Integration DTOs

public struct ProjectMetrics: Sendable, Hashable {
    public var project: Project
    public var totalTasks: Int
    public var todoCount: Int
    public var inProgressCount: Int
    public var reviewCount: Int
    public var doneCount: Int
    public var overdueCount: Int
    public var totalEstimatedHours: Double
    public var totalActualHours: Double
    public var completedMilestones: Int
    public var totalMilestones: Int
    public var shortcutCount: Int
    public var launcherCount: Int
    public var cloudLinkCount: Int

    public var completionRate: Double {
        guard totalTasks > 0 else {
            return project.status == .completed ? 1.0 : 0.0
        }
        return Double(doneCount) / Double(totalTasks)
    }

    public var completionPercentage: Int {
        Int((completionRate * 100).rounded())
    }

    public init(
        project: Project,
        tasks: [TaskItem],
        milestones: [Milestone],
        shortcuts: [FinderShortcut],
        launchers: [AppLauncher],
        cloudLinks: [CloudLink]
    ) {
        self.project = project
        self.totalTasks = tasks.count
        self.todoCount = tasks.filter { $0.status == .todo }.count
        self.inProgressCount = tasks.filter { $0.status == .inProgress }.count
        self.reviewCount = tasks.filter { $0.status == .review }.count
        self.doneCount = tasks.filter { $0.status == .done }.count
        self.overdueCount = tasks.filter { $0.isOverdue }.count
        self.totalEstimatedHours = tasks.reduce(0) { $0 + $1.estimatedHours }
        self.totalActualHours = tasks.reduce(0) { $0 + $1.actualHours }
        self.completedMilestones = milestones.filter(\.isCompleted).count
        self.totalMilestones = milestones.count
        self.shortcutCount = shortcuts.count
        self.launcherCount = launchers.count
        self.cloudLinkCount = cloudLinks.count
    }
}

public struct RemoteFileItem: Identifiable, Hashable, Sendable {
    public var id: String
    public var provider: CloudProvider
    public var name: String
    public var isFolder: Bool
    public var webURL: String
    public var localPath: String?
    public var sizeBytes: Int64?
    public var modifiedAt: Date?
    public var mimeType: String?

    public init(
        id: String,
        provider: CloudProvider,
        name: String,
        isFolder: Bool,
        webURL: String,
        localPath: String? = nil,
        sizeBytes: Int64? = nil,
        modifiedAt: Date? = nil,
        mimeType: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.name = name
        self.isFolder = isFolder
        self.webURL = webURL
        self.localPath = localPath
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
        self.mimeType = mimeType
    }
}

public struct OAuthSettings: Codable, Sendable, Equatable {
    public var microsoftClientId: String
    public var microsoftTenantId: String
    public var googleClientId: String
    public var googleClientSecret: String
    public var preferredBackupFolder: String
    public var autoBackupToOneDrive: Bool

    public init(
        microsoftClientId: String = "",
        microsoftTenantId: String = "common",
        googleClientId: String = "",
        googleClientSecret: String = "",
        preferredBackupFolder: String = "",
        autoBackupToOneDrive: Bool = true
    ) {
        self.microsoftClientId = microsoftClientId
        self.microsoftTenantId = microsoftTenantId
        self.googleClientId = googleClientId
        self.googleClientSecret = googleClientSecret
        self.preferredBackupFolder = preferredBackupFolder
        self.autoBackupToOneDrive = autoBackupToOneDrive
    }
}
