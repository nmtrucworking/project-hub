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
    public var logoImageData: Data?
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
        logoImageData: Data? = nil,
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
        self.logoImageData = logoImageData
        self.clientOrOwner = clientOrOwner
        self.startDate = startDate
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, code, summary, notes, status, priority, colorHex, iconName, logoImageData
        case clientOrOwner, startDate, dueDate, createdAt, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        code = try c.decodeIfPresent(String.self, forKey: .code) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        status = try c.decodeIfPresent(ProjectStatus.self, forKey: .status) ?? .active
        priority = try c.decodeIfPresent(PriorityLevel.self, forKey: .priority) ?? .medium
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#2563EB"
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName) ?? "folder.fill"
        logoImageData = try c.decodeIfPresent(Data.self, forKey: .logoImageData)
        clientOrOwner = try c.decodeIfPresent(String.self, forKey: .clientOrOwner) ?? ""
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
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
        isOverdue(relativeTo: Calendar.current.startOfDay(for: Date()))
    }

    /// Zero-allocation overdue check for hot sort/filter loops using a precomputed `startOfToday`.
    public func isOverdue(relativeTo startOfToday: Date) -> Bool {
        guard status != .done, let due = dueDate else { return false }
        return due < startOfToday
    }

    public var tagList: [String] {
        tags.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

public struct TaskSubtask: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var taskId: UUID
    public var title: String
    public var isCompleted: Bool
    public var sortOrder: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        taskId: UUID,
        title: String,
        isCompleted: Bool = false,
        sortOrder: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.taskId = taskId
        self.title = title
        self.isCompleted = isCompleted
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }
}

public struct ActiveTaskTimer: Equatable, Sendable {
    public var taskId: UUID
    public var projectId: UUID
    public var startedAt: Date
    public var accumulatedSeconds: TimeInterval
    public var isPaused: Bool

    public init(
        taskId: UUID,
        projectId: UUID,
        startedAt: Date = Date(),
        accumulatedSeconds: TimeInterval = 0,
        isPaused: Bool = false
    ) {
        self.taskId = taskId
        self.projectId = projectId
        self.startedAt = startedAt
        self.accumulatedSeconds = accumulatedSeconds
        self.isPaused = isPaused
    }

    public func elapsedSeconds(at now: Date = Date()) -> TimeInterval {
        if isPaused {
            return max(0, accumulatedSeconds)
        }
        return max(0, accumulatedSeconds + now.timeIntervalSince(startedAt))
    }

    public func formattedElapsed(at now: Date = Date()) -> String {
        let total = Int(elapsedSeconds(at: now).rounded(.down))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

public struct BackupFileInfo: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let fileName: String
    public let sizeBytes: Int64
    public let modifiedAt: Date?

    public init(url: URL, fileName: String, sizeBytes: Int64, modifiedAt: Date?) {
        self.url = url
        self.fileName = fileName
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
    }

    public var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

public enum ProjectTemplate: String, CaseIterable, Identifiable, Sendable {
    case blank
    case software
    case operations
    case design
    case research

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .blank: return "Trống (Tự thiết lập)"
        case .software: return "Phát triển Phần mềm"
        case .operations: return "Vận hành & Báo cáo"
        case .design: return "Thiết kế & Nội dung"
        case .research: return "Nghiên cứu & Kế hoạch"
        }
    }

    public var subtitle: String {
        switch self {
        case .blank: return "Không tạo sẵn việc hay mốc mẫu"
        case .software: return "Kèm quy trình Spec → Build → QA → Release"
        case .operations: return "Kèm checklist tổng hợp số liệu, slide & phê duyệt"
        case .design: return "Kèm quy trình Brief → Concept → Review → Bàn giao"
        case .research: return "Kèm khung khảo sát, phân tích & đề xuất"
        }
    }

    public var defaultIcon: String {
        switch self {
        case .blank: return "square.grid.2x2.fill"
        case .software: return "laptopcomputer"
        case .operations: return "chart.bar.doc.horizontal.fill"
        case .design: return "square.3.layers.3d"
        case .research: return "doc.text.fill"
        }
    }

    public var defaultColorHex: String {
        switch self {
        case .blank: return "#2F66D0"
        case .software: return "#2F66D0"
        case .operations: return "#1F8A65"
        case .design: return "#5B5CE6"
        case .research: return "#C97A18"
        }
    }

