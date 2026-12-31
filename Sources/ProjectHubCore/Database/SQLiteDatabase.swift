import Foundation
import SQLite3

public enum DatabaseError: LocalizedError, Sendable {
    case openFailed(String)
    case prepareFailed(String)
    case executionFailed(String)
    case backupFailed(String)
    case invalidData(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Không thể mở cơ sở dữ liệu SQLite: \(msg)"
        case .prepareFailed(let msg): return "Lỗi chuẩn bị truy vấn SQL: \(msg)"
        case .executionFailed(let msg): return "Lỗi thực thi SQL: \(msg)"
        case .backupFailed(let msg): return "Lỗi sao lưu/khôi phục SQLite: \(msg)"
        case .invalidData(let msg): return "Dữ liệu không hợp lệ: \(msg)"
        }
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class SQLiteDatabase: @unchecked Sendable {
    public let databasePath: String
    private var db: OpaquePointer?
    private let lock = NSRecursiveLock()

    public static func defaultDatabaseURL() throws -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ProjectHub", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("projecthub.sqlite")
    }

    public init(path: String) throws {
        self.databasePath = path
        if path != ":memory:" {
            let parent = URL(fileURLWithPath: path).deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        }

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let rc = sqlite3_open_v2(path, &handle, flags, nil)
        guard rc == SQLITE_OK, let opened = handle else {
            let errMsg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            if let handle { sqlite3_close(handle) }
            throw DatabaseError.openFailed(errMsg)
        }
        self.db = opened
        try configurePragmas()
        try runMigrations()
    }

    deinit {
        lock.lock()
        defer { lock.unlock() }
        if let db {
            sqlite3_close_v2(db)
            self.db = nil
        }
    }

    private func configurePragmas() throws {
        try execute("PRAGMA foreign_keys = ON;")
        if databasePath != ":memory:" {
            try execute("PRAGMA journal_mode = WAL;")
        }
        try execute("PRAGMA synchronous = NORMAL;")
        try execute("PRAGMA busy_timeout = 5000;")
    }

    private func lastErrorMessage() -> String {
        guard let db else { return "Database closed" }
        return String(cString: sqlite3_errmsg(db))
    }

