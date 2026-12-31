import AppKit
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
            ("SQLite v2 subtasks CRUD, cascade & surgical notes update", testSubtasksAndSurgicalNotesUpdate),
            ("SQLite duplicateProject clones structure & resets progress", testDuplicateProject),
            ("SQLite online hot backup, restore, pruning & JSON import/export", testSQLiteBackupAndRestore),
            ("Finder bookmark survives file rename on macOS", testFinderBookmarkSurvival),
            ("ReportGenerator outputs Markdown, Weekly Summary, UTF-8 BOM CSV & valid PDF", testReportGeneration),
            ("ActiveTaskTimer, ProjectTemplate & OAuthSettings backward compatibility", testTimerTemplatesAndSettingsCompat),
            ("UserProfile personalization, avatar processing, SQLite v3 & report author", testUserPersonalizationAndAvatar),
            ("Project logo SQLite v4, duplicate, JSON compat & fast overdue check", testProjectLogoAndFastOverdue),
            ("UpdateService SemVer, GitHub Releases parser & Local .app bundle monitor", testUpdateServiceSemVerGitHubAndLocalBundle),
            ("PKCE S256 & Microsoft Graph / Google API payload parsing", testOAuthPKCEAndCloudDecoders),
            ("SmartInputParser shorthand tasks, URL classifier & project code generator", testSmartInputParserAndURLClassifier),
            ("ColorHex utilities, adaptive themes & UserProfile theme persistence", testColorSystemAndWorkspaceThemes),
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

        // Test JSON Snapshot Import (replaceExisting = true)
        let db2 = try SQLiteDatabase(path: ":memory:")
        let imported = try db2.importSnapshotJSON(jsonData, replaceExisting: true)
        try expect(imported.projects == 1 && imported.tasks == 1, "JSON import count mismatch")
        try expect(db2.fetchProjects().first?.name == "Dự án Quan Trọng", "Imported project mismatch")

        // Test Backup Retention Pruning
        let pruneDir = tempDir.appendingPathComponent("prune", isDirectory: true)
        try FileManager.default.createDirectory(at: pruneDir, withIntermediateDirectories: true)
        for i in 1...8 {
            let f = pruneDir.appendingPathComponent(String(format: "projecthub-2026010%d.sqlite", i))
            try Data("snap-\(i)".utf8).write(to: f)
        }
        SQLiteDatabase.pruneBackups(in: pruneDir, prefix: "projecthub-", keepLatest: 3)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: pruneDir.path)
        try expect(remaining.count == 3, "Expected 3 backups remaining after pruning, got \(remaining.count)")
    }

    static func testSubtasksAndSurgicalNotesUpdate() throws {
        let db = try SQLiteDatabase(path: ":memory:")
        var project = Project(name: "Dự án Checklist", code: "CHK-01", notes: "Ghi chú ban đầu", status: .active)
        try db.saveProject(project)

        // Simulate status change followed by surgical notes update
        project.status = .completed
        try db.saveProject(project)
        try db.updateProjectNotes(id: project.id, notes: "## Ghi chú mới\n- [x] Đã kiểm tra")

        let loaded = try db.fetchProjects().first
        try expect(loaded?.status == .completed, "Surgical notes update must not overwrite project status")
        try expect(loaded?.notes.contains("Ghi chú mới") == true, "Notes should be updated")

        let task = TaskItem(projectId: project.id, title: "Triển khai Checklist")
        try db.saveTask(task)

        var sub1 = TaskSubtask(taskId: task.id, title: "Bước 1", isCompleted: false, sortOrder: 0)
        let sub2 = TaskSubtask(taskId: task.id, title: "Bước 2", isCompleted: true, sortOrder: 1)
        try db.saveSubtask(sub1)
        try db.saveSubtask(sub2)

        try expect(db.fetchSubtasks(taskId: task.id).count == 2, "Expected 2 subtasks")
        sub1.isCompleted = true
        try db.saveSubtask(sub1)
        try expect(db.fetchSubtasks(taskId: task.id).filter(\.isCompleted).count == 2, "Subtask toggle failed")

        try db.deleteTask(id: task.id)
        try expect(db.fetchSubtasks(taskId: task.id).isEmpty, "Subtasks should cascade delete with task")
    }

    static func testDuplicateProject() throws {
        let db = try SQLiteDatabase(path: ":memory:")
        let src = Project(name: "Dự án Gốc", code: "ORG-1", status: .completed)
        try db.saveProject(src)
        let srcTask = TaskItem(projectId: src.id, title: "Công việc 1", status: .done, priority: .high, estimatedHours: 4.0, actualHours: 3.5)
        try db.saveTask(srcTask)
        try db.saveSubtask(TaskSubtask(taskId: srcTask.id, title: "Việc con A", isCompleted: true))
        try db.saveMilestone(Milestone(projectId: src.id, title: "Mốc 1", dueDate: Date(), isCompleted: true))
        try db.saveAppLauncher(AppLauncher(projectId: src.id, label: "Terminal", appPath: "/System/Applications/Utilities/Terminal.app", autoLaunch: true))

        let copy = try db.duplicateProject(sourceId: src.id)
        try expect(copy.id != src.id, "Duplicate must have a new UUID")
        try expect(copy.status == .active, "Duplicate project status should reset to active")

        let copiedTasks = try db.fetchTasks(projectId: copy.id)
        try expect(copiedTasks.count == 1, "Expected 1 duplicated task")
        try expect(copiedTasks[0].status == .todo && copiedTasks[0].actualHours == 0 && copiedTasks[0].estimatedHours == 4.0, "Duplicated task progress should reset while preserving estimate")

        let copiedSubs = try db.fetchSubtasks(taskId: copiedTasks[0].id)
        try expect(copiedSubs.count == 1 && !copiedSubs[0].isCompleted, "Duplicated subtask should reset to unchecked")

        let copiedMs = try db.fetchMilestones(projectId: copy.id)
        try expect(copiedMs.count == 1 && !copiedMs[0].isCompleted, "Duplicated milestone should reset to incomplete")
        try expect(db.fetchAppLaunchers(projectId: copy.id).count == 1, "Duplicated launchers missing")
    }

    static func testTimerTemplatesAndSettingsCompat() throws {
        // ActiveTaskTimer formatting & pause behavior
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let running = ActiveTaskTimer(taskId: UUID(), projectId: UUID(), startedAt: start, accumulatedSeconds: 0, isPaused: false)
        try expect(running.formattedElapsed(at: start.addingTimeInterval(125)) == "02:05", "Expected 02:05 formatting")
        try expect(running.formattedElapsed(at: start.addingTimeInterval(3665)) == "1:01:05", "Expected 1:01:05 formatting")

        let paused = ActiveTaskTimer(taskId: UUID(), projectId: UUID(), startedAt: start, accumulatedSeconds: 90, isPaused: true)
        try expect(Int(paused.elapsedSeconds(at: start.addingTimeInterval(500))) == 90, "Paused timer must stay frozen")

        // ProjectTemplates populated
        try expect(!ProjectTemplate.software.starterTasks.isEmpty && !ProjectTemplate.software.starterMilestones.isEmpty, "Software template should provide starter items")
        try expect(ProjectTemplate.blank.starterTasks.isEmpty, "Blank template should have no starter tasks")

        // Backward-compatible OAuthSettings decode (v1 JSON without lastAutoBackupAt)
        let legacyJSON = """
        {"microsoftClientId":"abc","microsoftTenantId":"common","googleClientId":"xyz","googleClientSecret":"","preferredBackupFolder":"","autoBackupToOneDrive":true}
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(OAuthSettings.self, from: legacyJSON)
        try expect(decoded.microsoftClientId == "abc" && decoded.lastAutoBackupAt == nil, "Legacy OAuthSettings decode failed")
    }

    static func testUserPersonalizationAndAvatar() throws {
        // 1. Initials, shortName & greeting formatting
        var profile = UserProfile(
            displayName: "Nguyễn Minh Trúc",
            roleTitle: "Product Lead",
            organization: "Studio",
            email: "truc@example.com",
            bioOrMotto: "Tập trung hoàn thiện từng cột mốc",
            statusEmoji: "🎯",
            statusText: "Đang tập trung",
            avatarKind: .initials,
            avatarColorHex: "#1F8A65",
            workspaceName: "Truc Workspace",
            appearanceMode: .dark,
            accentColorHex: "#5B5CE6",
            greetingStyle: .custom,
            customGreeting: "Chào mừng trở lại, {name}!"
        )
        try expect(profile.initials == "MT", "Expected Vietnamese 3-word initials MT, got \(profile.initials)")
        try expect(profile.shortName == "Minh Trúc", "Expected shortName 'Minh Trúc', got \(profile.shortName)")
        try expect(profile.formattedGreeting() == "Chào mừng trở lại, Minh Trúc!", "Custom greeting interpolation failed")
        try expect(profile.formattedStatus == "🎯 Đang tập trung", "Formatted status mismatch")

        var singleName = UserProfile(displayName: "An")
        try expect(singleName.initials == "AN", "Single-word initials mismatch")
        singleName.greetingStyle = .minimal
        singleName.workspaceName = "ProjectHub"
        try expect(singleName.formattedGreeting() == "An", "Minimal greeting fallback mismatch")

        // 2. Avatar image cropping & downscaling (600x300 rectangular -> 256x256 square)
        let sampleImg = NSImage(size: NSSize(width: 600, height: 300))
        sampleImg.lockFocus()
        NSColor.systemBlue.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 600, height: 300)).fill()
        sampleImg.unlockFocus()

        let processedData = MacOSBridge.processAvatarImage(nsImage: sampleImg, maxDimension: 256)
        try expect(processedData != nil && !(processedData?.isEmpty ?? true), "Avatar processing returned empty data")
        if let processedData, let decodedImg = NSImage(data: processedData),
           let rep = decodedImg.representations.first {
            try expect(rep.pixelsWide == 256 && rep.pixelsHigh == 256, "Processed avatar should be 256x256, got \(rep.pixelsWide)x\(rep.pixelsHigh)")
        } else {
            throw TestFailure.failed("Could not decode processed avatar NSImage")
        }

        profile.avatarKind = .photo
        profile.avatarImageData = processedData

        // 3. SQLite v3 persistence + BLOB avatar roundtrip + JSON Snapshot export/import
        let db = try SQLiteDatabase(path: ":memory:")
        try expect(!(try db.hasSavedUserProfile()), "Fresh DB should not have saved profile yet")
        try db.saveUserProfile(profile)
        try expect(try db.hasSavedUserProfile(), "Profile should exist after save")

        let loaded = try db.loadUserProfile()
        try expect(loaded.displayName == "Nguyễn Minh Trúc", "Loaded displayName mismatch")
        try expect(loaded.accentColorHex == "#5B5CE6" && loaded.appearanceMode == .dark, "Loaded theme settings mismatch")
        try expect(loaded.avatarKind == .photo && loaded.avatarImageData == processedData, "Loaded avatar BLOB mismatch")

        let snapshotData = try db.exportSnapshotJSON()
        let db2 = try SQLiteDatabase(path: ":memory:")
        _ = try db2.importSnapshotJSON(snapshotData, replaceExisting: true)
        let importedProfile = try db2.loadUserProfile()
        try expect(importedProfile.displayName == "Nguyễn Minh Trúc" && importedProfile.avatarImageData == processedData, "Snapshot userProfile roundtrip failed")

        // 4. Backward-compatible UserProfile JSON decode (minimal payload)
        let minimalProfileJSON = Data(#"{"displayName":"Minh"}"#.utf8)
        let decodedMin = try JSONDecoder().decode(UserProfile.self, from: minimalProfileJSON)
        try expect(decodedMin.displayName == "Minh" && decodedMin.appearanceMode == .system && decodedMin.includeAuthorInReports, "Minimal UserProfile decode failed")

        // 5. ReportGenerator attribution with author + avatar
        let project = Project(name: "Dự án Cá nhân hóa", code: "PER-01")
        let metrics = ProjectMetrics(project: project, tasks: [], milestones: [], shortcuts: [], launchers: [], cloudLinks: [])
        let author = ReportAuthor(
            displayName: profile.displayName,
            roleTitle: profile.roleTitle,
            organization: profile.organization,
            email: profile.email,
            avatarImageData: processedData,
            accentColorHex: profile.accentColorHex
        )
        let bundle = ReportBundle(
            title: "Báo cáo có tác giả",
            projects: [metrics],
            tasksByProject: [:],
            milestonesByProject: [:],
            shortcutsByProject: [:],
            cloudLinksByProject: [:],
            author: author
        )
        let md = ReportGenerator.generateMarkdown(bundle: bundle)
        try expect(md.contains("Nguyễn Minh Trúc") && md.contains("Product Lead"), "Markdown missing author info")
        let weekly = ReportGenerator.generateWeeklySummary(bundle: bundle)
        try expect(weekly.contains("Nguyễn Minh Trúc"), "Weekly summary missing author info")
        let pdfData = ReportGenerator.generatePDF(bundle: bundle)
        let pdfDoc = PDFDocument(data: pdfData)
        try expect(pdfDoc != nil && (pdfDoc?.pageCount ?? 0) >= 1, "PDF with author avatar failed to render")
    }

    static func testProjectLogoAndFastOverdue() throws {
        // 1. Create a sample square logo image and process it
        let logoImg = NSImage(size: NSSize(width: 200, height: 200))
        logoImg.lockFocus()
        NSColor.systemIndigo.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 200, height: 200), xRadius: 32, yRadius: 32).fill()
        logoImg.unlockFocus()
        guard let logoData = MacOSBridge.processAvatarImage(nsImage: logoImg, maxDimension: 128), !logoData.isEmpty else {
            throw TestFailure.failed("Failed to process project logo image")
        }

        // 2. SQLite v4 logo_data persistence + duplicateProject + JSON Snapshot roundtrip
        let db = try SQLiteDatabase(path: ":memory:")
        let proj = Project(name: "Dự án Logo", code: "LGO-01", colorHex: "#5B5CE6", iconName: "cube.fill", logoImageData: logoData)
        try db.saveProject(proj)
        let loaded = try db.fetchProjects().first
        try expect(loaded?.logoImageData == logoData, "Loaded project logo_data mismatch")

        let cloned = try db.duplicateProject(sourceId: proj.id)
        try expect(cloned.logoImageData == logoData, "Duplicated project should preserve custom logo")

        let snap = try db.exportSnapshotJSON()
        let db2 = try SQLiteDatabase(path: ":memory:")
        _ = try db2.importSnapshotJSON(snap, replaceExisting: true)
        let importedProj = try db2.fetchProjects().first(where: { $0.id == proj.id })
        try expect(importedProj?.logoImageData == logoData, "JSON snapshot roundtrip should preserve project logo")

        // 3. Backward-compatible Project JSON decoding without logoImageData
        let legacyJSON = Data("""
        {"id":"\(UUID().uuidString)","name":"Legacy","code":"OLD","summary":"","notes":"","status":"active","priority":"medium","colorHex":"#2F66D0","iconName":"folder.fill","clientOrOwner":"","createdAt":0,"updatedAt":0}
        """.utf8)
        let legacyProject = try JSONDecoder().decode(Project.self, from: legacyJSON)
        try expect(legacyProject.name == "Legacy" && legacyProject.logoImageData == nil, "Legacy Project JSON decode failed")

        // 4. Fast isOverdue(relativeTo:) check
        let startOfToday = Calendar.current.startOfDay(for: Date())
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: startOfToday)!
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: startOfToday)!
        let overdueTask = TaskItem(projectId: proj.id, title: "Trễ hạn", status: .inProgress, dueDate: yesterday)
        let donePastTask = TaskItem(projectId: proj.id, title: "Đã xong", status: .done, dueDate: yesterday)
        let futureTask = TaskItem(projectId: proj.id, title: "Tương lai", status: .todo, dueDate: tomorrow)
        try expect(overdueTask.isOverdue(relativeTo: startOfToday), "Expected overdueTask to be overdue")
        try expect(!donePastTask.isOverdue(relativeTo: startOfToday), "Completed task must never be overdue")
        try expect(!futureTask.isOverdue(relativeTo: startOfToday), "Future task must not be overdue")

        // 5. Wide logo processing preserves square output canvas with aspect-fit (no edge clipping)
        let wideLogo = NSImage(size: NSSize(width: 400, height: 120))
        wideLogo.lockFocus()
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 400, height: 120).fill()
        wideLogo.unlockFocus()
        let processedLogoData = MacOSBridge.processLogoImage(nsImage: wideLogo, maxDimension: 256)
        try expect(processedLogoData != nil, "processLogoImage should produce valid image data")
        if let processedLogoData, let rep = NSBitmapImageRep(data: processedLogoData) {
            try expect(rep.pixelsWide == 256 && rep.pixelsHigh == 256, "Logo output should be 256x256 square canvas")
            // Top edge (letterbox padding) must be transparent instead of center-cropped solid blue
            let topEdgeAlpha = rep.colorAt(x: 128, y: 4)?.alphaComponent ?? 1.0
            try expect(topEdgeAlpha < 0.1, "Wide logo should be aspect-fit with transparent letterbox, not cropped")
        }

        // 6. All ProjectTemplate defaultIcon values must be valid macOS SF Symbols
        for tpl in ProjectTemplate.allCases {
            try expect(
                NSImage(systemSymbolName: tpl.defaultIcon, accessibilityDescription: nil) != nil,
                "Invalid SF Symbol in ProjectTemplate.\(tpl.rawValue): \(tpl.defaultIcon)"
            )
        }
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

        let subtasks = [
            TaskSubtask(taskId: tasks[0].id, title: "Dựng layout", isCompleted: true),
            TaskSubtask(taskId: tasks[0].id, title: "Kiểm tra Dark Mode", isCompleted: false)
        ]
        let bundle = ReportBundle(
            title: "Báo cáo Kiểm thử",
            projects: [metrics],
            tasksByProject: [project.id: tasks],
            subtasksByTask: [tasks[0].id: subtasks],
            milestonesByProject: [project.id: milestones],
            shortcutsByProject: [:],
            cloudLinksByProject: [:],
            extraSummaryNote: "Tiến độ đạt 50%, cần xử lý 1 đầu việc quá hạn."
        )

        let md = ReportGenerator.generateMarkdown(bundle: bundle)
        try expect(md.contains("# Báo cáo Kiểm thử") && md.contains("Dự án Báo cáo Việt Nam") && md.contains("50%") && md.contains("1/2"), "Markdown invalid")

        let weekly = ReportGenerator.generateWeeklySummary(bundle: bundle)
        try expect(weekly.contains("CẬP NHẬT TIẾN ĐỘ") && weekly.contains("50%"), "Weekly summary invalid")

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

    static func testUpdateServiceSemVerGitHubAndLocalBundle() throws {
        // 1. SemanticVersion parsing & comparison
        let v120 = SemanticVersion(parsing: "v1.2.0")!
        let v121 = SemanticVersion(parsing: "1.2.1")!
        let v1100 = SemanticVersion(parsing: "1.10.0")!
        let v120Beta = SemanticVersion(parsing: "1.2.0-beta.1")!
        try expect(v120 == SemanticVersion(parsing: "1.2.0")!, "v-prefix should normalize")
        try expect(v120 < v121 && v121 < v1100, "Numeric SemVer ordering failed")
        try expect(v120Beta < v120, "Prerelease should sort before stable")

        // 2. GitHub Release JSON parsing
        let newerJSON = """
        {
          "tag_name": "v1.3.0",
          "name": "ProjectHub v1.3.0 — Auto Update",
          "body": "## Có gì mới\\n- Hỗ trợ thông báo cập nhật tự động",
          "html_url": "https://github.com/nmtrucworking/project-hub/releases/tag/v1.3.0",
          "draft": false,
          "prerelease": false,
          "published_at": "2026-12-31T15:00:00Z",
          "assets": [
            { "name": "ProjectHub-1.3.0.dmg", "browser_download_url": "https://github.com/nmtrucworking/project-hub/releases/download/v1.3.0/ProjectHub-1.3.0.dmg" }
          ]
        }
        """.data(using: .utf8)!
        let parsed = try UpdateService.parseGitHubRelease(data: newerJSON, currentVersion: "1.2.0")
        try expect(parsed != nil, "Expected update for 1.2.0 -> 1.3.0")
        try expect(parsed?.latestVersion == "1.3.0", "Parsed latest version mismatch")
        try expect(parsed?.downloadURL?.absoluteString.hasSuffix(".dmg") == true, "Should pick .dmg asset as downloadURL")

        let upToDate = try UpdateService.parseGitHubRelease(data: newerJSON, currentVersion: "1.3.0")
        try expect(upToDate == nil, "Should return nil when already on latest version")

        // 3. Local .app Bundle change detection
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProjectHubUpdateTest-\(UUID().uuidString)", isDirectory: true)
        let fakeApp = tempDir.appendingPathComponent("ProjectHub.app", isDirectory: true)
        let macosDir = fakeApp.appendingPathComponent("Contents/MacOS", isDirectory: true)
        let infoURL = fakeApp.appendingPathComponent("Contents/Info.plist")
        let binURL = macosDir.appendingPathComponent("ProjectHub")
        try FileManager.default.createDirectory(at: macosDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        func writeFakeApp(version: String, build: String, modDate: Date) throws {
            let plist: [String: Any] = [
                "CFBundleShortVersionString": version,
                "CFBundleVersion": build,
                "CFBundleExecutable": "ProjectHub"
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: infoURL)
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binURL)
            try FileManager.default.setAttributes([.posixPermissions: 0o755, .modificationDate: modDate], ofItemAtPath: binURL.path)
        }

        let t0 = Date().addingTimeInterval(-60)
        try writeFakeApp(version: "1.2.0", build: "2", modDate: t0)
        guard let launched = UpdateService.readBundleSnapshot(at: fakeApp) else {
            throw TestFailure.failed("Failed to read initial fake bundle snapshot")
        }
        try expect(UpdateService.detectLocalBundleUpdate(launched: launched, bundleURL: fakeApp) == nil, "No update expected before rebuild")

        // Simulate rebuild to v1.3.0 (5 seconds ago so 1s stability check passes)
        try writeFakeApp(version: "1.3.0", build: "3", modDate: Date().addingTimeInterval(-5))
        let detected = UpdateService.detectLocalBundleUpdate(launched: launched, bundleURL: fakeApp)
        try expect(detected != nil && detected?.source == .localBundle && detected?.latestVersion == "1.3.0", "Local bundle update v1.3.0 should be detected")

        // 4. Backward-compatible OAuthSettings defaults for update config
        let legacy = """
        {"microsoftClientId":"","microsoftTenantId":"common","googleClientId":"","googleClientSecret":"","preferredBackupFolder":"","autoBackupToOneDrive":true}
        """.data(using: .utf8)!
        let decodedSettings = try JSONDecoder().decode(OAuthSettings.self, from: legacy)
        try expect(decodedSettings.autoCheckUpdates == true && decodedSettings.updateGitHubRepo == "nmtrucworking/project-hub", "Update settings defaults failed")
    }

    static func testSmartInputParserAndURLClassifier() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 7 * 3600) ?? .current
        let ref = cal.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 10, minute: 0))!

        // 1. Plain title without tokens remains untouched
        let plain = QuickTaskParser.parse("Họp chốt kế hoạch tháng 6", relativeTo: ref, calendar: cal)
        try expect(plain.title == "Họp chốt kế hoạch tháng 6", "Plain title altered: \(plain.title)")
        try expect(!plain.hasExtractedMetadata, "Plain title should have no metadata")

        // 2. Vietnamese shorthand tokens
        let vn = QuickTaskParser.parse("Gửi báo cáo Q2 !cao @mai #BáoCáo #PDF ~1.5h", relativeTo: ref, calendar: cal)
        try expect(vn.title == "Gửi báo cáo Q2", "Expected stripped title, got \(vn.title)")
        try expect(vn.priority == .high, "Expected .high priority")
        try expect(vn.tags == ["BáoCáo", "PDF"], "Expected tags [BáoCáo, PDF], got \(vn.tags)")
        try expect(vn.estimatedHours == 1.5, "Expected 1.5h")
        try expect(vn.dueDate != nil && cal.component(.day, from: vn.dueDate!) == 11, "Expected tomorrow (day 11)")

        // 3. Urgent + explicit date + minutes
        let urg = QuickTaskParser.parse("Fix bug thanh toán !khẩn @25/06 ~30m", relativeTo: ref, calendar: cal)
        try expect(urg.title == "Fix bug thanh toán", "Title mismatch")
        try expect(urg.priority == .urgent, "Expected .urgent")
        try expect(urg.estimatedHours == 0.5, "Expected 0.5h for 30m")
        try expect(urg.dueDate != nil && cal.component(.day, from: urg.dueDate!) == 25 && cal.component(.month, from: urg.dueDate!) == 6, "Expected 25/06")

        // 4. Smart URL Classifier
        let figma = SmartURLClassifier.classify("https://www.figma.com/design/abc123/Mobile-App-Checkout")
        try expect(figma?.provider == .web && figma?.title == "Figma · Mobile App Checkout", "Figma parse failed: \(String(describing: figma))")

        let gh = SmartURLClassifier.classify("https://github.com/nmtrucworking/project-hub/pull/12")
        try expect(gh?.title == "GitHub · nmtrucworking/project-hub #12", "GitHub PR parse failed: \(String(describing: gh))")

        let sheets = SmartURLClassifier.classify("docs.google.com/spreadsheets/d/12345/edit")
        try expect(sheets?.provider == .googleDrive && sheets?.title == "Google Sheets", "Google Sheets parse failed")

        let od = SmartURLClassifier.classify("https://1drv.ms/x/s!abc/Budget.xlsx")
        try expect(od?.provider == .oneDrive && od?.title == "Budget.xlsx", "OneDrive parse failed")

        let notion = SmartURLClassifier.classify("https://www.notion.so/workspace/Product-Spec-0123456789abcdef0123456789abcdef")
        try expect(notion?.provider == .notion && notion?.title == "Notion · Product Spec", "Notion parse failed: \(String(describing: notion))")

        try expect(SmartURLClassifier.classify("đây không phải đường dẫn") == nil, "Plain text must not classify as URL")

        // 5. Project code suggestion
        try expect(SmartProjectCodeGenerator.suggest(from: "Ứng dụng Mobile") == "UDM", "Code suggestion mismatch")
        try expect(SmartProjectCodeGenerator.suggest(from: "Triển khai Hệ thống ERP") == "TKHT", "Multi-word code mismatch")
    }

    static func testColorSystemAndWorkspaceThemes() throws {
        // 1. Hex normalization (3-digit, 6-digit, whitespace, invalid)
        try expect(ColorHex.normalize("#abc") == "#AABBCC", "3-digit hex normalize failed")
        try expect(ColorHex.normalize("  2f66d0 ") == "#2F66D0", "6-digit hex normalize failed")
        try expect(ColorHex.normalize("not-a-color") == nil, "Invalid hex must return nil")
        try expect(ColorHex.normalize("#12345") == nil, "5-digit hex must return nil")

        // 2. WCAG contrast / luminance detection
        try expect(ColorHex.isLight("#FFFFFF"), "White must be light")
        try expect(ColorHex.isLight("#FDE047"), "Bright yellow must be light")
        try expect(!ColorHex.isLight("#2F66D0"), "Cobalt must not be light")
        try expect(!ColorHex.isLight("#141626"), "Midnight must not be light")

        // 3. Blending & HSL roundtrip
        let mid = ColorHex.blend("#000000", with: "#FFFFFF", ratio: 0.5)
        try expect(mid == "#808080", "Expected #808080 midpoint blend, got \(mid)")
        if let hsl = ColorHex.hsl(from: "#E85D4A") {
            let back = ColorHex.fromHSL(h: hsl.h, s: hsl.s, l: hsl.l)
            try expect(back == "#E85D4A", "HSL roundtrip mismatch: \(back)")
        } else {
            throw TestFailure.failed("HSL conversion returned nil")
        }

        // 4. Adaptive custom surface derivation preserves light/dark legibility for ANY input color
        let lightSurfaces = ColorHex.deriveAdaptiveSurfaces(from: "#141626", isDark: false, vibrancy: .balanced)
        let darkSurfaces = ColorHex.deriveAdaptiveSurfaces(from: "#F7F3EA", isDark: true, vibrancy: .balanced)
        try expect(ColorHex.isLight(lightSurfaces.canvas), "Light mode custom surface must stay light: \(lightSurfaces.canvas)")
        try expect(!ColorHex.isLight(darkSurfaces.canvas), "Dark mode custom surface must stay dark: \(darkSurfaces.canvas)")

        // 5. Deterministic tag color (case-insensitive, trimmed, stable)
        let tagA = ColorHex.deterministicTagHex(for: "  Design ")
        let tagB = ColorHex.deterministicTagHex(for: "design")
        try expect(tagA == tagB && ColorHex.normalize(tagA) != nil, "Tag color must be deterministic & valid hex")

        // 6. UserProfile theme persistence, recent colors dedup/cap & SQLite roundtrip
        var profile = UserProfile(displayName: "Color Tester")
        profile.colorTheme = .customSurface
        profile.colorVibrancy = .expressive
        profile.useSystemAccentColor = true
        profile.customSurfaceHex = "#F5EDE2"
        profile.colorfulTagsEnabled = false
        for idx in 0..<12 {
            profile.recordRecentColor(String(format: "#%02X44AA", idx * 20), limit: 10)
        }
        profile.recordRecentColor("#e85d4a", limit: 10)
        profile.recordRecentColor("#E85D4A", limit: 10)
        try expect(profile.recentColorsHex.count == 10, "Recent colors should cap at 10, got \(profile.recentColorsHex.count)")
        try expect(profile.recentColorsHex.first == "#E85D4A", "Most recent color should be first & normalized")

        let db = try SQLiteDatabase(path: ":memory:")
        try db.saveUserProfile(profile)
        let loaded = try db.loadUserProfile()
        try expect(loaded.colorTheme == .customSurface, "Persisted colorTheme mismatch")
        try expect(loaded.colorVibrancy == .expressive, "Persisted colorVibrancy mismatch")
        try expect(loaded.useSystemAccentColor == true, "Persisted useSystemAccentColor mismatch")
        try expect(loaded.customSurfaceHex == "#F5EDE2", "Persisted customSurfaceHex mismatch")
        try expect(loaded.colorfulTagsEnabled == false, "Persisted colorfulTagsEnabled mismatch")
        try expect(loaded.recentColorsHex == profile.recentColorsHex, "Persisted recentColorsHex mismatch")

        // 7. Legacy UserProfile JSON without theme fields decodes safely with refined defaults
        let legacyData = Data(##"{"displayName":"Legacy User","accentColorHex":"#5B5CE6"}"##.utf8)
        let decodedLegacy = try JSONDecoder().decode(UserProfile.self, from: legacyData)
        try expect(decodedLegacy.colorTheme == .tinted && decodedLegacy.colorVibrancy == .balanced && decodedLegacy.colorfulTagsEnabled, "Legacy theme defaults mismatch")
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
