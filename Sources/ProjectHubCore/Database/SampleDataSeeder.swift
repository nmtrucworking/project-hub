import Foundation

public enum SampleDataSeeder {
    public static func seedIfEmpty(database: SQLiteDatabase) throws {
        let existing = try database.fetchProjects()
        guard existing.isEmpty else { return }

        let now = Date()
        let cal = Calendar.current

        // Project 1: Active Flagship Project
        let p1 = Project(
            name: "Chuyển đổi Quản trị Dự án từ Notion",
            code: "PH-01",
            summary: "Tập trung toàn bộ tài liệu OneDrive, thư mục Finder, công cụ làm việc và lịch họp vào một trung tâm duy nhất.",
            notes: """
            ## Mục tiêu chính
            - Gom toàn bộ thư mục dự án trên máy Mac & OneDrive thành shortlink mở 1 click.
            - Chuẩn hóa báo cáo tiến độ hàng tuần xuất thẳng PDF/Markdown.
            - Đồng bộ các mốc deadline quan trọng lên Google Calendar.

            ## Ghi chú nhanh
            - Ưu tiên dùng **OneDrive-Personal** cho file thiết kế & tài liệu nội bộ.
            - Dùng nút **Mở bộ công cụ** trên thanh đầu trang mỗi sáng để vào việc ngay.
            """,
            status: .active,
            priority: .high,
            colorHex: "#2563EB",
            iconName: "command.square.fill",
            clientOrOwner: "Nội bộ / Cá nhân",
            startDate: cal.date(byAdding: .day, value: -7, to: now),
            dueDate: cal.date(byAdding: .day, value: 14, to: now)
        )

        // Project 2: Operations / Delivery Project
        let p2 = Project(
            name: "Báo cáo & Kế hoạch Quý mới",
            code: "OPS-02",
            summary: "Tổng hợp số liệu vận hành, ngân sách Excel trên OneDrive và slide thuyết trình gửi ban giám đốc.",
            notes: """
            ## Checklist bàn giao
            - Kiểm tra số liệu tổng hợp tuần cuối.
            - Chốt file thuyết trình & xuất PDF gửi email.
            """,
            status: .planning,
            priority: .medium,
            colorHex: "#059669",
            iconName: "chart.bar.doc.horizontal.fill",
            clientOrOwner: "Ban điều hành",
            startDate: now,
            dueDate: cal.date(byAdding: .day, value: 21, to: now)
        )

        try database.saveProject(p1)
        try database.saveProject(p2)

        // Tasks for Project 1
        let p1Tasks: [TaskItem] = [
            TaskItem(
                projectId: p1.id,
                title: "Gắn shortlink các thư mục làm việc chính từ Finder",
                details: "Kéo thả thư mục dự án và thư mục OneDrive-Personal vào tab Tài nguyên hoặc Cockpit.",
                status: .done,
                priority: .high,
                tags: "Finder, Setup",
                dueDate: cal.date(byAdding: .day, value: -2, to: now),
                estimatedHours: 1.5,
                actualHours: 1.0,
                sortOrder: 0
            ),
            TaskItem(
                projectId: p1.id,
                title: "Cấu hình nút mở nhanh ứng dụng (Excel, Word, Terminal...)",
                details: "Ghim các ứng dụng dùng hàng ngày và bật chế độ Tự khởi chạy theo bộ công cụ.",
                status: .inProgress,
                priority: .high,
                tags: "App Launcher, Workflow",
                dueDate: cal.date(byAdding: .day, value: 2, to: now),
                estimatedHours: 2.0,
                actualHours: 1.0,
                sortOrder: 1
            ),
            TaskItem(
                projectId: p1.id,
                title: "Kết nối Google Calendar để đồng bộ deadline",
                details: "Nhập OAuth Client ID hoặc bật đồng bộ Apple Calendar (EventKit) trong mục Tích hợp.",
                status: .todo,
                priority: .urgent,
                tags: "Google Calendar, API",
                dueDate: cal.date(byAdding: .day, value: 4, to: now),
                estimatedHours: 1.0,
                actualHours: 0,
                sortOrder: 2
            ),
            TaskItem(
                projectId: p1.id,
                title: "Rà soát mẫu báo cáo PDF tuần đầu tiên",
                details: "Kiểm tra biểu đồ tiến độ, giờ làm và xuất PDF thử nghiệm lưu vào OneDrive.",
                status: .review,
                priority: .medium,
                tags: "Report, PDF",
                dueDate: cal.date(byAdding: .day, value: 5, to: now),
                estimatedHours: 2.5,
                actualHours: 2.0,
                sortOrder: 3
            ),
            TaskItem(
                projectId: p1.id,
                title: "Thiết lập sao lưu SQLite định kỳ lên OneDrive",
                details: "Chạy 1-click backup để lưu file projecthub.sqlite an toàn trên đám mây.",
                status: .todo,
                priority: .medium,
                tags: "Backup, OneDrive",
                dueDate: cal.date(byAdding: .day, value: 7, to: now),
                estimatedHours: 0.5,
                actualHours: 0,
                sortOrder: 4
            )
        ]

        // Tasks for Project 2
        let p2Tasks: [TaskItem] = [
            TaskItem(
                projectId: p2.id,
                title: "Tổng hợp số liệu chi phí từ bảng tính Excel",
                details: "Mở trực tiếp file Excel từ OneDrive-Personal.",
                status: .inProgress,
                priority: .high,
                tags: "Excel, Finance",
                dueDate: cal.date(byAdding: .day, value: 6, to: now),
                estimatedHours: 4.0,
                actualHours: 1.5,
                sortOrder: 0
            ),
            TaskItem(
                projectId: p2.id,
                title: "Hoàn thiện slide báo cáo tổng kết",
                details: "Đính kèm biểu đồ từ tab Báo cáo của ProjectHub.",
                status: .todo,
                priority: .medium,
                tags: "Slides, Presentation",
                dueDate: cal.date(byAdding: .day, value: 12, to: now),
                estimatedHours: 3.0,
                actualHours: 0,
                sortOrder: 1
            ),
            TaskItem(
                projectId: p2.id,
                title: "Họp rà soát nội bộ trước ngày trình bày",
                details: "Tạo lịch trên Google Calendar và gửi kèm bản PDF tóm tắt.",
                status: .todo,
                priority: .low,
                tags: "Meeting",
                dueDate: cal.date(byAdding: .day, value: 16, to: now),
                estimatedHours: 1.0,
                actualHours: 0,
                sortOrder: 2
            )
        ]

        for task in p1Tasks + p2Tasks {
            try database.saveTask(task)
        }

        // Milestones
        try database.saveMilestone(Milestone(
            projectId: p1.id,
            title: "Hoàn tất thiết lập Command Center",
            details: "Đủ shortlink Finder, App Launcher và Backup OneDrive",
            dueDate: cal.date(byAdding: .day, value: 5, to: now) ?? now,
            isCompleted: false
        ))
        try database.saveMilestone(Milestone(
            projectId: p1.id,
            title: "Bỏ hoàn toàn quy trình phân mảnh trên Notion",
            details: "Vận hành 100% dự án và báo cáo trên ProjectHub",
            dueDate: cal.date(byAdding: .day, value: 14, to: now) ?? now,
            isCompleted: false
        ))
        try database.saveMilestone(Milestone(
            projectId: p2.id,
            title: "Chốt báo cáo Quý gửi Ban điều hành",
            details: "Xuất PDF + file tổng hợp",
            dueDate: cal.date(byAdding: .day, value: 20, to: now) ?? now,
            isCompleted: false
        ))

        // Real local Finder Shortcuts based on existing folders on this Mac
        let home = FileManager.default.homeDirectoryForCurrentUser
        let documentsURL = home.appendingPathComponent("Documents")
        if FileManager.default.fileExists(atPath: documentsURL.path) {
            try database.saveFinderShortcut(FinderShortcut(
                projectId: p1.id,
                label: "Thư mục Documents",
                path: documentsURL.path,
                bookmarkData: try? documentsURL.bookmarkData(options: .minimalBookmark),
                kind: .folder,
                category: "Tài liệu",
                autoLaunch: true
            ))
        }

        let cloudStorage = home.appendingPathComponent("Library/CloudStorage")
        if let contents = try? FileManager.default.contentsOfDirectory(at: cloudStorage, includingPropertiesForKeys: nil) {
            if let oneDriveDir = contents.first(where: { $0.lastPathComponent.lowercased().contains("onedrive") }) {
                try database.saveFinderShortcut(FinderShortcut(
                    projectId: p1.id,
                    label: oneDriveDir.lastPathComponent,
                    path: oneDriveDir.path,
                    bookmarkData: try? oneDriveDir.bookmarkData(options: .minimalBookmark),
                    kind: .oneDriveLocal,
                    category: "OneDrive",
                    autoLaunch: false
                ))
                try database.saveFinderShortcut(FinderShortcut(
                    projectId: p2.id,
                    label: "Kho OneDrive Báo cáo",
                    path: oneDriveDir.path,
                    bookmarkData: try? oneDriveDir.bookmarkData(options: .minimalBookmark),
                    kind: .oneDriveLocal,
                    category: "OneDrive",
                    autoLaunch: true
                ))
            }
        }

        // Real macOS App Launchers based on apps actually installed on this Mac
        let candidateApps: [(label: String, path: String, projectId: UUID, auto: Bool)] = [
            ("Terminal", "/System/Applications/Utilities/Terminal.app", p1.id, false),
            ("Google Chrome", "/Applications/Google Chrome.app", p1.id, true),
            ("Microsoft Excel", "/Applications/Microsoft Excel.app", p2.id, true),
            ("Microsoft Word", "/Applications/Microsoft Word.app", p2.id, false),
            ("Microsoft PowerPoint", "/Applications/Microsoft PowerPoint.app", p2.id, false),
            ("Notes", "/System/Applications/Notes.app", p1.id, false)
        ]

        var order = 0
        for app in candidateApps where FileManager.default.fileExists(atPath: app.path) {
            try database.saveAppLauncher(AppLauncher(
                projectId: app.projectId,
                label: app.label,
                appPath: app.path,
                targetPath: nil,
                arguments: "",
                kind: .macApp,
                autoLaunch: app.auto,
                sortOrder: order
            ))
            order += 1
        }

        // Sample Calendar Events
        if let meetingStart = cal.date(byAdding: .hour, value: 18, to: now),
           let meetingEnd = cal.date(byAdding: .hour, value: 19, to: now) {
            try database.saveCalendarEvent(CalendarEventRecord(
                projectId: p1.id,
                source: .local,
                title: "Review tiến độ tuần — ProjectHub",
                notes: "Kiểm tra danh sách việc tồn đọng và xuất báo cáo PDF.",
                startDate: meetingStart,
                endDate: meetingEnd,
                locationOrLink: "Google Meet / Nội bộ"
            ))
        }

        try database.logActivity(
            projectId: p1.id,
            action: "Khởi tạo",
            detail: "Tạo không gian làm việc mẫu ProjectHub (SQLite Local-First)"
        )
    }
}