    public var starterNotes: String {
        switch self {
        case .blank:
            return ""
        case .software:
            return """
            ## Mục tiêu & Phạm vi
            - Mô tả bài toán cần giải quyết và tiêu chí hoàn thành (Definition of Done).

            ## Kiến trúc & Tài nguyên
            - Repository / Branch chính:
            - Môi trường Staging / Production:

            ## Nhật ký quyết định kỹ thuật
            - [ ] Chốt thiết kế dữ liệu và API contract
            """
        case .operations:
            return """
            ## Mục tiêu kỳ báo cáo
            - Đầu ra cần bàn giao và đối tượng nhận báo cáo.

            ## Nguồn số liệu chính
            - File Excel tổng hợp (OneDrive):
            - Các bên liên quan cần xác nhận:

            ## Checklist trước khi gửi
            - [ ] Đối chiếu số liệu lần cuối
            - [ ] Xuất bản in PDF từ ProjectHub
            """
        case .design:
            return """
            ## Creative Brief
            - Thông điệp cốt lõi & đối tượng mục tiêu:
            - Kích thước / Định dạng bàn giao:

            ## Tham khảo & Asset
            - Gắn thư mục asset Finder & link Figma/Canva tại tab **Finder & Cloud**.
            """
        case .research:
            return """
            ## Câu hỏi nghiên cứu
            - Giả thuyết chính cần kiểm chứng:

            ## Phát hiện nổi bật
            - Ghi chú các insight và liên kết tài liệu nguồn tại đây.
            """
        }
    }

    public var starterTasks: [(title: String, priority: PriorityLevel, estimatedHours: Double, tags: String)] {
        switch self {
        case .blank:
            return []
        case .software:
            return [
                ("Chốt yêu cầu & đặc tả kỹ thuật (Spec)", .high, 3.0, "Spec, Planning"),
                ("Thiết lập cấu trúc dự án & gắn thư mục Finder", .medium, 1.5, "Setup"),
                ("Triển khai tính năng cốt lõi", .high, 8.0, "Build, Core"),
                ("Kiểm thử tích hợp & rà soát lỗi", .high, 3.0, "QA, Test"),
                ("Đóng gói & phát hành phiên bản", .medium, 2.0, "Release")
            ]
        case .operations:
            return [
                ("Thu thập và chuẩn hóa số liệu đầu vào", .high, 3.0, "Data, Excel"),
                ("Tổng hợp báo cáo phân tích & biểu đồ", .high, 4.0, "Report"),
                ("Rà soát nội bộ với các bên liên quan", .medium, 1.5, "Review"),
                ("Xuất PDF chính thức và lưu trữ OneDrive", .medium, 1.0, "Delivery")
            ]
        case .design:
            return [
                ("Thu thập Brief & tài liệu tham khảo", .high, 2.0, "Brief"),
                ("Dựng phương án Concept / Wireframe", .high, 5.0, "Concept"),
                ("Hoàn thiện thiết kế chi tiết & nhận góp ý", .medium, 4.0, "Review"),
                ("Xuất file bàn giao chuẩn & lưu thư mục Finder", .medium, 1.5, "Export")
            ]
        case .research:
            return [
                ("Xác định phạm vi & nguồn tài liệu khảo sát", .high, 2.0, "Scope"),
                ("Thu thập dữ liệu & ghi chép phát hiện chính", .high, 5.0, "Research"),
                ("Tổng hợp đề xuất & phương án hành động", .medium, 3.0, "Synthesis")
            ]
        }
    }

