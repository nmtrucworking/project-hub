import Foundation
import PDFKit
import ProjectHubCore

enum TestFailure: Error, CustomStringConvertible {
    case failed(String)
    var description: String {
        switch self {
        case .failed(let msg): return msg
        }
    }
}

func expect(_ condition: @autoclosure () throws -> Bool, _ message: String = "Assertion failed", line: Int = #line) throws {
    if !(try condition()) {
        throw TestFailure.failed("Line \(line): \(message)")
    }
}

@main
struct ProjectHubTestRunner {
    static func main() {
        let suite: [(String, () throws -> Void)] = [
            ("SQLite CRUD, cascade delete & settings", testSQLiteCRUDAndCascade),
            ("SQLite online hot backup, restore & JSON snapshot", testSQLiteBackupAndRestore),
            ("Finder bookmark survives file rename on macOS", testFinderBookmarkSurvival),
            ("ReportGenerator outputs Markdown, UTF-8 BOM CSV & valid PDF", testReportGeneration),
            ("PKCE S256 & Microsoft Graph / Google API payload parsing", testOAuthPKCEAndCloudDecoders),
            ("SampleDataSeeder idempotency", testSampleDataSeeder)
        ]

        var passed = 0
        var failed = 0

        for (name, test) in suite {
            do {
                try test()
                print("  ✅ PASS: \(name)")
                passed += 1
            } catch {
                print("  ❌ FAIL: \(name) -> \(error)")
                failed += 1
            }
        }

        print("\nSummary: \(passed) passed, \(failed) failed out of \(suite.count) tests.")
        if failed > 0 {
            exit(1)
        }
    }

    static func testSQLiteCRUDAndCascade() throws {
        let db = try SQLiteDatabase(path: ":memory:")

        let project = Project(name: "Dự án Kiểm thử", code: "TST-01", summary: "Mô tả ngắn", status: .active, priority: .high)
        try db.saveProject(project)

        let task = TaskItem(projectId: project.id, title: "Hoàn thiện tính năng Finder", status: .inProgress, priority: .urgent, estimatedHours: 3.5, actualHours: 1.5)
        try db.saveTask(task)

        let milestone = Milestone(projectId: project.id, title: "Release v1.0", dueDate: Date().addingTimeInterval(86400))
        try db.saveMilestone(milestone)

        let shortcut = FinderShortcut(projectId: project.id, label: "Temp", path: "/tmp", kind: .folder, autoLaunch: true)
        try db.saveFinderShortcut(shortcut)

        let launcher = AppLauncher(projectId: project.id, label: "Terminal", appPath: "/System/Applications/Utilities/Terminal.app", autoLaunch: true)
        try db.saveAppLauncher(launcher)

        let cloudLink = CloudLink(projectId: project.id, provider: .oneDrive, title: "Kế hoạch Q1.xlsx", webURL: "https://onedrive.live.com/sample")
        try db.saveCloudLink(cloudLink)

        try expect(db.fetchProjects().count == 1, "Expected 1 project")
        try expect(db.fetchTasks(projectId: project.id).count == 1, "Expected 1 task")
        try expect(db.fetchMilestones(projectId: project.id).count == 1, "Expected 1 milestone")
        try expect(db.fetchFinderShortcuts(projectId: project.id).count == 1, "Expected 1 shortcut")
        try expect(db.fetchAppLaunchers(projectId: project.id).count == 1, "Expected 1 launcher")
        try expect(db.fetchCloudLinks(projectId: project.id).count == 1, "Expected 1 cloud link")

        let settings = OAuthSettings(microsoftClientId: "ms-client-123", microsoftTenantId: "consumers", googleClientId: "google-client-456")
        try db.saveOAuthSettings(settings)
        try expect(db.loadOAuthSettings() == settings, "Settings roundtrip mismatch")

        try db.deleteProject(id: project.id)
        try expect(db.fetchProjects().isEmpty, "Projects should be empty after delete")
        try expect(db.fetchTasks().isEmpty, "Tasks should cascade delete")
        try expect(db.fetchMilestones().isEmpty, "Milestones should cascade delete")
        try expect(db.fetchFinderShortcuts().isEmpty, "Shortcuts should cascade delete")
        try expect(db.fetchAppLaunchers().isEmpty, "Launchers should cascade delete")
        try expect(db.fetchCloudLinks().isEmpty, "Cloud links should cascade delete")
    }