    public func execute(_ sql: String) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw DatabaseError.openFailed("Database handle is nil") }
        var errMsg: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(db, sql, nil, nil, &errMsg)
        if rc != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? lastErrorMessage()
            if let errMsg { sqlite3_free(errMsg) }
            throw DatabaseError.executionFailed("\(message) [SQL: \(sql)]")
        }
    }

    private func withStatement<T>(_ sql: String, _ body: (OpaquePointer) throws -> T) throws -> T {
        lock.lock()
        defer { lock.unlock() }
        guard let db else { throw DatabaseError.openFailed("Database handle is nil") }
        var stmt: OpaquePointer?
        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard rc == SQLITE_OK, let statement = stmt else {
            throw DatabaseError.prepareFailed("\(lastErrorMessage()) [SQL: \(sql)]")
        }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    // MARK: - Binding & Reading Helpers

    private func bindText(_ stmt: OpaquePointer, _ index: Int32, _ value: String?) {
        if let value {
            sqlite3_bind_text(stmt, index, value, -1, sqliteTransient)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindBlob(_ stmt: OpaquePointer, _ index: Int32, _ data: Data?) {
        if let data {
            _ = data.withUnsafeBytes { rawBuffer in
                sqlite3_bind_blob(stmt, index, rawBuffer.baseAddress, Int32(data.count), sqliteTransient)
            }
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func bindDate(_ stmt: OpaquePointer, _ index: Int32, _ date: Date?) {
        if let date {
            sqlite3_bind_double(stmt, index, date.timeIntervalSince1970)
        } else {
            sqlite3_bind_null(stmt, index)
        }
    }

    private func readString(_ stmt: OpaquePointer, _ col: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: cStr)
    }

    private func readOptionalString(_ stmt: OpaquePointer, _ col: Int32) -> String? {
        guard sqlite3_column_type(stmt, col) != SQLITE_NULL,
              let cStr = sqlite3_column_text(stmt, col) else { return nil }
        return String(cString: cStr)
    }

    private func readOptionalBlob(_ stmt: OpaquePointer, _ col: Int32) -> Data? {
        guard sqlite3_column_type(stmt, col) != SQLITE_NULL,
              let bytes = sqlite3_column_blob(stmt, col) else { return nil }
        let length = Int(sqlite3_column_bytes(stmt, col))
        return Data(bytes: bytes, count: length)
    }

    private func readDate(_ stmt: OpaquePointer, _ col: Int32) -> Date {
        Date(timeIntervalSince1970: sqlite3_column_double(stmt, col))
    }

    private func readOptionalDate(_ stmt: OpaquePointer, _ col: Int32) -> Date? {
        guard sqlite3_column_type(stmt, col) != SQLITE_NULL else { return nil }
        return Date(timeIntervalSince1970: sqlite3_column_double(stmt, col))
    }

    private func stepDone(_ stmt: OpaquePointer) throws {
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE else {
            throw DatabaseError.executionFailed(lastErrorMessage())
        }
    }

    // MARK: - Migrations

    private func runMigrations() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS schema_migrations (
            version INTEGER PRIMARY KEY,
            applied_at REAL NOT NULL
        );
        """)

        let currentVersion: Int = try withStatement("SELECT COALESCE(MAX(version), 0) FROM schema_migrations;") { stmt in
            guard sqlite3_step(stmt) == SQLITE_ROW else { return 0 }
            return Int(sqlite3_column_int(stmt, 0))
        }

        if currentVersion < 1 {
            try execute("""
            CREATE TABLE IF NOT EXISTS projects (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                code TEXT NOT NULL DEFAULT '',
                summary TEXT NOT NULL DEFAULT '',
                notes TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'active',
                priority TEXT NOT NULL DEFAULT 'medium',
                color_hex TEXT NOT NULL DEFAULT '#2563EB',
                icon_name TEXT NOT NULL DEFAULT 'folder.fill',
                client_or_owner TEXT NOT NULL DEFAULT '',
                start_date REAL,
                due_date REAL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS tasks (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                details TEXT NOT NULL DEFAULT '',
                status TEXT NOT NULL DEFAULT 'todo',
                priority TEXT NOT NULL DEFAULT 'medium',
                tags TEXT NOT NULL DEFAULT '',
                due_date REAL,
                estimated_hours REAL NOT NULL DEFAULT 0,
                actual_hours REAL NOT NULL DEFAULT 0,
                sort_order INTEGER NOT NULL DEFAULT 0,
                calendar_event_id TEXT,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_tasks_project_id ON tasks(project_id);
            CREATE INDEX IF NOT EXISTS idx_tasks_due_date ON tasks(due_date);

            CREATE TABLE IF NOT EXISTS milestones (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                details TEXT NOT NULL DEFAULT '',
                due_date REAL NOT NULL,
                is_completed INTEGER NOT NULL DEFAULT 0,
                calendar_event_id TEXT,
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_milestones_project_id ON milestones(project_id);

            CREATE TABLE IF NOT EXISTS finder_shortcuts (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                label TEXT NOT NULL,
                path TEXT NOT NULL,
                bookmark_data BLOB,
                kind TEXT NOT NULL DEFAULT 'folder',
                category TEXT NOT NULL DEFAULT 'Tài liệu',
                open_with_app_path TEXT,
                auto_launch INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_finder_shortcuts_project_id ON finder_shortcuts(project_id);

            CREATE TABLE IF NOT EXISTS app_launchers (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                label TEXT NOT NULL,
                app_path TEXT NOT NULL,
                target_path TEXT,
                arguments TEXT NOT NULL DEFAULT '',
                kind TEXT NOT NULL DEFAULT 'macApp',
                auto_launch INTEGER NOT NULL DEFAULT 0,
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_app_launchers_project_id ON app_launchers(project_id);

            CREATE TABLE IF NOT EXISTS cloud_links (
                id TEXT PRIMARY KEY,
                project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
                provider TEXT NOT NULL DEFAULT 'oneDrive',
                title TEXT NOT NULL,
                remote_id TEXT,
                web_url TEXT NOT NULL,
                local_path TEXT,
                mime_type TEXT,
                notes TEXT NOT NULL DEFAULT '',
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_cloud_links_project_id ON cloud_links(project_id);

            CREATE TABLE IF NOT EXISTS calendar_events (
                id TEXT PRIMARY KEY,
                project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
                external_id TEXT,
                source TEXT NOT NULL DEFAULT 'local',
                title TEXT NOT NULL,
                notes TEXT NOT NULL DEFAULT '',
                start_date REAL NOT NULL,
                end_date REAL NOT NULL,
                location_or_link TEXT NOT NULL DEFAULT '',
                is_all_day INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_calendar_events_start ON calendar_events(start_date);

            CREATE TABLE IF NOT EXISTS activity_logs (
                id TEXT PRIMARY KEY,
                project_id TEXT REFERENCES projects(id) ON DELETE SET NULL,
                action TEXT NOT NULL,
                detail TEXT NOT NULL,
                created_at REAL NOT NULL
            );

            CREATE TABLE IF NOT EXISTS app_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL,
                updated_at REAL NOT NULL
            );
            """)

            try withStatement("INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);") { stmt in
                sqlite3_bind_int(stmt, 1, 1)
                bindDate(stmt, 2, Date())
                try stepDone(stmt)
            }
        }

        if currentVersion < 2 {
            try execute("""
            CREATE TABLE IF NOT EXISTS task_subtasks (
                id TEXT PRIMARY KEY,
                task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                is_completed INTEGER NOT NULL DEFAULT 0,
                sort_order INTEGER NOT NULL DEFAULT 0,
                created_at REAL NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_task_subtasks_task_id ON task_subtasks(task_id);
            """)

            try withStatement("INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);") { stmt in
                sqlite3_bind_int(stmt, 1, 2)
                bindDate(stmt, 2, Date())
                try stepDone(stmt)
            }
        }

        if currentVersion < 3 {
            try execute("""
            CREATE TABLE IF NOT EXISTS user_profile (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                profile_json TEXT NOT NULL,
                avatar_data BLOB,
                updated_at REAL NOT NULL
            );
            """)

            try withStatement("INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);") { stmt in
                sqlite3_bind_int(stmt, 1, 3)
                bindDate(stmt, 2, Date())
                try stepDone(stmt)
            }
        }

        if currentVersion < 4 {
            let hasLogoCol: Bool = try withStatement("PRAGMA table_info(projects);") { stmt in
                while sqlite3_step(stmt) == SQLITE_ROW {
                    if readString(stmt, 1) == "logo_data" {
                        return true
                    }
                }
                return false
            }
            if !hasLogoCol {
                try execute("ALTER TABLE projects ADD COLUMN logo_data BLOB;")
            }

            try withStatement("INSERT INTO schema_migrations (version, applied_at) VALUES (?, ?);") { stmt in
                sqlite3_bind_int(stmt, 1, 4)
                bindDate(stmt, 2, Date())
                try stepDone(stmt)
            }
        }
    }

    // MARK: - Projects

    public func fetchProjects() throws -> [Project] {
        let sql = """
        SELECT id, name, code, summary, notes, status, priority, color_hex, icon_name,
               client_or_owner, start_date, due_date, created_at, updated_at, logo_data
        FROM projects
        ORDER BY updated_at DESC;
        """
        return try withStatement(sql) { stmt in
            var items: [Project] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)) else { continue }
                let project = Project(
                    id: id,
                    name: readString(stmt, 1),
                    code: readString(stmt, 2),
                    summary: readString(stmt, 3),
                    notes: readString(stmt, 4),
                    status: ProjectStatus(rawValue: readString(stmt, 5)) ?? .active,
                    priority: PriorityLevel(rawValue: readString(stmt, 6)) ?? .medium,
                    colorHex: readString(stmt, 7),
                    iconName: readString(stmt, 8),
                    logoImageData: readOptionalBlob(stmt, 14),
                    clientOrOwner: readString(stmt, 9),
                    startDate: readOptionalDate(stmt, 10),
                    dueDate: readOptionalDate(stmt, 11),
                    createdAt: readDate(stmt, 12),
                    updatedAt: readDate(stmt, 13)
                )
                items.append(project)
            }
            return items
        }
    }

    public func saveProject(_ project: Project) throws {
        let sql = """
        INSERT INTO projects (
            id, name, code, summary, notes, status, priority, color_hex, icon_name,
            client_or_owner, start_date, due_date, created_at, updated_at, logo_data
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            name = excluded.name,
            code = excluded.code,
            summary = excluded.summary,
            notes = excluded.notes,
            status = excluded.status,
            priority = excluded.priority,
            color_hex = excluded.color_hex,
            icon_name = excluded.icon_name,
            client_or_owner = excluded.client_or_owner,
            start_date = excluded.start_date,
            due_date = excluded.due_date,
            updated_at = excluded.updated_at,
            logo_data = excluded.logo_data;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, project.id.uuidString)
            bindText(stmt, 2, project.name)
            bindText(stmt, 3, project.code)
            bindText(stmt, 4, project.summary)
            bindText(stmt, 5, project.notes)
            bindText(stmt, 6, project.status.rawValue)
            bindText(stmt, 7, project.priority.rawValue)
            bindText(stmt, 8, project.colorHex)
            bindText(stmt, 9, project.iconName)
            bindText(stmt, 10, project.clientOrOwner)
            bindDate(stmt, 11, project.startDate)
            bindDate(stmt, 12, project.dueDate)
            bindDate(stmt, 13, project.createdAt)
            bindDate(stmt, 14, Date())
            bindBlob(stmt, 15, project.logoImageData)
            try stepDone(stmt)
        }
    }

    public func deleteProject(id: UUID) throws {
        try withStatement("DELETE FROM projects WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    public func updateProjectNotes(id: UUID, notes: String) throws {
        try withStatement("UPDATE projects SET notes = ?, updated_at = ? WHERE id = ?;") { stmt in
            bindText(stmt, 1, notes)
            bindDate(stmt, 2, Date())
            bindText(stmt, 3, id.uuidString)
            try stepDone(stmt)
        }
    }

    public func duplicateProject(sourceId: UUID, newName: String? = nil) throws -> Project {
        lock.lock()
        defer { lock.unlock() }

        guard let source = try fetchProjects().first(where: { $0.id == sourceId }) else {
            throw DatabaseError.invalidData("Không tìm thấy dự án gốc để nhân bản")
        }

        let now = Date()
        var copy = source
        copy.id = UUID()
        copy.name = newName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? newName!.trimmingCharacters(in: .whitespacesAndNewlines)
            : "\(source.name) (Bản sao)"
        copy.code = source.code.isEmpty ? "" : "\(source.code)-COPY"
        copy.status = .active
        copy.createdAt = now
        copy.updatedAt = now

        let srcTasks = try fetchTasks(projectId: sourceId)
        let srcSubtasksByTask = Dictionary(grouping: try fetchSubtasks(), by: \.taskId)
        let srcMilestones = try fetchMilestones(projectId: sourceId)
        let srcShortcuts = try fetchFinderShortcuts(projectId: sourceId)
        let srcLaunchers = try fetchAppLaunchers(projectId: sourceId)
        let srcLinks = try fetchCloudLinks(projectId: sourceId)

        try execute("BEGIN IMMEDIATE;")
        do {
            try saveProject(copy)

            for t in srcTasks {
                let newTaskId = UUID()
                let clonedTask = TaskItem(
                    id: newTaskId,
                    projectId: copy.id,
                    title: t.title,
                    details: t.details,
                    status: .todo,
                    priority: t.priority,
                    tags: t.tags,
                    dueDate: t.dueDate,
                    estimatedHours: t.estimatedHours,
                    actualHours: 0,
                    sortOrder: t.sortOrder,
                    calendarEventId: nil,
                    createdAt: now,
                    updatedAt: now
                )
                try saveTask(clonedTask)

                for sub in srcSubtasksByTask[t.id] ?? [] {
                    let clonedSub = TaskSubtask(
                        id: UUID(),
                        taskId: newTaskId,
                        title: sub.title,
                        isCompleted: false,
                        sortOrder: sub.sortOrder,
                        createdAt: now
                    )
                    try saveSubtask(clonedSub)
                }
            }

            for ms in srcMilestones {
                try saveMilestone(Milestone(
                    id: UUID(),
                    projectId: copy.id,
                    title: ms.title,
                    details: ms.details,
                    dueDate: ms.dueDate,
                    isCompleted: false,
                    calendarEventId: nil,
                    createdAt: now
                ))
            }

            for sc in srcShortcuts {
                try saveFinderShortcut(FinderShortcut(
                    id: UUID(),
                    projectId: copy.id,
                    label: sc.label,
                    path: sc.path,
                    bookmarkData: sc.bookmarkData,
                    kind: sc.kind,
                    category: sc.category,
                    openWithAppPath: sc.openWithAppPath,
                    autoLaunch: sc.autoLaunch,
                    createdAt: now
                ))
            }

            for ln in srcLaunchers {
                try saveAppLauncher(AppLauncher(
                    id: UUID(),
                    projectId: copy.id,
                    label: ln.label,
                    appPath: ln.appPath,
                    targetPath: ln.targetPath,
                    arguments: ln.arguments,
                    kind: ln.kind,
                    autoLaunch: ln.autoLaunch,
                    sortOrder: ln.sortOrder,
                    createdAt: now
                ))
            }

            for cl in srcLinks {
                try saveCloudLink(CloudLink(
                    id: UUID(),
                    projectId: copy.id,
                    provider: cl.provider,
                    title: cl.title,
                    remoteId: cl.remoteId,
                    webURL: cl.webURL,
                    localPath: cl.localPath,
                    mimeType: cl.mimeType,
                    notes: cl.notes,
                    createdAt: now
                ))
            }

            try execute("COMMIT;")
            return copy
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    // MARK: - Tasks

    public func fetchTasks(projectId: UUID? = nil) throws -> [TaskItem] {
        let sql: String
        if projectId != nil {
            sql = """
            SELECT id, project_id, title, details, status, priority, tags, due_date,
                   estimated_hours, actual_hours, sort_order, calendar_event_id, created_at, updated_at
            FROM tasks WHERE project_id = ?
            ORDER BY sort_order ASC, created_at DESC;
            """
        } else {
            sql = """
            SELECT id, project_id, title, details, status, priority, tags, due_date,
                   estimated_hours, actual_hours, sort_order, calendar_event_id, created_at, updated_at
            FROM tasks
            ORDER BY COALESCE(due_date, 9999999999) ASC, created_at DESC;
            """
        }
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [TaskItem] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let pid = UUID(uuidString: readString(stmt, 1)) else { continue }
                let task = TaskItem(
                    id: id,
                    projectId: pid,
                    title: readString(stmt, 2),
                    details: readString(stmt, 3),
                    status: TaskStatus(rawValue: readString(stmt, 4)) ?? .todo,
                    priority: PriorityLevel(rawValue: readString(stmt, 5)) ?? .medium,
                    tags: readString(stmt, 6),
                    dueDate: readOptionalDate(stmt, 7),
                    estimatedHours: sqlite3_column_double(stmt, 8),
                    actualHours: sqlite3_column_double(stmt, 9),
                    sortOrder: Int(sqlite3_column_int(stmt, 10)),
                    calendarEventId: readOptionalString(stmt, 11),
                    createdAt: readDate(stmt, 12),
                    updatedAt: readDate(stmt, 13)
                )
                items.append(task)
            }
            return items
        }
    }

    public func saveTask(_ task: TaskItem) throws {
        let sql = """
        INSERT INTO tasks (
            id, project_id, title, details, status, priority, tags, due_date,
            estimated_hours, actual_hours, sort_order, calendar_event_id, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            project_id = excluded.project_id,
            title = excluded.title,
            details = excluded.details,
            status = excluded.status,
            priority = excluded.priority,
            tags = excluded.tags,
            due_date = excluded.due_date,
            estimated_hours = excluded.estimated_hours,
            actual_hours = excluded.actual_hours,
            sort_order = excluded.sort_order,
            calendar_event_id = excluded.calendar_event_id,
            updated_at = excluded.updated_at;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, task.id.uuidString)
            bindText(stmt, 2, task.projectId.uuidString)
            bindText(stmt, 3, task.title)
            bindText(stmt, 4, task.details)
            bindText(stmt, 5, task.status.rawValue)
            bindText(stmt, 6, task.priority.rawValue)
            bindText(stmt, 7, task.tags)
            bindDate(stmt, 8, task.dueDate)
            sqlite3_bind_double(stmt, 9, task.estimatedHours)
            sqlite3_bind_double(stmt, 10, task.actualHours)
            sqlite3_bind_int(stmt, 11, Int32(task.sortOrder))
            bindText(stmt, 12, task.calendarEventId)
            bindDate(stmt, 13, task.createdAt)
            bindDate(stmt, 14, Date())
            try stepDone(stmt)
        }
    }

    public func deleteTask(id: UUID) throws {
        try withStatement("DELETE FROM tasks WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - Task Subtasks

    public func fetchSubtasks(taskId: UUID? = nil) throws -> [TaskSubtask] {
        let sql = taskId != nil
            ? "SELECT id, task_id, title, is_completed, sort_order, created_at FROM task_subtasks WHERE task_id = ? ORDER BY sort_order ASC, created_at ASC;"
            : "SELECT id, task_id, title, is_completed, sort_order, created_at FROM task_subtasks ORDER BY sort_order ASC, created_at ASC;"
        return try withStatement(sql) { stmt in
            if let taskId {
                bindText(stmt, 1, taskId.uuidString)
            }
            var items: [TaskSubtask] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let tid = UUID(uuidString: readString(stmt, 1)) else { continue }
                items.append(TaskSubtask(
                    id: id,
                    taskId: tid,
                    title: readString(stmt, 2),
                    isCompleted: sqlite3_column_int(stmt, 3) != 0,
                    sortOrder: Int(sqlite3_column_int(stmt, 4)),
                    createdAt: readDate(stmt, 5)
                ))
            }
            return items
        }
    }

    public func saveSubtask(_ subtask: TaskSubtask) throws {
        let sql = """
        INSERT INTO task_subtasks (id, task_id, title, is_completed, sort_order, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            is_completed = excluded.is_completed,
            sort_order = excluded.sort_order;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, subtask.id.uuidString)
            bindText(stmt, 2, subtask.taskId.uuidString)
            bindText(stmt, 3, subtask.title)
            sqlite3_bind_int(stmt, 4, subtask.isCompleted ? 1 : 0)
            sqlite3_bind_int(stmt, 5, Int32(subtask.sortOrder))
            bindDate(stmt, 6, subtask.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteSubtask(id: UUID) throws {
        try withStatement("DELETE FROM task_subtasks WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - Milestones

    public func fetchMilestones(projectId: UUID? = nil) throws -> [Milestone] {
        let sql = projectId != nil
            ? "SELECT id, project_id, title, details, due_date, is_completed, calendar_event_id, created_at FROM milestones WHERE project_id = ? ORDER BY due_date ASC;"
            : "SELECT id, project_id, title, details, due_date, is_completed, calendar_event_id, created_at FROM milestones ORDER BY due_date ASC;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [Milestone] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let pid = UUID(uuidString: readString(stmt, 1)) else { continue }
                items.append(Milestone(
                    id: id,
                    projectId: pid,
                    title: readString(stmt, 2),
                    details: readString(stmt, 3),
                    dueDate: readDate(stmt, 4),
                    isCompleted: sqlite3_column_int(stmt, 5) != 0,
                    calendarEventId: readOptionalString(stmt, 6),
                    createdAt: readDate(stmt, 7)
                ))
            }
            return items
        }
    }

    public func saveMilestone(_ milestone: Milestone) throws {
        let sql = """
        INSERT INTO milestones (id, project_id, title, details, due_date, is_completed, calendar_event_id, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            title = excluded.title,
            details = excluded.details,
            due_date = excluded.due_date,
            is_completed = excluded.is_completed,
            calendar_event_id = excluded.calendar_event_id;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, milestone.id.uuidString)
            bindText(stmt, 2, milestone.projectId.uuidString)
            bindText(stmt, 3, milestone.title)
            bindText(stmt, 4, milestone.details)
            bindDate(stmt, 5, milestone.dueDate)
            sqlite3_bind_int(stmt, 6, milestone.isCompleted ? 1 : 0)
            bindText(stmt, 7, milestone.calendarEventId)
            bindDate(stmt, 8, milestone.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteMilestone(id: UUID) throws {
        try withStatement("DELETE FROM milestones WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - Finder Shortcuts

    public func fetchFinderShortcuts(projectId: UUID? = nil) throws -> [FinderShortcut] {
        let sql = projectId != nil
            ? "SELECT id, project_id, label, path, bookmark_data, kind, category, open_with_app_path, auto_launch, created_at FROM finder_shortcuts WHERE project_id = ? ORDER BY created_at DESC;"
            : "SELECT id, project_id, label, path, bookmark_data, kind, category, open_with_app_path, auto_launch, created_at FROM finder_shortcuts ORDER BY created_at DESC;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [FinderShortcut] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let pid = UUID(uuidString: readString(stmt, 1)) else { continue }
                items.append(FinderShortcut(
                    id: id,
                    projectId: pid,
                    label: readString(stmt, 2),
                    path: readString(stmt, 3),
                    bookmarkData: readOptionalBlob(stmt, 4),
                    kind: ShortcutKind(rawValue: readString(stmt, 5)) ?? .folder,
                    category: readString(stmt, 6),
                    openWithAppPath: readOptionalString(stmt, 7),
                    autoLaunch: sqlite3_column_int(stmt, 8) != 0,
                    createdAt: readDate(stmt, 9)
                ))
            }
            return items
        }
    }

    public func saveFinderShortcut(_ shortcut: FinderShortcut) throws {
        let sql = """
        INSERT INTO finder_shortcuts (
            id, project_id, label, path, bookmark_data, kind, category, open_with_app_path, auto_launch, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            label = excluded.label,
            path = excluded.path,
            bookmark_data = excluded.bookmark_data,
            kind = excluded.kind,
            category = excluded.category,
            open_with_app_path = excluded.open_with_app_path,
            auto_launch = excluded.auto_launch;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, shortcut.id.uuidString)
            bindText(stmt, 2, shortcut.projectId.uuidString)
            bindText(stmt, 3, shortcut.label)
            bindText(stmt, 4, shortcut.path)
            bindBlob(stmt, 5, shortcut.bookmarkData)
            bindText(stmt, 6, shortcut.kind.rawValue)
            bindText(stmt, 7, shortcut.category)
            bindText(stmt, 8, shortcut.openWithAppPath)
            sqlite3_bind_int(stmt, 9, shortcut.autoLaunch ? 1 : 0)
            bindDate(stmt, 10, shortcut.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteFinderShortcut(id: UUID) throws {
        try withStatement("DELETE FROM finder_shortcuts WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - App Launchers

    public func fetchAppLaunchers(projectId: UUID? = nil) throws -> [AppLauncher] {
        let sql = projectId != nil
            ? "SELECT id, project_id, label, app_path, target_path, arguments, kind, auto_launch, sort_order, created_at FROM app_launchers WHERE project_id = ? ORDER BY sort_order ASC, created_at ASC;"
            : "SELECT id, project_id, label, app_path, target_path, arguments, kind, auto_launch, sort_order, created_at FROM app_launchers ORDER BY sort_order ASC, created_at ASC;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [AppLauncher] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let pid = UUID(uuidString: readString(stmt, 1)) else { continue }
                items.append(AppLauncher(
                    id: id,
                    projectId: pid,
                    label: readString(stmt, 2),
                    appPath: readString(stmt, 3),
                    targetPath: readOptionalString(stmt, 4),
                    arguments: readString(stmt, 5),
                    kind: LauncherKind(rawValue: readString(stmt, 6)) ?? .macApp,
                    autoLaunch: sqlite3_column_int(stmt, 7) != 0,
                    sortOrder: Int(sqlite3_column_int(stmt, 8)),
                    createdAt: readDate(stmt, 9)
                ))
            }
            return items
        }
    }

    public func saveAppLauncher(_ launcher: AppLauncher) throws {
        let sql = """
        INSERT INTO app_launchers (
            id, project_id, label, app_path, target_path, arguments, kind, auto_launch, sort_order, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            label = excluded.label,
            app_path = excluded.app_path,
            target_path = excluded.target_path,
            arguments = excluded.arguments,
            kind = excluded.kind,
            auto_launch = excluded.auto_launch,
            sort_order = excluded.sort_order;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, launcher.id.uuidString)
            bindText(stmt, 2, launcher.projectId.uuidString)
            bindText(stmt, 3, launcher.label)
            bindText(stmt, 4, launcher.appPath)
            bindText(stmt, 5, launcher.targetPath)
            bindText(stmt, 6, launcher.arguments)
            bindText(stmt, 7, launcher.kind.rawValue)
            sqlite3_bind_int(stmt, 8, launcher.autoLaunch ? 1 : 0)
            sqlite3_bind_int(stmt, 9, Int32(launcher.sortOrder))
            bindDate(stmt, 10, launcher.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteAppLauncher(id: UUID) throws {
        try withStatement("DELETE FROM app_launchers WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - Cloud Links

    public func fetchCloudLinks(projectId: UUID? = nil) throws -> [CloudLink] {
        let sql = projectId != nil
            ? "SELECT id, project_id, provider, title, remote_id, web_url, local_path, mime_type, notes, created_at FROM cloud_links WHERE project_id = ? ORDER BY created_at DESC;"
            : "SELECT id, project_id, provider, title, remote_id, web_url, local_path, mime_type, notes, created_at FROM cloud_links ORDER BY created_at DESC;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [CloudLink] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)),
                      let pid = UUID(uuidString: readString(stmt, 1)) else { continue }
                items.append(CloudLink(
                    id: id,
                    projectId: pid,
                    provider: CloudProvider(rawValue: readString(stmt, 2)) ?? .oneDrive,
                    title: readString(stmt, 3),
                    remoteId: readOptionalString(stmt, 4),
                    webURL: readString(stmt, 5),
                    localPath: readOptionalString(stmt, 6),
                    mimeType: readOptionalString(stmt, 7),
                    notes: readString(stmt, 8),
                    createdAt: readDate(stmt, 9)
                ))
            }
            return items
        }
    }

    public func saveCloudLink(_ link: CloudLink) throws {
        let sql = """
        INSERT INTO cloud_links (
            id, project_id, provider, title, remote_id, web_url, local_path, mime_type, notes, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            provider = excluded.provider,
            title = excluded.title,
            remote_id = excluded.remote_id,
            web_url = excluded.web_url,
            local_path = excluded.local_path,
            mime_type = excluded.mime_type,
            notes = excluded.notes;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, link.id.uuidString)
            bindText(stmt, 2, link.projectId.uuidString)
            bindText(stmt, 3, link.provider.rawValue)
            bindText(stmt, 4, link.title)
            bindText(stmt, 5, link.remoteId)
            bindText(stmt, 6, link.webURL)
            bindText(stmt, 7, link.localPath)
            bindText(stmt, 8, link.mimeType)
            bindText(stmt, 9, link.notes)
            bindDate(stmt, 10, link.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteCloudLink(id: UUID) throws {
        try withStatement("DELETE FROM cloud_links WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    // MARK: - Calendar Events

    public func fetchCalendarEvents(projectId: UUID? = nil) throws -> [CalendarEventRecord] {
        let sql = projectId != nil
            ? "SELECT id, project_id, external_id, source, title, notes, start_date, end_date, location_or_link, is_all_day, created_at FROM calendar_events WHERE project_id = ? ORDER BY start_date ASC;"
            : "SELECT id, project_id, external_id, source, title, notes, start_date, end_date, location_or_link, is_all_day, created_at FROM calendar_events ORDER BY start_date ASC;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
            }
            var items: [CalendarEventRecord] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)) else { continue }
                let pid = readOptionalString(stmt, 1).flatMap { UUID(uuidString: $0) }
                items.append(CalendarEventRecord(
                    id: id,
                    projectId: pid,
                    externalId: readOptionalString(stmt, 2),
                    source: CalendarSource(rawValue: readString(stmt, 3)) ?? .local,
                    title: readString(stmt, 4),
                    notes: readString(stmt, 5),
                    startDate: readDate(stmt, 6),
                    endDate: readDate(stmt, 7),
                    locationOrLink: readString(stmt, 8),
                    isAllDay: sqlite3_column_int(stmt, 9) != 0,
                    createdAt: readDate(stmt, 10)
                ))
            }
            return items
        }
    }

    public func saveCalendarEvent(_ event: CalendarEventRecord) throws {
        let sql = """
        INSERT INTO calendar_events (
            id, project_id, external_id, source, title, notes, start_date, end_date, location_or_link, is_all_day, created_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            project_id = excluded.project_id,
            external_id = excluded.external_id,
            source = excluded.source,
            title = excluded.title,
            notes = excluded.notes,
            start_date = excluded.start_date,
            end_date = excluded.end_date,
            location_or_link = excluded.location_or_link,
            is_all_day = excluded.is_all_day;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, event.id.uuidString)
            bindText(stmt, 2, event.projectId?.uuidString)
            bindText(stmt, 3, event.externalId)
            bindText(stmt, 4, event.source.rawValue)
            bindText(stmt, 5, event.title)
            bindText(stmt, 6, event.notes)
            bindDate(stmt, 7, event.startDate)
            bindDate(stmt, 8, event.endDate)
            bindText(stmt, 9, event.locationOrLink)
            sqlite3_bind_int(stmt, 10, event.isAllDay ? 1 : 0)
            bindDate(stmt, 11, event.createdAt)
            try stepDone(stmt)
        }
    }

    public func deleteCalendarEvent(id: UUID) throws {
        try withStatement("DELETE FROM calendar_events WHERE id = ?;") { stmt in
            bindText(stmt, 1, id.uuidString)
            try stepDone(stmt)
        }
    }

    public func upsertExternalCalendarEvents(_ events: [CalendarEventRecord], source: CalendarSource) throws {
        lock.lock()
        defer { lock.unlock() }
        let existing = try fetchCalendarEvents().filter { $0.source == source }
        let existingByExt = Dictionary(uniqueKeysWithValues: existing.compactMap { e in
            e.externalId.map { ($0, e) }
        })
        for var incoming in events {
            if let ext = incoming.externalId, let old = existingByExt[ext] {
                incoming.id = old.id
                if incoming.projectId == nil {
                    incoming.projectId = old.projectId
                }
            }
            try saveCalendarEvent(incoming)
        }
    }

    // MARK: - Activity Logs

    public func logActivity(projectId: UUID?, action: String, detail: String) throws {
        let log = ActivityLog(projectId: projectId, action: action, detail: detail)
        try withStatement("INSERT INTO activity_logs (id, project_id, action, detail, created_at) VALUES (?, ?, ?, ?, ?);") { stmt in
            bindText(stmt, 1, log.id.uuidString)
            bindText(stmt, 2, log.projectId?.uuidString)
            bindText(stmt, 3, log.action)
            bindText(stmt, 4, log.detail)
            bindDate(stmt, 5, log.createdAt)
            try stepDone(stmt)
        }
    }

    public func fetchRecentActivity(projectId: UUID? = nil, limit: Int = 30) throws -> [ActivityLog] {
        let sql = projectId != nil
            ? "SELECT id, project_id, action, detail, created_at FROM activity_logs WHERE project_id = ? ORDER BY created_at DESC LIMIT ?;"
            : "SELECT id, project_id, action, detail, created_at FROM activity_logs ORDER BY created_at DESC LIMIT ?;"
        return try withStatement(sql) { stmt in
            if let projectId {
                bindText(stmt, 1, projectId.uuidString)
                sqlite3_bind_int(stmt, 2, Int32(limit))
            } else {
                sqlite3_bind_int(stmt, 1, Int32(limit))
            }
            var logs: [ActivityLog] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let id = UUID(uuidString: readString(stmt, 0)) else { continue }
                logs.append(ActivityLog(
                    id: id,
                    projectId: readOptionalString(stmt, 1).flatMap { UUID(uuidString: $0) },
                    action: readString(stmt, 2),
                    detail: readString(stmt, 3),
                    createdAt: readDate(stmt, 4)
                ))
            }
            return logs
        }
    }

    // MARK: - Settings

    public func loadOAuthSettings() throws -> OAuthSettings {
        let jsonStr: String? = try withStatement("SELECT value FROM app_settings WHERE key = 'oauth_settings';") { stmt in
            guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
            return readString(stmt, 0)
        }
        guard let jsonStr, let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(OAuthSettings.self, from: data) else {
            return OAuthSettings()
        }
        return decoded
    }

    public func saveOAuthSettings(_ settings: OAuthSettings) throws {
        let data = try JSONEncoder().encode(settings)
        guard let str = String(data: data, encoding: .utf8) else {
            throw DatabaseError.invalidData("Could not encode OAuthSettings")
        }
        let sql = """
        INSERT INTO app_settings (key, value, updated_at) VALUES ('oauth_settings', ?, ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, str)
            bindDate(stmt, 2, Date())
            try stepDone(stmt)
        }
    }

    // MARK: - User Profile & Personalization

    public func loadUserProfile() throws -> UserProfile {
        let sql = "SELECT profile_json, avatar_data FROM user_profile WHERE id = 1;"
        let loaded: UserProfile? = try withStatement(sql) { stmt in
            guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
            let jsonStr = readString(stmt, 0)
            let avatarBlob = readOptionalBlob(stmt, 1)
            guard let data = jsonStr.data(using: .utf8),
                  var decoded = try? JSONDecoder().decode(UserProfile.self, from: data) else {
                return nil
            }
            if let avatarBlob {
                decoded.avatarImageData = avatarBlob
            }
            return decoded
        }
        return loaded ?? UserProfile.systemDefault()
    }

    public func saveUserProfile(_ profile: UserProfile) throws {
        var metadataOnly = profile
        let avatarBlob = profile.avatarImageData
        metadataOnly.avatarImageData = nil
        metadataOnly.updatedAt = Date()

        let data = try JSONEncoder().encode(metadataOnly)
        guard let str = String(data: data, encoding: .utf8) else {
            throw DatabaseError.invalidData("Could not encode UserProfile")
        }

        let sql = """
        INSERT INTO user_profile (id, profile_json, avatar_data, updated_at)
        VALUES (1, ?, ?, ?)
        ON CONFLICT(id) DO UPDATE SET
            profile_json = excluded.profile_json,
            avatar_data = excluded.avatar_data,
            updated_at = excluded.updated_at;
        """
        try withStatement(sql) { stmt in
            bindText(stmt, 1, str)
            bindBlob(stmt, 2, avatarBlob)
            bindDate(stmt, 3, metadataOnly.updatedAt)
            try stepDone(stmt)
        }
    }

    public func hasSavedUserProfile() throws -> Bool {
        try withStatement("SELECT 1 FROM user_profile WHERE id = 1 LIMIT 1;") { stmt in
            sqlite3_step(stmt) == SQLITE_ROW
        }
    }

    // MARK: - Hot Backup & Restore (SQLite Online Backup API)

    public func backup(to destinationURL: URL) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let sourceDB = db else { throw DatabaseError.openFailed("Source DB closed") }

        let parent = destinationURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        // Remove any previous destination file + sidecars for a clean single-file snapshot
        try? FileManager.default.removeItem(at: destinationURL)
        try? FileManager.default.removeItem(atPath: destinationURL.path + "-wal")
        try? FileManager.default.removeItem(atPath: destinationURL.path + "-shm")

        var destDB: OpaquePointer?
        let rcOpen = sqlite3_open_v2(
            destinationURL.path,
            &destDB,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE,
            nil
        )
        guard rcOpen == SQLITE_OK, let dest = destDB else {
            let msg = destDB.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown"
            if let destDB { sqlite3_close(destDB) }
            throw DatabaseError.backupFailed(msg)
        }
        defer { sqlite3_close(dest) }

        guard let backupHandle = sqlite3_backup_init(dest, "main", sourceDB, "main") else {
            throw DatabaseError.backupFailed(String(cString: sqlite3_errmsg(dest)))
        }
        let stepRC = sqlite3_backup_step(backupHandle, -1)
        let finishRC = sqlite3_backup_finish(backupHandle)
        guard stepRC == SQLITE_DONE, finishRC == SQLITE_OK else {
            throw DatabaseError.backupFailed("sqlite3_backup_step returned \(stepRC), finish \(finishRC)")
        }

        // Ensure backup file is single-file DELETE journal mode (safe for OneDrive/Google Drive sync)
        sqlite3_exec(dest, "PRAGMA journal_mode = DELETE;", nil, nil, nil)
    }

    public func restore(from sourceURL: URL) throws {
        lock.lock()
        defer { lock.unlock() }
        guard let destDB = db else { throw DatabaseError.openFailed("Destination DB closed") }
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw DatabaseError.backupFailed("File sao lưu không tồn tại tại \(sourceURL.path)")
        }

        // Copy backup to a temporary writable file so read-only / cloud-synced files restore reliably
        let tempCopy = FileManager.default.temporaryDirectory
            .appendingPathComponent("projecthub-restore-\(UUID().uuidString).sqlite")
        try FileManager.default.copyItem(at: sourceURL, to: tempCopy)
        defer {
            try? FileManager.default.removeItem(at: tempCopy)
            try? FileManager.default.removeItem(atPath: tempCopy.path + "-wal")
            try? FileManager.default.removeItem(atPath: tempCopy.path + "-shm")
        }

        var srcDB: OpaquePointer?
        let rcOpen = sqlite3_open_v2(tempCopy.path, &srcDB, SQLITE_OPEN_READWRITE, nil)
        guard rcOpen == SQLITE_OK, let src = srcDB else {
            let msg = srcDB.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown"
            if let srcDB { sqlite3_close(srcDB) }
            throw DatabaseError.backupFailed(msg)
        }
        defer { sqlite3_close(src) }

        if databasePath != ":memory:" {
            sqlite3_exec(destDB, "PRAGMA wal_checkpoint(TRUNCATE);", nil, nil, nil)
            sqlite3_exec(destDB, "PRAGMA journal_mode = DELETE;", nil, nil, nil)
        }

        guard let backupHandle = sqlite3_backup_init(destDB, "main", src, "main") else {
            throw DatabaseError.backupFailed(String(cString: sqlite3_errmsg(destDB)))
        }
        let stepRC = sqlite3_backup_step(backupHandle, -1)
        let finishRC = sqlite3_backup_finish(backupHandle)
        guard stepRC == SQLITE_DONE, finishRC == SQLITE_OK else {
            throw DatabaseError.backupFailed("sqlite3_backup_step restore returned \(stepRC), finish \(finishRC)")
        }

        try configurePragmas()
        try runMigrations()
    }

    // MARK: - Full JSON Snapshot Export & Import

    public struct DatabaseSnapshot: Codable, Sendable {
        public let exportedAt: Date
        public let projects: [Project]
        public let tasks: [TaskItem]
        public let subtasks: [TaskSubtask]?
        public let milestones: [Milestone]
        public let shortcuts: [FinderShortcut]
        public let launchers: [AppLauncher]
        public let cloudLinks: [CloudLink]
        public let calendarEvents: [CalendarEventRecord]
        public let userProfile: UserProfile?

        public init(
            exportedAt: Date,
            projects: [Project],
            tasks: [TaskItem],
            subtasks: [TaskSubtask]? = nil,
            milestones: [Milestone],
            shortcuts: [FinderShortcut],
            launchers: [AppLauncher],
            cloudLinks: [CloudLink],
            calendarEvents: [CalendarEventRecord],
            userProfile: UserProfile? = nil
        ) {
            self.exportedAt = exportedAt
            self.projects = projects
            self.tasks = tasks
            self.subtasks = subtasks
            self.milestones = milestones
            self.shortcuts = shortcuts
            self.launchers = launchers
            self.cloudLinks = cloudLinks
            self.calendarEvents = calendarEvents
            self.userProfile = userProfile
        }
    }

    public func exportSnapshotJSON() throws -> Data {
        let savedProfile: UserProfile? = (try? hasSavedUserProfile()) == true ? (try? loadUserProfile()) : nil
        let snapshot = DatabaseSnapshot(
            exportedAt: Date(),
            projects: try fetchProjects(),
            tasks: try fetchTasks(),
            subtasks: try fetchSubtasks(),
            milestones: try fetchMilestones(),
            shortcuts: try fetchFinderShortcuts(),
            launchers: try fetchAppLaunchers(),
            cloudLinks: try fetchCloudLinks(),
            calendarEvents: try fetchCalendarEvents(),
            userProfile: savedProfile
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot)
    }

    @discardableResult
    public func importSnapshotJSON(_ data: Data, replaceExisting: Bool = true) throws -> (projects: Int, tasks: Int) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let snapshot: DatabaseSnapshot
        do {
            snapshot = try decoder.decode(DatabaseSnapshot.self, from: data)
        } catch {
            throw DatabaseError.invalidData("Tệp JSON không đúng định dạng snapshot ProjectHub: \(error.localizedDescription)")
        }

        lock.lock()
        defer { lock.unlock() }

        try execute("BEGIN IMMEDIATE;")
        do {
            if replaceExisting {
                try execute("""
                DELETE FROM calendar_events;
                DELETE FROM task_subtasks;
                DELETE FROM tasks;
                DELETE FROM milestones;
                DELETE FROM finder_shortcuts;
                DELETE FROM app_launchers;
                DELETE FROM cloud_links;
                DELETE FROM projects;
                """)
            }

            let validProjectIds = Set(snapshot.projects.map(\.id))
            for p in snapshot.projects { try saveProject(p) }

            let validTasks = snapshot.tasks.filter { validProjectIds.contains($0.projectId) || !replaceExisting }
            let validTaskIds = Set(validTasks.map(\.id))
            for t in validTasks { try saveTask(t) }

            for sub in (snapshot.subtasks ?? []) where validTaskIds.contains(sub.taskId) || !replaceExisting {
                try saveSubtask(sub)
            }
            for ms in snapshot.milestones where validProjectIds.contains(ms.projectId) || !replaceExisting {
                try saveMilestone(ms)
            }
            for sc in snapshot.shortcuts where validProjectIds.contains(sc.projectId) || !replaceExisting {
                try saveFinderShortcut(sc)
            }
            for ln in snapshot.launchers where validProjectIds.contains(ln.projectId) || !replaceExisting {
                try saveAppLauncher(ln)
            }
            for cl in snapshot.cloudLinks where validProjectIds.contains(cl.projectId) || !replaceExisting {
                try saveCloudLink(cl)
            }
            for ev in snapshot.calendarEvents {
                var clean = ev
                if let pid = ev.projectId, replaceExisting && !validProjectIds.contains(pid) {
                    clean.projectId = nil
                }
                try saveCalendarEvent(clean)
            }

            if let incomingProfile = snapshot.userProfile,
               replaceExisting || !((try? hasSavedUserProfile()) ?? false) {
                try saveUserProfile(incomingProfile)
            }

            try execute("COMMIT;")
            return (snapshot.projects.count, validTasks.count)
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    public static func pruneBackups(in directory: URL, prefix: String = "projecthub-", keepLatest: Int = 15) {
        guard keepLatest > 0 else { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let candidates = items
            .filter { $0.pathExtension == "sqlite" && $0.lastPathComponent.hasPrefix(prefix) }
            .sorted { lhs, rhs in
                let d1 = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                if d1 != d2 { return d1 > d2 }
                return lhs.lastPathComponent > rhs.lastPathComponent
            }

        guard candidates.count > keepLatest else { return }
        for stale in candidates.dropFirst(keepLatest) {
            try? fm.removeItem(at: stale)
        }
    }
}