    public var starterMilestones: [(title: String, daysFromNow: Int)] {
        switch self {
        case .blank:
            return []
        case .software:
            return [
                ("Chốt thiết kế & đặc tả kỹ thuật", 3),
                ("Hoàn thành bản chạy thử (MVP)", 10),
                ("Phát hành chính thức (Release)", 14)
            ]
        case .operations:
            return [
                ("Hoàn tất khóa số liệu", 5),
                ("Gửi báo cáo chính thức", 10)
            ]
        case .design:
            return [
                ("Duyệt Concept chính", 4),
                ("Bàn giao bộ file hoàn thiện", 12)
            ]
        case .research:
            return [
                ("Hoàn thành thu thập dữ liệu", 6),
                ("Trình bày báo cáo kết quả", 12)
            ]
        }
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
        cloudLinks: [CloudLink],
        startOfToday: Date = Calendar.current.startOfDay(for: Date())
    ) {
        self.project = project
        self.totalTasks = tasks.count
        var todo = 0
        var inProg = 0
        var rev = 0
        var done = 0
        var overdue = 0
        var est = 0.0
        var act = 0.0
        for t in tasks {
            switch t.status {
            case .todo: todo += 1
            case .inProgress: inProg += 1
            case .review: rev += 1
            case .done: done += 1
            }
            if t.isOverdue(relativeTo: startOfToday) {
                overdue += 1
            }
            est += t.estimatedHours
            act += t.actualHours
        }
        self.todoCount = todo
        self.inProgressCount = inProg
        self.reviewCount = rev
        self.doneCount = done
        self.overdueCount = overdue
        self.totalEstimatedHours = est
        self.totalActualHours = act
        self.completedMilestones = milestones.reduce(0) { $0 + ($1.isCompleted ? 1 : 0) }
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
    public var lastAutoBackupAt: Date?
    public var autoCheckUpdates: Bool
    public var updateGitHubRepo: String
    public var updateGitHubToken: String
    public var skippedUpdateVersion: String
    public var lastUpdateCheckAt: Date?

    public init(
        microsoftClientId: String = "",
        microsoftTenantId: String = "common",
        googleClientId: String = "",
        googleClientSecret: String = "",
        preferredBackupFolder: String = "",
        autoBackupToOneDrive: Bool = true,
        lastAutoBackupAt: Date? = nil,
        autoCheckUpdates: Bool = true,
        updateGitHubRepo: String = "nmtrucworking/project-hub",
        updateGitHubToken: String = "",
        skippedUpdateVersion: String = "",
        lastUpdateCheckAt: Date? = nil
    ) {
        self.microsoftClientId = microsoftClientId
        self.microsoftTenantId = microsoftTenantId
        self.googleClientId = googleClientId
        self.googleClientSecret = googleClientSecret
        self.preferredBackupFolder = preferredBackupFolder
        self.autoBackupToOneDrive = autoBackupToOneDrive
        self.lastAutoBackupAt = lastAutoBackupAt
        self.autoCheckUpdates = autoCheckUpdates
        self.updateGitHubRepo = updateGitHubRepo
        self.updateGitHubToken = updateGitHubToken
        self.skippedUpdateVersion = skippedUpdateVersion
        self.lastUpdateCheckAt = lastUpdateCheckAt
    }

    private enum CodingKeys: String, CodingKey {
        case microsoftClientId
        case microsoftTenantId
        case googleClientId
        case googleClientSecret
        case preferredBackupFolder
        case autoBackupToOneDrive
        case lastAutoBackupAt
        case autoCheckUpdates
        case updateGitHubRepo
        case updateGitHubToken
        case skippedUpdateVersion
        case lastUpdateCheckAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        microsoftClientId = try c.decodeIfPresent(String.self, forKey: .microsoftClientId) ?? ""
        microsoftTenantId = try c.decodeIfPresent(String.self, forKey: .microsoftTenantId) ?? "common"
        googleClientId = try c.decodeIfPresent(String.self, forKey: .googleClientId) ?? ""
        googleClientSecret = try c.decodeIfPresent(String.self, forKey: .googleClientSecret) ?? ""
        preferredBackupFolder = try c.decodeIfPresent(String.self, forKey: .preferredBackupFolder) ?? ""
        autoBackupToOneDrive = try c.decodeIfPresent(Bool.self, forKey: .autoBackupToOneDrive) ?? true
        lastAutoBackupAt = try c.decodeIfPresent(Date.self, forKey: .lastAutoBackupAt)
        autoCheckUpdates = try c.decodeIfPresent(Bool.self, forKey: .autoCheckUpdates) ?? true
        updateGitHubRepo = try c.decodeIfPresent(String.self, forKey: .updateGitHubRepo) ?? "nmtrucworking/project-hub"
        updateGitHubToken = try c.decodeIfPresent(String.self, forKey: .updateGitHubToken) ?? ""
        skippedUpdateVersion = try c.decodeIfPresent(String.self, forKey: .skippedUpdateVersion) ?? ""
        lastUpdateCheckAt = try c.decodeIfPresent(Date.self, forKey: .lastUpdateCheckAt)
    }
}

// MARK: - User Personalization & Profile

public enum UserAvatarKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case photo
    case initials
    case emoji
    case sfSymbol

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .photo: return "Ảnh đại diện"
        case .initials: return "Chữ viết tắt"
        case .emoji: return "Emoji"
        case .sfSymbol: return "Biểu tượng"
        }
    }

    public var systemImage: String {
        switch self {
        case .photo: return "photo.circle"
        case .initials: return "textformat.abc"
        case .emoji: return "face.smiling"
        case .sfSymbol: return "sparkles"
        }
    }
}

public enum AppAppearanceMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "Theo hệ thống"
        case .light: return "Sáng"
        case .dark: return "Tối"
        }
    }

    public var systemImage: String {
        switch self {
        case .system: return "laptopcomputer"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }
}