    static func testSQLiteBackupAndRestore() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectHubTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let mainURL = tempDir.appendingPathComponent("main.sqlite")
        let backupURL = tempDir.appendingPathComponent("backup.sqlite")

        let db = try SQLiteDatabase(path: mainURL.path)
        let project = Project(name: "Dự án Quan Trọng", code: "IMP-99")
        try db.saveProject(project)
        try db.saveTask(TaskItem(projectId: project.id, title: "Sao lưu dữ liệu", status: .done))

        try db.backup(to: backupURL)
        try expect(FileManager.default.fileExists(atPath: backupURL.path), "Backup file missing")

        let jsonData = try db.exportSnapshotJSON()
        try expect(String(data: jsonData, encoding: .utf8)?.contains("Dự án Quan Trọng") == true, "JSON missing project")

        try db.deleteProject(id: project.id)
        try expect(db.fetchProjects().isEmpty, "DB should be empty before restore")

        try db.restore(from: backupURL)
        let restored = try db.fetchProjects()
        try expect(restored.count == 1 && restored.first?.name == "Dự án Quan Trọng", "Restore mismatch")
        try expect(db.fetchTasks(projectId: project.id).count == 1, "Restored task missing")
    }

    static func testFinderBookmarkSurvival() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectHubBookmark-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let originalFile = tempDir.appendingPathComponent("tailieu-cu.txt")
        let renamedFile = tempDir.appendingPathComponent("tailieu-moi.txt")
        try Data("Xin chào ProjectHub".utf8).write(to: originalFile)

        let bookmark = MacOSBridge.createBookmark(for: originalFile)
        try expect(bookmark != nil, "Failed to create macOS bookmark")

        try FileManager.default.moveItem(at: originalFile, to: renamedFile)

        let shortcut = FinderShortcut(projectId: UUID(), label: "Tài liệu dự án", path: originalFile.path, bookmarkData: bookmark, kind: .file)
        let resolved = MacOSBridge.resolveShortcut(shortcut)
        try expect(resolved.exists, "Bookmarked file should still resolve after rename")
        try expect(resolved.url.lastPathComponent == "tailieu-moi.txt", "Resolved filename should reflect renamed file")
    }

    static func testReportGeneration() throws {
        let project = Project(name: "Dự án Báo cáo Việt Nam", code: "VN-01", summary: "Báo cáo thử nghiệm")
        let tasks = [
            TaskItem(projectId: project.id, title: "Thiết kế giao diện", status: .done, priority: .high, estimatedHours: 4, actualHours: 3.5),
            TaskItem(projectId: project.id, title: "Tích hợp OneDrive & Calendar", status: .inProgress, priority: .urgent, dueDate: Date().addingTimeInterval(-86400 * 2), estimatedHours: 5, actualHours: 2.0)
        ]
        let milestones = [Milestone(projectId: project.id, title: "Bàn giao MVP", dueDate: Date().addingTimeInterval(86400 * 5))]
        let metrics = ProjectMetrics(project: project, tasks: tasks, milestones: milestones, shortcuts: [], launchers: [], cloudLinks: [])

        try expect(metrics.completionPercentage == 50, "Expected 50% completion")
        try expect(metrics.overdueCount == 1, "Expected 1 overdue task")

        let bundle = ReportBundle(
            title: "Báo cáo Kiểm thử",
            projects: [metrics],
            tasksByProject: [project.id: tasks],
            milestonesByProject: [project.id: milestones],
            shortcutsByProject: [:],
            cloudLinksByProject: [:],
            extraSummaryNote: "Tiến độ đạt 50%, cần xử lý 1 đầu việc quá hạn."
        )

        let md = ReportGenerator.generateMarkdown(bundle: bundle)
        try expect(md.contains("# Báo cáo Kiểm thử") && md.contains("Dự án Báo cáo Việt Nam") && md.contains("50%"), "Markdown invalid")

        let csvData = ReportGenerator.generateCSV(bundle: bundle)
        try expect(csvData.starts(with: [0xEF, 0xBB, 0xBF]), "CSV must start with UTF-8 BOM")
        try expect((String(data: csvData, encoding: .utf8) ?? "").contains("Tích hợp OneDrive & Calendar"), "CSV content missing")

        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        try expect(!pdfData.isEmpty, "PDF data empty")
        let pdfDoc = PDFDocument(data: pdfData)
        try expect(pdfDoc != nil && (pdfDoc?.pageCount ?? 0) >= 1, "Generated PDF invalid")
    }

    static func testOAuthPKCEAndCloudDecoders() throws {
        let pkce = PKCEPair.generate()
        try expect(pkce.verifier.count >= 40 && pkce.challenge.count >= 40, "PKCE length invalid")
        try expect(!pkce.challenge.contains("=") && !pkce.challenge.contains("+") && !pkce.challenge.contains("/"), "PKCE not base64url")

        let graphJSON = """
        {
          "value": [
            { "id": "OD-1", "name": "TaiLieuDuAn", "webUrl": "https://onedrive.live.com/?id=OD-1", "folder": { "childCount": 4 }, "lastModifiedDateTime": "2026-12-30T10:00:00Z" },
            { "id": "OD-2", "name": "BaoCao.xlsx", "webUrl": "https://onedrive.live.com/?id=OD-2", "size": 24576, "file": { "mimeType": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" } }
          ]
        }
        """.data(using: .utf8)!
        let oneDriveItems = try OneDriveService.parseGraphDriveItems(from: graphJSON)
        try expect(oneDriveItems.count == 2 && oneDriveItems[0].isFolder && !oneDriveItems[1].isFolder && oneDriveItems[1].sizeBytes == 24576, "OneDrive Graph parse failed")

        let gcalJSON = """
        {
          "items": [
            {
              "id": "evt-1",
              "summary": "Họp Review ProjectHub",
              "description": "Chốt tiến độ tuần",
              "htmlLink": "https://calendar.google.com/event?eid=1",
              "start": { "dateTime": "2026-12-31T09:00:00+07:00" },
              "end": { "dateTime": "2026-12-31T10:00:00+07:00" }
            }
          ]
        }
        """.data(using: .utf8)!
        let calEvents = try GoogleService.parseGoogleCalendarEvents(from: gcalJSON)
        try expect(calEvents.count == 1 && calEvents[0].title == "Họp Review ProjectHub" && calEvents[0].source == .googleCalendar, "Google Calendar parse failed")

        let gdriveJSON = """
        {
          "files": [
            { "id": "gd-1", "name": "Spec.pdf", "mimeType": "application/pdf", "webViewLink": "https://drive.google.com/file/d/gd-1/view", "size": "102400" }
          ]
        }
        """.data(using: .utf8)!
        let driveItems = try GoogleService.parseGoogleDriveFiles(from: gdriveJSON)
        try expect(driveItems.count == 1 && driveItems[0].provider == .googleDrive && driveItems[0].sizeBytes == 102400, "Google Drive parse failed")
    }

    static func testSampleDataSeeder() throws {
        let db = try SQLiteDatabase(path: ":memory:")
        try SampleDataSeeder.seedIfEmpty(database: db)
        let firstCount = try db.fetchProjects().count
        try expect(firstCount == 2, "Expected 2 seeded projects")
        try SampleDataSeeder.seedIfEmpty(database: db)
        try expect(db.fetchProjects().count == firstCount, "Seeder should be idempotent")
    }
}