public enum AppColorTheme: String, CaseIterable, Codable, Sendable, Identifiable {
    case native
    case tinted
    case warmPaper
    case nordic
    case botanical
    case midnight
    case roseQuartz
    case customSurface

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .native: return "macOS Chuẩn"
        case .tinted: return "Phủ sắc Accent"
        case .warmPaper: return "Giấy ấm"
        case .nordic: return "Bắc Âu (Nord)"
        case .botanical: return "Rừng sương"
        case .midnight: return "Đêm ngân hà"
        case .roseQuartz: return "Thạch anh"
        case .customSurface: return "Tự pha màu nền"
        }
    }

    public var subtitle: String {
        switch self {
        case .native: return "Trung tính chuẩn hệ thống Apple"
        case .tinted: return "Hòa sắc nhẹ theo màu chủ đạo"
        case .warmPaper: return "Kem dịu mắt & nâu trầm ấm"
        case .nordic: return "Xanh tuyết mát & đêm cực sâu"
        case .botanical: return "Xanh rêu sương & rừng tĩnh lặng"
        case .midnight: return "Oải hương nhạt & chàm sâu lắng"
        case .roseQuartz: return "Hồng sương dịu & mận trầm ấm"
        case .customSurface: return "Chọn tự do bất kỳ màu nền nào"
        }
    }

    public var suggestedAccentHex: String {
        switch self {
        case .native: return "#2F66D0"
        case .tinted: return "#2F66D0"
        case .warmPaper: return "#C26D2D"
        case .nordic: return "#3B82A6"
        case .botanical: return "#1F8A65"
        case .midnight: return "#6D5CE7"
        case .roseQuartz: return "#C23B78"
        case .customSurface: return "#2F66D0"
        }
    }

    public var lightCanvasHex: String {
        switch self {
        case .native: return "#F5F5F7"
        case .tinted: return "#F2F5FB"
        case .warmPaper: return "#F7F3EA"
        case .nordic: return "#EEF3F8"
        case .botanical: return "#EFF5F1"
        case .midnight: return "#F2F1FA"
        case .roseQuartz: return "#FAF2F5"
        case .customSurface: return "#F4F0E8"
        }
    }

    public var lightSurfaceHex: String {
        switch self {
        case .native: return "#FFFFFF"
        case .tinted: return "#FAFBFD"
        case .warmPaper: return "#FDFBF7"
        case .nordic: return "#F8FAFC"
        case .botanical: return "#F8FBF9"
        case .midnight: return "#FAFAFE"
        case .roseQuartz: return "#FFFAFC"
        case .customSurface: return "#FCFBF9"
        }
    }

    public var lightElevatedHex: String {
        switch self {
        case .native: return "#FFFFFF"
        case .tinted: return "#FFFFFF"
        case .warmPaper: return "#FFFEFB"
        case .nordic: return "#FFFFFF"
        case .botanical: return "#FFFFFF"
        case .midnight: return "#FFFFFF"
        case .roseQuartz: return "#FFFFFF"
        case .customSurface: return "#FFFFFF"
        }
    }

    public var darkCanvasHex: String {
        switch self {
        case .native: return "#1E1E20"
        case .tinted: return "#1A1E27"
        case .warmPaper: return "#1B1815"
        case .nordic: return "#222731"
        case .botanical: return "#151D1A"
        case .midnight: return "#141626"
        case .roseQuartz: return "#1E171C"
        case .customSurface: return "#1C1A18"
        }
    }

    public var darkSurfaceHex: String {
        switch self {
        case .native: return "#27272A"
        case .tinted: return "#232834"
        case .warmPaper: return "#25211D"
        case .nordic: return "#2B313E"
        case .botanical: return "#1D2823"
        case .midnight: return "#1C2036"
        case .roseQuartz: return "#292027"
        case .customSurface: return "#262320"
        }
    }

    public var darkElevatedHex: String {
        switch self {
        case .native: return "#303034"
        case .tinted: return "#2B3140"
        case .warmPaper: return "#2F2A25"
        case .nordic: return "#353C4B"
        case .botanical: return "#25332D"
        case .midnight: return "#252A45"
        case .roseQuartz: return "#342932"
        case .customSurface: return "#302C28"
        }
    }
}

public enum ColorVibrancy: String, CaseIterable, Codable, Sendable, Identifiable {
    case subtle
    case balanced
    case expressive

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .subtle: return "Nhẹ nhàng"
        case .balanced: return "Cân bằng"
        case .expressive: return "Sinh động"
        }
    }

    public var description: String {
        switch self {
        case .subtle: return "Tông màu tiết chế, ưu tiên nền trung tính tối giản"
        case .balanced: return "Giữ nét native macOS sạch sẽ với độ phủ màu hài hòa"
        case .expressive: return "Sắc thái rõ nét hơn cho nền, tiêu đề, cột Kanban và thẻ"
        }
    }
}

/// Pure-Foundation Hex & HSL color utilities (cross-target, unit-testable, deterministic).
public enum ColorHex {
    public static func normalize(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        let expanded: String
        if raw.count == 3 {
            expanded = raw.map { "\($0)\($0)" }.joined()
        } else if raw.count == 6 {
            expanded = raw
        } else {
            return nil
        }
        guard expanded.allSatisfy({ $0.isHexDigit }) else { return nil }
        return "#\(expanded.uppercased())"
    }

    public static func rgb(from hex: String) -> (r: Double, g: Double, b: Double)? {
        guard let norm = normalize(hex), let value = UInt64(norm.dropFirst(), radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return (r, g, b)
    }

    public static func fromRGB(r: Double, g: Double, b: Double) -> String {
        let cr = Int((min(max(r, 0), 1) * 255.0).rounded())
        let cg = Int((min(max(g, 0), 1) * 255.0).rounded())
        let cb = Int((min(max(b, 0), 1) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", cr, cg, cb)
    }

    /// WCAG 2.1 relative luminance in [0, 1].
    public static func relativeLuminance(_ hex: String) -> Double {
        guard let c = rgb(from: hex) else { return 0.3 }
        func lin(_ v: Double) -> Double {
            v <= 0.03928 ? (v / 12.92) : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// Returns true when dark text/icons should be used on top of this hex color for legible contrast.
    public static func isLight(_ hex: String) -> Bool {
        relativeLuminance(hex) > 0.44
    }

    public static func blend(_ hexA: String, with hexB: String, ratio: Double) -> String {
        guard let a = rgb(from: hexA), let b = rgb(from: hexB) else {
            return normalize(hexA) ?? "#2F66D0"
        }
        let t = min(max(ratio, 0), 1)
        return fromRGB(
            r: a.r * (1 - t) + b.r * t,
            g: a.g * (1 - t) + b.g * t,
            b: a.b * (1 - t) + b.b * t
        )
    }

    public static func hsl(from hex: String) -> (h: Double, s: Double, l: Double)? {
        guard let c = rgb(from: hex) else { return nil }
        let maxV = max(c.r, max(c.g, c.b))
        let minV = min(c.r, min(c.g, c.b))
        let l = (maxV + minV) / 2.0
        let d = maxV - minV
        if d < 0.00001 {
            return (0, 0, l)
        }
        let s = l > 0.5 ? d / (2.0 - maxV - minV) : d / (maxV + minV)
        var h: Double
        if maxV == c.r {
            h = (c.g - c.b) / d + (c.g < c.b ? 6 : 0)
        } else if maxV == c.g {
            h = (c.b - c.r) / d + 2
        } else {
            h = (c.r - c.g) / d + 4
        }
        h /= 6.0
        return (h, s, l)
    }

    public static func fromHSL(h: Double, s: Double, l: Double) -> String {
        let ch = ((h.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
        let cs = min(max(s, 0), 1)
        let cl = min(max(l, 0), 1)
        if cs < 0.00001 {
            return fromRGB(r: cl, g: cl, b: cl)
        }
        func hue2rgb(_ p: Double, _ q: Double, _ tIn: Double) -> Double {
            var t = tIn
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6.0 { return p + (q - p) * 6.0 * t }
            if t < 1.0 / 2.0 { return q }
            if t < 2.0 / 3.0 { return p + (q - p) * (2.0 / 3.0 - t) * 6.0 }
            return p
        }
        let q = cl < 0.5 ? cl * (1 + cs) : cl + cs - cl * cs
        let p = 2 * cl - q
        let r = hue2rgb(p, q, ch + 1.0 / 3.0)
        let g = hue2rgb(p, q, ch)
        let b = hue2rgb(p, q, ch - 1.0 / 3.0)
        return fromRGB(r: r, g: g, b: b)
    }

    /// Derives balanced, readable Light or Dark canvas/surface/elevated hexes from any user-picked custom surface color.
    public static func deriveAdaptiveSurfaces(from baseHex: String, isDark: Bool, vibrancy: ColorVibrancy) -> (canvas: String, surface: String, elevated: String) {
        let hslVal = hsl(from: baseHex) ?? (0.1, 0.18, 0.94)
        let satScale: Double = {
            switch vibrancy {
            case .subtle: return 0.55
            case .balanced: return 0.85
            case .expressive: return 1.15
            }
        }()

        if isDark {
            let canvasSat = min(0.32, max(0.05, hslVal.s * 0.42 * satScale))
            let canvasL = 0.115
            let surfaceSat = min(0.30, canvasSat * 0.95)
            let surfaceL = 0.158
            let elevatedSat = min(0.28, canvasSat * 0.90)
            let elevatedL = 0.205
            return (
                fromHSL(h: hslVal.h, s: canvasSat, l: canvasL),
                fromHSL(h: hslVal.h, s: surfaceSat, l: surfaceL),
                fromHSL(h: hslVal.h, s: elevatedSat, l: elevatedL)
            )
        } else {
            let canvasSat = min(0.36, max(0.04, hslVal.s * 0.48 * satScale))
            let targetLightL: Double = {
                switch vibrancy {
                case .subtle: return 0.962
                case .balanced: return 0.946
                case .expressive: return 0.922
                }
            }()
            let surfaceSat = min(0.22, canvasSat * 0.55)
            let surfaceL = min(0.992, targetLightL + 0.036)
            return (
                fromHSL(h: hslVal.h, s: canvasSat, l: targetLightL),
                fromHSL(h: hslVal.h, s: surfaceSat, l: surfaceL),
                "#FFFFFF"
            )
        }
    }

    public static let tagPaletteHexes: [String] = [
        "#2F66D0", // Cobalt
        "#0E8A7D", // Teal
        "#6D5CE7", // Violet
        "#C97A18", // Amber
        "#D04A65", // Rose
        "#0B84B5", // Cerulean
        "#2B8A4E", // Forest
        "#B8479A", // Orchid
        "#D4633A", // Terracotta
        "#4E65D6", // Periwinkle
        "#1E8E68", // Emerald
        "#A35BC7", // Amethyst
        "#B87D14", // Ochre
        "#4F6B8A"  // Steel
    ]

    /// Stable FNV-1a hash mapping any tag string to a consistent harmonious color across app launches.
    public static func deterministicTagHex(for tag: String) -> String {
        let key = tag.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return tagPaletteHexes[0] }
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in key.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        let idx = Int(hash % UInt64(tagPaletteHexes.count))
        return tagPaletteHexes[idx]
    }

    public static func randomPleasantHex() -> String {
        let h = Double.random(in: 0..<1)
        let s = Double.random(in: 0.50...0.78)
        let l = Double.random(in: 0.42...0.56)
        return fromHSL(h: h, s: s, l: l)
    }
}

public enum GreetingStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case timeOfDay
    case custom
    case minimal

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .timeOfDay: return "Theo buổi trong ngày"
        case .custom: return "Lời chào tùy chỉnh"
        case .minimal: return "Tối giản"
        }
    }
}

public enum DefaultStartSection: String, CaseIterable, Codable, Sendable, Identifiable {
    case dashboard
    case allTasks
    case calendar
    case reports

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dashboard: return "Tổng quan"
        case .allTasks: return "Việc của tôi"
        case .calendar: return "Lịch & Deadline"
        case .reports: return "Báo cáo & Biểu đồ"
        }
    }

    public var systemImage: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .allTasks: return "checklist"
        case .calendar: return "calendar"
        case .reports: return "chart.bar.doc.horizontal"
        }
    }
}

public struct UserStatusPreset: Identifiable, Hashable, Sendable {
    public var id: String { "\(emoji)-\(text)" }
    public let emoji: String
    public let text: String

    public init(emoji: String, text: String) {
        self.emoji = emoji
        self.text = text
    }

    public static let defaults: [UserStatusPreset] = [
        UserStatusPreset(emoji: "🎯", text: "Đang tập trung"),
        UserStatusPreset(emoji: "💻", text: "Đang làm việc"),
        UserStatusPreset(emoji: "📅", text: "Đang họp"),
        UserStatusPreset(emoji: "🚀", text: "Chạy nước rút"),
        UserStatusPreset(emoji: "☕️", text: "Nghỉ ngắn"),
        UserStatusPreset(emoji: "🌿", text: "Sẵn sàng")
    ]
}

public struct UserProfile: Codable, Sendable, Equatable, Hashable {
    public var displayName: String
    public var roleTitle: String
    public var organization: String
    public var email: String
    public var bioOrMotto: String
    public var statusEmoji: String
    public var statusText: String

    public var avatarKind: UserAvatarKind
    public var avatarColorHex: String
    public var avatarEmoji: String
    public var avatarSymbol: String
    public var avatarImageData: Data?

    public var workspaceName: String
    public var appearanceMode: AppAppearanceMode
    public var accentColorHex: String
    public var colorTheme: AppColorTheme
    public var colorVibrancy: ColorVibrancy
    public var useSystemAccentColor: Bool
    public var customSurfaceHex: String
    public var recentColorsHex: [String]
    public var colorfulTagsEnabled: Bool
    public var greetingStyle: GreetingStyle
    public var customGreeting: String
    public var showDailyFocusMotto: Bool
    public var showAvatarInDashboard: Bool

    public var defaultStartSection: DefaultStartSection
    public var defaultProjectTemplate: ProjectTemplate
    public var defaultOwnerForNewProjects: Bool
    public var includeAuthorInReports: Bool
    public var updatedAt: Date

    public init(
        displayName: String = "",
        roleTitle: String = "",
        organization: String = "",
        email: String = "",
        bioOrMotto: String = "",
        statusEmoji: String = "🎯",
        statusText: String = "",
        avatarKind: UserAvatarKind = .initials,
        avatarColorHex: String = "#2F66D0",
        avatarEmoji: String = "🚀",
        avatarSymbol: String = "person.fill",
        avatarImageData: Data? = nil,
        workspaceName: String = "ProjectHub",
        appearanceMode: AppAppearanceMode = .system,
        accentColorHex: String = "#2F66D0",
        colorTheme: AppColorTheme = .tinted,
        colorVibrancy: ColorVibrancy = .balanced,
        useSystemAccentColor: Bool = false,
        customSurfaceHex: String = "#F4F0E8",
        recentColorsHex: [String] = [],
        colorfulTagsEnabled: Bool = true,
        greetingStyle: GreetingStyle = .timeOfDay,
        customGreeting: String = "Sẵn sàng hoàn thành mục tiêu, {name}",
        showDailyFocusMotto: Bool = true,
        showAvatarInDashboard: Bool = true,
        defaultStartSection: DefaultStartSection = .dashboard,
        defaultProjectTemplate: ProjectTemplate = .blank,
        defaultOwnerForNewProjects: Bool = true,
        includeAuthorInReports: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.displayName = displayName
        self.roleTitle = roleTitle
        self.organization = organization
        self.email = email
        self.bioOrMotto = bioOrMotto
        self.statusEmoji = statusEmoji
        self.statusText = statusText
        self.avatarKind = avatarKind
        self.avatarColorHex = avatarColorHex
        self.avatarEmoji = avatarEmoji
        self.avatarSymbol = avatarSymbol
        self.avatarImageData = avatarImageData
        self.workspaceName = workspaceName
        self.appearanceMode = appearanceMode
        self.accentColorHex = accentColorHex
        self.colorTheme = colorTheme
        self.colorVibrancy = colorVibrancy
        self.useSystemAccentColor = useSystemAccentColor
        self.customSurfaceHex = customSurfaceHex
        self.recentColorsHex = recentColorsHex
        self.colorfulTagsEnabled = colorfulTagsEnabled
        self.greetingStyle = greetingStyle
        self.customGreeting = customGreeting
        self.showDailyFocusMotto = showDailyFocusMotto
        self.showAvatarInDashboard = showAvatarInDashboard
        self.defaultStartSection = defaultStartSection
        self.defaultProjectTemplate = defaultProjectTemplate
        self.defaultOwnerForNewProjects = defaultOwnerForNewProjects
        self.includeAuthorInReports = includeAuthorInReports
        self.updatedAt = updatedAt
    }

    public mutating func recordRecentColor(_ rawHex: String, limit: Int = 10) {
        guard let normalized = ColorHex.normalize(rawHex) else { return }
        recentColorsHex.removeAll { $0.caseInsensitiveCompare(normalized) == .orderedSame }
        recentColorsHex.insert(normalized, at: 0)
        if recentColorsHex.count > limit {
            recentColorsHex = Array(recentColorsHex.prefix(limit))
        }
    }

    public static func systemDefault() -> UserProfile {
        let rawName = NSFullUserName().trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = rawName.isEmpty ? NSUserName() : rawName
        return UserProfile(displayName: fallback)
    }

    public var effectiveDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Người dùng" : trimmed
    }

    public var effectiveWorkspaceName: String {
        let trimmed = workspaceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "ProjectHub" : trimmed
    }

    /// Concise friendly name (e.g. "Nguyễn Minh Trúc" -> "Minh Trúc", single word stays as-is).
    public var shortName: String {
        let parts = displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        guard !parts.isEmpty else { return "" }
        if parts.count >= 3 {
            return parts.suffix(2).joined(separator: " ")
        }
        return parts.joined(separator: " ")
    }

    /// Smart 1-2 letter initials (e.g. "Nguyễn Minh Trúc" -> "MT", "An" -> "AN" or "A").
    public var initials: String {
        let parts = displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        guard !parts.isEmpty else { return "PH" }
        if parts.count == 1 {
            return String(parts[0].prefix(2)).uppercased()
        }
        let chosen: [String] = parts.count >= 3 ? Array(parts.suffix(2)) : Array(parts.prefix(2))
        let chars = chosen.compactMap { $0.first }.map { String($0).uppercased() }
        return chars.isEmpty ? "PH" : chars.joined()
    }

    public var hasCustomStatus: Bool {
        !statusText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var formattedStatus: String? {
        let text = statusText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let em = statusEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return em.isEmpty ? text : "\(em) \(text)"
    }

    public var subtitleLine: String {
        let parts = [
            roleTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            organization.trimmingCharacters(in: .whitespacesAndNewlines)
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    public func formattedGreeting(at date: Date = Date()) -> String {
        let name = shortName
        switch greetingStyle {
        case .timeOfDay:
            let hour = Calendar.current.component(.hour, from: date)
            let base: String
            switch hour {
            case 5..<12: base = "Chào buổi sáng"
            case 12..<18: base = "Chào buổi chiều"
            default: base = "Chào buổi tối"
            }
            return name.isEmpty ? base : "\(base), \(name)"

        case .custom:
            let trimmed = customGreeting.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return name.isEmpty ? "Xin chào" : "Xin chào, \(name)"
            }
            if trimmed.contains("{name}") {
                let replacement = name.isEmpty ? effectiveDisplayName : name
                return trimmed.replacingOccurrences(of: "{name}", with: replacement)
            }
            return trimmed

        case .minimal:
            if !effectiveWorkspaceName.isEmpty && effectiveWorkspaceName != "ProjectHub" {
                return effectiveWorkspaceName
            }
            return name.isEmpty ? "Tổng quan" : effectiveDisplayName
        }
    }

    private enum CodingKeys: String, CodingKey {
        case displayName, roleTitle, organization, email, bioOrMotto, statusEmoji, statusText
        case avatarKind, avatarColorHex, avatarEmoji, avatarSymbol, avatarImageData
        case workspaceName, appearanceMode, accentColorHex
        case colorTheme, colorVibrancy, useSystemAccentColor, customSurfaceHex, recentColorsHex, colorfulTagsEnabled
        case greetingStyle, customGreeting
        case showDailyFocusMotto, showAvatarInDashboard
        case defaultStartSection, defaultProjectTemplate, defaultOwnerForNewProjects, includeAuthorInReports
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? ""
        roleTitle = try c.decodeIfPresent(String.self, forKey: .roleTitle) ?? ""
        organization = try c.decodeIfPresent(String.self, forKey: .organization) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        bioOrMotto = try c.decodeIfPresent(String.self, forKey: .bioOrMotto) ?? ""
        statusEmoji = try c.decodeIfPresent(String.self, forKey: .statusEmoji) ?? "🎯"
        statusText = try c.decodeIfPresent(String.self, forKey: .statusText) ?? ""
        avatarKind = try c.decodeIfPresent(UserAvatarKind.self, forKey: .avatarKind) ?? .initials
        avatarColorHex = try c.decodeIfPresent(String.self, forKey: .avatarColorHex) ?? "#2F66D0"
        avatarEmoji = try c.decodeIfPresent(String.self, forKey: .avatarEmoji) ?? "🚀"
        avatarSymbol = try c.decodeIfPresent(String.self, forKey: .avatarSymbol) ?? "person.fill"
        avatarImageData = try c.decodeIfPresent(Data.self, forKey: .avatarImageData)
        workspaceName = try c.decodeIfPresent(String.self, forKey: .workspaceName) ?? "ProjectHub"
        appearanceMode = try c.decodeIfPresent(AppAppearanceMode.self, forKey: .appearanceMode) ?? .system
        accentColorHex = try c.decodeIfPresent(String.self, forKey: .accentColorHex) ?? "#2F66D0"
        colorTheme = try c.decodeIfPresent(AppColorTheme.self, forKey: .colorTheme) ?? .tinted
        colorVibrancy = try c.decodeIfPresent(ColorVibrancy.self, forKey: .colorVibrancy) ?? .balanced
        useSystemAccentColor = try c.decodeIfPresent(Bool.self, forKey: .useSystemAccentColor) ?? false
        customSurfaceHex = try c.decodeIfPresent(String.self, forKey: .customSurfaceHex) ?? "#F4F0E8"
        recentColorsHex = try c.decodeIfPresent([String].self, forKey: .recentColorsHex) ?? []
        colorfulTagsEnabled = try c.decodeIfPresent(Bool.self, forKey: .colorfulTagsEnabled) ?? true
        greetingStyle = try c.decodeIfPresent(GreetingStyle.self, forKey: .greetingStyle) ?? .timeOfDay
        customGreeting = try c.decodeIfPresent(String.self, forKey: .customGreeting) ?? "Sẵn sàng hoàn thành mục tiêu, {name}"
        showDailyFocusMotto = try c.decodeIfPresent(Bool.self, forKey: .showDailyFocusMotto) ?? true
        showAvatarInDashboard = try c.decodeIfPresent(Bool.self, forKey: .showAvatarInDashboard) ?? true
        defaultStartSection = try c.decodeIfPresent(DefaultStartSection.self, forKey: .defaultStartSection) ?? .dashboard
        defaultProjectTemplate = try c.decodeIfPresent(ProjectTemplate.self, forKey: .defaultProjectTemplate) ?? .blank
        defaultOwnerForNewProjects = try c.decodeIfPresent(Bool.self, forKey: .defaultOwnerForNewProjects) ?? true
        includeAuthorInReports = try c.decodeIfPresent(Bool.self, forKey: .includeAuthorInReports) ?? true
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

extension ProjectTemplate: Codable {}
