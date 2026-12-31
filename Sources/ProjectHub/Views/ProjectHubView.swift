import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

enum ProjectHubTab: String, CaseIterable, Identifiable {
    case cockpit = "Tổng quan"
    case tasks = "Công việc"
    case assets = "Finder & Cloud"
    case report = "Báo cáo"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cockpit: return "rectangle.grid.2x2"
        case .tasks: return "checklist"
        case .assets: return "folder"
        case .report: return "doc.text"
        }
    }
}

struct ProjectHubView: View {
    @Bindable var store: AppStore
    let project: Project

    @Namespace private var tabNamespace
    @State private var selectedTab: ProjectHubTab = .cockpit
    @State private var isDropTargeted = false

    @State private var kanbanQuickAddColumn: TaskStatus?
    @State private var dropTargetedColumn: TaskStatus?

    /// Keeps freshly completed tasks visible in place with strikethrough + toggle-back so ticking a task never abruptly vanishes.
    @State private var sessionCompletedIds: Set<UUID> = []
    @State private var isCockpitCompletedExpanded = false

    @State private var isEditingProject = false
    @State private var editingTask: TaskItem?
    @State private var isAddingTask = false
    @State private var isAddingMilestone = false
    @State private var editingMilestone: Milestone?
    @State private var editingShortcut: FinderShortcut?
    @State private var isCreatingFolder = false
    @State private var shortcutCategoryFilter: String? = nil
    @State private var isAddingLauncher = false
    @State private var editingLauncher: AppLauncher?
    @State private var isAddingCloudLink = false
    @State private var editingCloudLink: CloudLink?
    @State private var remoteBrowserProvider: CloudProvider?
    @State private var taskViewMode = 0
    @State private var taskSearchQuery = ""
    @State private var taskPriorityFilter: PriorityLevel? = nil
    @State private var taskHideDone = false
    @State private var taskSortMode = 0 // 0 = Manual, 1 = Due Date, 2 = Priority
    @State private var reportExtraNote = ""
    @Environment(\.appTheme) private var theme

    private var metrics: ProjectMetrics { store.metrics(for: project) }
    private var projectTasks: [TaskItem] { store.tasks(for: project.id) }
    private var projectMilestones: [Milestone] { store.milestones(for: project.id) }
    private var projectShortcuts: [FinderShortcut] { store.shortcuts(for: project.id) }
    private var projectLaunchers: [AppLauncher] { store.launchers(for: project.id) }
    private var projectCloudLinks: [CloudLink] { store.cloudLinks(for: project.id) }
    private var projectEvents: [CalendarEventRecord] { store.events(for: project.id) }
    private var accent: Color { Color(hex: project.colorHex) }
    private var autoLaunchCount: Int {
        projectLaunchers.filter(\.autoLaunch).count + projectShortcuts.filter(\.autoLaunch).count
    }

    var body: some View {
        ZStack {
            switch selectedTab {
            case .cockpit:
                cockpitView
            case .tasks:
                tasksView
            case .assets:
                assetsHubView
            case .report:
                projectReportView
            }

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(accent.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(accent, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    )
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.system(size: 30))
                                .foregroundStyle(accent)
                            Text("Thả thư mục, tệp Finder, ứng dụng (.app) hoặc liên kết Web")
                                .font(.headline)
                            Text("ProjectHub tự phân loại: .app → Ứng dụng, URL → Cloud, thư mục/tệp → Shortlink")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(24)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .padding(16)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // True Apple translucent sticky glass header (content scrolls smoothly behind!)
        .safeAreaInset(edge: .top, spacing: 0) {
            unifiedGlassHeader
        }
        .onDrop(of: [.fileURL, .url, .plainText], isTargeted: $isDropTargeted) { providers in
            handleSmartDrop(providers: providers)
        }
        .onChange(of: project.id) { _, _ in
            shortcutCategoryFilter = nil
            sessionCompletedIds.removeAll()
            isCockpitCompletedExpanded = false
        }
        .sheet(isPresented: $isEditingProject) { ProjectEditorSheet(store: store, project: project) }
        .sheet(isPresented: $isAddingTask) { TaskEditorSheet(store: store, projectId: project.id, task: nil) }
        .sheet(item: $editingTask) { task in TaskEditorSheet(store: store, projectId: project.id, task: task) }
        .sheet(isPresented: $isAddingMilestone) { MilestoneEditorSheet(store: store, projectId: project.id) }
        .sheet(item: $editingMilestone) { ms in MilestoneEditorSheet(store: store, projectId: project.id, milestone: ms) }
        .sheet(item: $editingShortcut) { sc in FinderShortcutEditorSheet(store: store, shortcut: sc) }
        .sheet(isPresented: $isCreatingFolder) { CreateProjectFolderSheet(store: store, project: project) }
        .sheet(isPresented: $isAddingLauncher) { AppLauncherEditorSheet(store: store, projectId: project.id, launcher: nil) }
        .sheet(item: $editingLauncher) { launcher in AppLauncherEditorSheet(store: store, projectId: project.id, launcher: launcher) }
        .sheet(isPresented: $isAddingCloudLink) { CloudLinkEditorSheet(store: store, projectId: project.id) }
        .sheet(item: $editingCloudLink) { link in CloudLinkEditorSheet(store: store, projectId: project.id, link: link) }
        .sheet(item: $remoteBrowserProvider) { provider in RemoteFileBrowserSheet(store: store, projectId: project.id, provider: provider) }
    }

    // MARK: - Unified Translucent Apple Glass Header + Animated Underline Tabs

    private var unifiedGlassHeader: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                ProjectLogoView(project: project, size: 36, cornerRadius: 9)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(project.name)
                            .font(.system(size: 18.5, weight: .semibold))
                            .tracking(-0.3)
                            .lineLimit(1)

                        if !project.code.isEmpty {
                            Text(project.code)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                        }

                        PriorityIndicator(level: project.priority)
                    }

                    HStack(spacing: 10) {
                        if !project.summary.isEmpty {
                            Text(project.summary).lineLimit(1)
                        }
                        if let due = project.dueDate {
                            Text("· Hạn \(UIStyle.shortDate(due))").monospacedDigit()
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }

                Spacer()

                StyledMenu(alignment: .trailing, entries: {
                    ProjectStatus.allCases.map { st in
                        .item(
                            title: st.displayName,
                            systemImage: st.systemImage,
                            isSelected: st == project.status
                        ) {
                            var copy = project
                            copy.status = st
                            store.saveProject(copy)
                        }
                    }
                }) {
                    QuietBadge(
                        text: project.status.displayName,
                        color: theme.color(for: project.status),
                        showChevron: true
                    )
                }
                .fixedSize()
                .help("Đổi trạng thái dự án")

                HStack(spacing: 7) {
                    LinearSlimProgress(progress: metrics.completionRate, tint: accent, height: 4.5)
                        .frame(width: 62)
                    Text("\(metrics.completionPercentage)%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
                .fixedSize()

                let totalTools = projectLaunchers.count + projectShortcuts.count
                Button {
                    store.launchWorkspace(for: project.id)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bolt.fill").font(.system(size: 11))
                        Text(
                            autoLaunchCount > 0
                                ? "Mở bộ công cụ (\(autoLaunchCount))"
                                : (totalTools > 0 ? "Mở tất cả (\(totalTools))" : "Mở bộ công cụ")
                        )
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .fixedSize()
                .help("Khởi chạy các ứng dụng và thư mục Finder (nếu chưa bật tia sét sẽ mở toàn bộ công cụ của dự án)")

                StyledMenu(alignment: .trailing, entries: {
                    [
                        .item(title: "Chỉnh sửa dự án...", systemImage: "pencil") { isEditingProject = true },
                        .item(title: "Nhân bản dự án", systemImage: "doc.on.doc") { store.duplicateProject(project) },
                        .item(title: "Xuất báo cáo PDF...", systemImage: "doc.richtext") { store.exportPDFReport(projectId: project.id) },
                        .divider,
                        .item(title: "Xóa dự án", systemImage: "trash", isDestructive: true) { store.requestDeleteProject(project) }
                    ]
                }) {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                }
                .fixedSize()
                .help("Tùy chọn dự án")
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 8)

            HStack(spacing: 4) {
                ForEach(ProjectHubTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        // Swap tab content instantly; only the underline animates (scoped below).
                        selectedTab = tab
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 11.5))
                            Text(tab.rawValue)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                            if tab == .tasks && metrics.totalTasks > 0 {
                                Text("\(metrics.doneCount)/\(metrics.totalTasks)")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            } else if tab == .assets && (metrics.shortcutCount + metrics.cloudLinkCount) > 0 {
                                Text("\(metrics.shortcutCount + metrics.cloudLinkCount)")
                                    .font(.system(size: 10.5).monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.top, 4)
                        .padding(.bottom, 9)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Capsule()
                                    .fill(accent)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "ActiveTabUnderline", in: tabNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 12)

                HStack(spacing: 6) {
                    Button {
                        _ = store.smartPasteFromClipboard(into: project.id)
                    } label: {
                        Label("Dán", systemImage: "doc.on.clipboard")
                            .font(.system(size: 12))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Dán tệp Finder, ứng dụng hoặc liên kết Web từ Clipboard (⌘⇧V)")

                    Button { pickAndAttachFinderItems() } label: {
                        Label("Finder", systemImage: "folder.badge.plus")
                            .font(.system(size: 12))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button { isAddingLauncher = true } label: {
                        Label("App", systemImage: "plus.app")
                            .font(.system(size: 12))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button { isAddingTask = true } label: {
                        Label("Việc mới", systemImage: "plus")
                            .font(.system(size: 12))
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.bottom, 5)
            }
            .padding(.horizontal, 24)
            .animation(AppleMotion.tabSpring, value: selectedTab)

            Divider()
        }
        .background(ThemedHeaderBackground(tintOverride: accent))
    }

    // MARK: - 1. Cockpit View

    private var cockpitView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                CleanSection("Bộ công cụ & Ứng dụng", count: projectLaunchers.count) {
                    Button { isAddingLauncher = true } label: {
                        Label("Thêm ứng dụng", systemImage: "plus").font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                } content: {
                    if projectLaunchers.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 14) {
                            HStack {
                                Image(systemName: "app.dashed").foregroundStyle(.tertiary)
                                Text("Ghim ứng dụng macOS (Excel, Word, Blender, Android Studio, Terminal...) để bật nhanh trong 1 click.")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Thêm ngay") { isAddingLauncher = true }
                                    .controlSize(.small)
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 195), spacing: 10)], spacing: 10) {
                            ForEach(projectLaunchers) { launcher in
                                AppLauncherTileView(
                                    launcher: launcher,
                                    onLaunch: { store.triggerLauncher(launcher) },
                                    onEdit: { editingLauncher = launcher },
                                    onDelete: { store.deleteAppLauncher(launcher) },
                                    onToggleAutoLaunch: {
                                        var copy = launcher
                                        copy.autoLaunch.toggle()
                                        store.saveAppLauncher(copy)
                                    }
                                )
                            }
                        }
                    }
                }

                CleanSection("Shortlink Finder & OneDrive", count: projectShortcuts.count) {
                    HStack(spacing: 10) {
                        if let od = store.localOneDriveRoots.first {
                            Button {
                                let urls = MacOSBridge.pickFilesOrFolders(initialDirectory: od, prompt: "Gắn từ OneDrive")
                                store.addFinderShortcuts(urls: urls, to: project.id, category: "OneDrive")
                            } label: {
                                Label("OneDrive-Personal", systemImage: "icloud").font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                        Button { pickAndAttachFinderItems() } label: {
                            Label("Chọn từ Finder", systemImage: "plus").font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                    }
                } content: {
                    if projectShortcuts.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 20) {
                            HStack(spacing: 12) {
                                Image(systemName: "folder.badge.plus").font(.title3).foregroundStyle(.tertiary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Kéo-thả bất kỳ thư mục hoặc file nào từ Finder vào cửa sổ này")
                                        .font(.system(size: 13, weight: .medium))
                                    Text("Hỗ trợ Bookmark macOS — đổi tên hoặc di chuyển thư mục vẫn mở chính xác.")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Chọn từ Finder") { pickAndAttachFinderItems() }
                                    .controlSize(.small)
                            }
                        }
                    } else {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                ForEach(Array(projectShortcuts.enumerated()), id: \.element.id) { idx, sc in
                                    FinderShortcutRowView(
                                        shortcut: sc,
                                        cached: store.systemCache.info(for: sc),
                                        accent: accent,
                                        onOpen: { store.openShortcut(sc) },
                                        onReveal: { store.revealShortcut(sc) },
                                        onTerminal: { store.openTerminalForShortcut(sc) },
                                        onCopyPath: {
                                            let path = store.systemCache.info(for: sc).resolvedPath
                                            MacOSBridge.copyToClipboard(path)
                                            store.showToast("Đã copy đường dẫn: \(sc.label)")
                                        },
                                        onToggleAutoLaunch: {
                                            var copy = sc
                                            copy.autoLaunch.toggle()
                                            store.saveFinderShortcut(copy)
                                        },
                                        onRelocate: { store.relocateShortcut(sc) },
                                        onEdit: { editingShortcut = sc },
                                        onDelete: { store.deleteFinderShortcut(sc) }
                                    )
                                    if idx < projectShortcuts.count - 1 {
                                        Divider().padding(.leading, 46)
                                    }
                                }
                            }
                        }
                    }
                }

                // Balanced Lower 2-Column Cockpit
                let today = Calendar.current.startOfDay(for: Date())
                let activeTasks = projectTasks
                    .filter { $0.status != .done || sessionCompletedIds.contains($0.id) }
                    .sorted { lhs, rhs in
                        let lo = lhs.isOverdue(relativeTo: today)
                        let ro = rhs.isOverdue(relativeTo: today)
                        if lo != ro { return lo }
                        if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                        return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
                    }
                let archivedDoneTasks = projectTasks
                    .filter { $0.status == .done && !sessionCompletedIds.contains($0.id) }
                    .sorted { $0.updatedAt > $1.updatedAt }
                let sessionDoneCount = sessionCompletedIds.filter { store.task(for: $0)?.status == .done }.count

                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 24) {
                        CleanSection("Công việc đang mở", count: projectTasks.filter { $0.status != .done }.count) {
                            HStack(spacing: 10) {
                                if sessionDoneCount > 0 {
                                    Button("Ẩn vừa xong (\(sessionDoneCount))") {
                                        withAnimation(AppleMotion.snappy) {
                                            sessionCompletedIds.removeAll()
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(UIStyle.success)
                                }
                                Button("Mở bảng Kanban →") {
                                    selectedTab = .tasks
                                }
                                .buttonStyle(.plain)
                                .font(.caption)
                                .foregroundStyle(accent)
                            }
                        } content: {
                            HairlineSurface(cornerRadius: 10) {
                                VStack(spacing: 0) {
                                    SmartQuickTaskInput(store: store, fixedProjectId: project.id)

                                    if activeTasks.isEmpty {
                                        Divider()
                                        HStack {
                                            Text("Không còn công việc dang dở.")
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                            Spacer()
                                        }
                                        .padding(14)
                                    } else {
                                        ForEach(activeTasks.prefix(10)) { task in
                                            let subs = store.subtasks(for: task.id)
                                            let isTimed = store.activeTimer?.taskId == task.id
                                            Divider().padding(.leading, 38)
                                            CockpitTaskRowView(
                                                task: task,
                                                isOverdue: task.isOverdue(relativeTo: today),
                                                isJustCompleted: sessionCompletedIds.contains(task.id) && task.status == .done,
                                                subtasksCompleted: subs.filter(\.isCompleted).count,
                                                subtasksTotal: subs.count,
                                                isTimerActive: isTimed,
                                                onToggleDone: {
                                                    let next = store.toggleTaskCompletion(task)
                                                    if next == .done {
                                                        sessionCompletedIds.insert(task.id)
                                                    } else {
                                                        sessionCompletedIds.remove(task.id)
                                                    }
                                                },
                                                onChangePriority: { store.updateTaskPriority(task, to: $0) },
                                                onChangeDueDate: { store.updateTaskDueDate(task, to: $0) },
                                                onToggleTimer: {
                                                    if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                                                },
                                                onPushCalendar: { Task { await store.pushTaskDeadlineToCalendar(task) } },
                                                onEdit: { editingTask = task }
                                            )
                                        }
                                    }

                                    if !archivedDoneTasks.isEmpty {
                                        Divider()
                                        Button {
                                            withAnimation(AppleMotion.snappy) {
                                                isCockpitCompletedExpanded.toggle()
                                            }
                                        } label: {
                                            HStack(spacing: 7) {
                                                Image(systemName: isCockpitCompletedExpanded ? "chevron.down" : "chevron.right")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 12)
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 12))
                                                    .foregroundStyle(UIStyle.success)
                                                Text("Đã hoàn thành (\(archivedDoneTasks.count))")
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundStyle(.secondary)
                                                Spacer()
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(UIStyle.subtleFill)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if isCockpitCompletedExpanded {
                                            ForEach(archivedDoneTasks.prefix(10)) { task in
                                                let subs = store.subtasks(for: task.id)
                                                let isTimed = store.activeTimer?.taskId == task.id
                                                Divider().padding(.leading, 38)
                                                CockpitTaskRowView(
                                                    task: task,
                                                    isOverdue: false,
                                                    isJustCompleted: false,
                                                    subtasksCompleted: subs.filter(\.isCompleted).count,
                                                    subtasksTotal: subs.count,
                                                    isTimerActive: isTimed,
                                                    onToggleDone: {
                                                        let next = store.toggleTaskCompletion(task)
                                                        if next == .done {
                                                            sessionCompletedIds.insert(task.id)
                                                        } else {
                                                            sessionCompletedIds.remove(task.id)
                                                        }
                                                    },
                                                    onChangePriority: { store.updateTaskPriority(task, to: $0) },
                                                    onChangeDueDate: { store.updateTaskDueDate(task, to: $0) },
                                                    onToggleTimer: {
                                                        if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                                                    },
                                                    onPushCalendar: { Task { await store.pushTaskDeadlineToCalendar(task) } },
                                                    onEdit: { editingTask = task }
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        CleanSection("Mốc quan trọng", count: projectMilestones.count) {
                            Button { isAddingMilestone = true } label: {
                                Label("Chi tiết", systemImage: "plus").font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        } content: {
                            HairlineSurface(cornerRadius: 10) {
                                VStack(spacing: 0) {
                                    InlineQuickMilestoneBar(store: store, projectId: project.id, accent: accent)

                                    ForEach(projectMilestones) { ms in
                                        Divider().padding(.leading, 38)
                                        HStack(spacing: 10) {
                                            Button {
                                                store.toggleMilestone(ms)
                                            } label: {
                                                Image(systemName: ms.isCompleted ? "checkmark.circle.fill" : "circle")
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(ms.isCompleted ? Color(hex: "#1F8A65") : .secondary)
                                            }
                                            .buttonStyle(.plain)

                                            Button { editingMilestone = ms } label: {
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(ms.title)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .strikethrough(ms.isCompleted)
                                                        .foregroundStyle(ms.isCompleted ? .secondary : .primary)
                                                    if !ms.details.isEmpty {
                                                        Text(ms.details)
                                                            .font(.caption)
                                                            .foregroundStyle(.tertiary)
                                                            .lineLimit(1)
                                                    }
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)

                                            InlineDueDateButton(
                                                dueDate: ms.dueDate,
                                                isOverdue: !ms.isCompleted && ms.dueDate < Calendar.current.startOfDay(for: Date()),
                                                onChange: { newDate in
                                                    guard let newDate else { return }
                                                    var copy = ms
                                                    copy.dueDate = newDate
                                                    store.saveMilestone(copy)
                                                }
                                            )

                                            StyledMenu(alignment: .trailing, entries: {
                                                [
                                                    .item(title: "Google Calendar", systemImage: "calendar") {
                                                        Task { await store.pushMilestoneToCalendar(ms, target: .googleCalendar) }
                                                    },
                                                    .item(title: "Apple Calendar (macOS)", systemImage: "calendar") {
                                                        Task { await store.pushMilestoneToCalendar(ms, target: .appleCalendar) }
                                                    },
                                                    .item(title: "Lịch nội bộ", systemImage: "calendar.badge.plus") {
                                                        Task { await store.pushMilestoneToCalendar(ms, target: .local) }
                                                    }
                                                ]
                                            }) {
                                                Image(systemName: ms.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                                                    .font(.system(size: 11.5))
                                                    .foregroundStyle(ms.calendarEventId != nil ? Color(hex: "#1F8A65") : .secondary)
                                                    .frame(width: 20, height: 20)
                                            }
                                            .fixedSize()
                                            .help("Đẩy mốc lên lịch")

                                            Button { store.deleteMilestone(ms) } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .buttonStyle(.plain)
                                            .help("Xóa mốc")
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right Rail
                    VStack(alignment: .leading, spacing: 24) {
                        ProjectNotesCardView(store: store, project: project, accent: accent)

                        CleanSection("Tài liệu Cloud", count: projectCloudLinks.count) {
                            HStack(spacing: 8) {
                                Button("Dán URL") {
                                    if let raw = MacOSBridge.clipboardString(), SmartURLClassifier.classify(raw) != nil {
                                        _ = store.attachSmartItems(urls: [], rawTextStrings: [raw], to: project.id)
                                    } else {
                                        isAddingCloudLink = true
                                    }
                                }
                                .buttonStyle(.plain)
                                .font(.caption)
                                .foregroundStyle(accent)
                                Button("OneDrive") { remoteBrowserProvider = .oneDrive }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Button("+ URL") { isAddingCloudLink = true }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } content: {
                            if projectCloudLinks.isEmpty {
                                Text("Chưa gắn tài liệu OneDrive, Google Drive hay link Notion cũ.")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            } else {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        let visible = Array(projectCloudLinks.prefix(5))
                                        ForEach(Array(visible.enumerated()), id: \.element.id) { idx, link in
                                            HStack(spacing: 9) {
                                                Image(systemName: link.provider.systemImage)
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 18)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(link.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                                    Text(link.provider.displayName).font(.caption2).foregroundStyle(.tertiary)
                                                }
                                                Spacer()
                                                Image(systemName: "arrow.up.right").font(.system(size: 10)).foregroundStyle(.tertiary)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .contentShape(Rectangle())
                                            .onTapGesture { store.openCloudLink(link) }

                                            if idx < visible.count - 1 {
                                                Divider().padding(.leading, 38)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if !projectEvents.isEmpty {
                            CleanSection("Lịch họp dự án", count: projectEvents.count) {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        let visible = Array(projectEvents.prefix(4))
                                        ForEach(Array(visible.enumerated()), id: \.element.id) { idx, ev in
                                            HStack(spacing: 10) {
                                                RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 3, height: 26)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(ev.title).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                                    Text("\(UIStyle.dateTime(ev.startDate)) · \(ev.source.displayName)")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            if idx < visible.count - 1 {
                                                Divider().padding(.leading, 25)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: 360)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(maxWidth: 1320, alignment: .leading)
        }
    }

    // MARK: - 2. Tasks View (Linear Kanban + List)

    private var tasksView: some View {
        let tasks = filteredTasks
        let projectSessionDone = sessionCompletedIds.filter { id in
            projectTasks.first(where: { $0.id == id })?.status == .done
        }.count

        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    viewSwitchPill("Kanban", icon: "rectangle.split.3x1", active: taskViewMode == 0) {
                        taskViewMode = 0
                    }
                    viewSwitchPill("Danh sách", icon: "list.bullet", active: taskViewMode == 1) {
                        taskViewMode = 1
                    }
                }
                .padding(3)
                .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.caption).foregroundStyle(.tertiary)
                    TextField("Lọc công việc theo tiêu đề hoặc thẻ...", text: $taskSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.surfaceBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(theme.hairline))
                .frame(maxWidth: 250)

                Picker("Ưu tiên", selection: $taskPriorityFilter) {
                    Text("Mọi ưu tiên").tag(PriorityLevel?.none)
                    ForEach(PriorityLevel.allCases) { pr in
                        Text(pr.displayName).tag(PriorityLevel?.some(pr))
                    }
                }
                .labelsHidden()
                .frame(width: 112)

                Picker("Sắp xếp", selection: $taskSortMode) {
                    Text("Mặc định").tag(0)
                    Text("Hạn chót").tag(1)
                    Text("Ưu tiên").tag(2)
                }
                .labelsHidden()
                .frame(width: 105)

                Toggle("Ẩn đã xong", isOn: $taskHideDone)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .onChange(of: taskHideDone) { _, hide in
                        if hide {
                            sessionCompletedIds.removeAll()
                        }
                    }

                Spacer()

                if taskHideDone && projectSessionDone > 0 {
                    Button {
                        withAnimation(AppleMotion.snappy) {
                            sessionCompletedIds.removeAll()
                        }
                    } label: {
                        Label("Ẩn vừa xong (\(projectSessionDone))", systemImage: "eye.slash")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Text("\(tasks.count) công việc")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)

            Divider()

            if taskViewMode == 0 {
                kanbanBoard(tasks: tasks)
            } else {
                taskListView(tasks: tasks)
            }
        }
    }

    private func viewSwitchPill(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(active ? theme.elevatedBg : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .foregroundStyle(active ? accent : .secondary)
        }
        .buttonStyle(.plain)
    }

    private var filteredTasks: [TaskItem] {
        let q = taskSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = projectTasks.filter { task in
            if taskHideDone && task.status == .done && !sessionCompletedIds.contains(task.id) { return false }
            if let pf = taskPriorityFilter, task.priority != pf { return false }
            if !q.isEmpty {
                let match = task.title.lowercased().contains(q)
                    || task.tags.lowercased().contains(q)
                    || task.details.lowercased().contains(q)
                if !match { return false }
            }
            return true
        }
        switch taskSortMode {
        case 1:
            return base.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
        case 2:
            return base.sorted {
                if $0.priority.sortRank != $1.priority.sortRank { return $0.priority.sortRank > $1.priority.sortRank }
                return ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture)
            }
        default:
            return base
        }
    }

    private func kanbanBoard(tasks: [TaskItem]) -> some View {
        let grouped = Dictionary(grouping: tasks, by: \.status)
        let today = Calendar.current.startOfDay(for: Date())
        return ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(TaskStatus.allCases) { columnStatus in
                    let colTasks = grouped[columnStatus] ?? []
                    let isTargeted = dropTargetedColumn == columnStatus
                    let colColor = columnStatus == .inProgress ? accent : theme.color(for: columnStatus)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(colColor)
                                .frame(width: 7.5, height: 7.5)
                            Text(columnStatus.displayName)
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(colTasks.count)")
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(colColor == .secondary ? .secondary : colColor)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(
                                    (colColor == .secondary ? Color.primary : colColor).opacity(0.10),
                                    in: Capsule()
                                )
                            Spacer()
                            Button {
                                withAnimation(AppleMotion.snappy) {
                                    kanbanQuickAddColumn = (kanbanQuickAddColumn == columnStatus) ? nil : columnStatus
                                }
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Thêm nhanh vào cột \(columnStatus.displayName)")
                        }
                        .padding(.horizontal, 4)

                        if kanbanQuickAddColumn == columnStatus {
                            // Owns its own text state so typing never re-renders the whole board.
                            KanbanQuickAddField(accent: accent) { title in
                                if let title {
                                    store.createQuickTask(rawInput: title, projectId: project.id, defaultStatus: columnStatus)
                                }
                                kanbanQuickAddColumn = nil
                            }
                        }

                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(colTasks) { task in
                                    let subs = store.subtasks(for: task.id)
                                    let isTimed = store.activeTimer?.taskId == task.id
                                    KanbanTaskCardView(
                                        task: task,
                                        isOverdue: task.isOverdue(relativeTo: today),
                                        subtasksCompleted: subs.filter(\.isCompleted).count,
                                        subtasksTotal: subs.count,
                                        isTimerActive: isTimed,
                                        onEdit: { editingTask = task },
                                        onChangePriority: { store.updateTaskPriority(task, to: $0) },
                                        onChangeDueDate: { store.updateTaskDueDate(task, to: $0) },
                                        onToggleTimer: {
                                            if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                                        },
                                        onPushCalendar: { Task { await store.pushTaskDeadlineToCalendar(task) } },
                                        onMoveStatus: { newStatus in
                                            if newStatus == .done && task.status != .done {
                                                sessionCompletedIds.insert(task.id)
                                            } else if newStatus != .done {
                                                sessionCompletedIds.remove(task.id)
                                            }
                                            store.updateTaskStatus(task, to: newStatus)
                                        },
                                        onDelete: { store.deleteTask(task) }
                                    )
                                    .draggable(task.id.uuidString)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(10)
                    .frame(width: 282)
                    .frame(maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                isTargeted
                                    ? accent.opacity(0.10)
                                    : (colColor == .secondary ? theme.kanbanColumnBg : colColor.opacity(theme.cardTintOpacity * 0.8))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(
                                isTargeted
                                    ? accent.opacity(0.55)
                                    : (colColor == .secondary ? theme.hairline : colColor.opacity(theme.vibrancy == .subtle ? 0.12 : 0.20)),
                                lineWidth: isTargeted ? 1.5 : 0.75
                            )
                    )
                    .dropDestination(for: String.self) { items, _ in
                        guard let idStr = items.first,
                              let uuid = UUID(uuidString: idStr),
                              let task = projectTasks.first(where: { $0.id == uuid }) else {
                            return false
                        }
                        if columnStatus == .done && task.status != .done {
                            sessionCompletedIds.insert(task.id)
                        } else if columnStatus != .done {
                            sessionCompletedIds.remove(task.id)
                        }
                        store.updateTaskStatus(task, to: columnStatus)
                        return true
                    } isTargeted: { targeted in
                        dropTargetedColumn = targeted ? columnStatus : (dropTargetedColumn == columnStatus ? nil : dropTargetedColumn)
                    }
                }
            }
            .padding(22)
        }
    }

    private func taskListView(tasks: [TaskItem]) -> some View {
        let today = Calendar.current.startOfDay(for: Date())
        return ScrollView {
            HairlineSurface(cornerRadius: 10) {
                LazyVStack(spacing: 0) {
                    SmartQuickTaskInput(store: store, fixedProjectId: project.id)

                    if tasks.isEmpty {
                        Divider()
                        Text("Chưa có công việc nào khớp bộ lọc — gõ ở thanh trên để thêm ngay.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .padding(18)
                    } else {
                        ForEach(Array(tasks.enumerated()), id: \.element.id) { _, task in
                            let subs = store.subtasks(for: task.id)
                            let isTimed = store.activeTimer?.taskId == task.id
                            let isOverdue = task.isOverdue(relativeTo: today)
                            let isJustCompleted = sessionCompletedIds.contains(task.id) && task.status == .done
                            Divider().padding(.leading, 44)
                            HStack(spacing: 10) {
                                Button {
                                    let next = store.toggleTaskCompletion(task)
                                    if next == .done {
                                        sessionCompletedIds.insert(task.id)
                                    } else {
                                        sessionCompletedIds.remove(task.id)
                                    }
                                } label: {
                                    Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                                        .font(.system(size: 16))
                                        .foregroundStyle(UIStyle.color(for: task.status))
                                }
                                .buttonStyle(.plain)
                                .help(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành")

                                InlinePriorityMenu(level: task.priority) {
                                    store.updateTaskPriority(task, to: $0)
                                }

                                Button { editingTask = task } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(task.title)
                                                .font(.system(size: 13.5, weight: .medium))
                                                .strikethrough(task.status == .done)
                                                .foregroundStyle(task.status == .done ? .secondary : .primary)
                                                .lineLimit(1)
                                            if isJustCompleted {
                                                Text("Vừa xong")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(UIStyle.success)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 1)
                                                    .background(UIStyle.success.opacity(0.12), in: Capsule())
                                            }
                                            SubtaskProgressPill(completed: subs.filter(\.isCompleted).count, total: subs.count)
                                        }
                                        if !task.details.isEmpty {
                                            Text(task.details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Button {
                                    if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                                } label: {
                                    Image(systemName: isTimed ? "stop.circle.fill" : "play.circle")
                                        .foregroundStyle(isTimed ? UIStyle.danger : .secondary)
                                }
                                .buttonStyle(.plain)
                                .help(isTimed ? "Dừng & lưu giờ" : "Bấm giờ công việc")

                                StyledMenu(alignment: .trailing, entries: {
                                    TaskStatus.allCases.map { st in
                                        .item(
                                            title: st.displayName,
                                            systemImage: st.systemImage,
                                            isSelected: st == task.status
                                        ) {
                                            if st == .done && task.status != .done {
                                                sessionCompletedIds.insert(task.id)
                                            } else if st != .done {
                                                sessionCompletedIds.remove(task.id)
                                            }
                                            store.updateTaskStatus(task, to: st)
                                        }
                                    }
                                }) {
                                    QuietBadge(
                                        text: task.status.displayName,
                                        color: theme.color(for: task.status),
                                        showChevron: true
                                    )
                                }
                                .fixedSize()

                                InlineDueDateButton(
                                    dueDate: task.dueDate,
                                    isOverdue: isOverdue,
                                    showEmptyPlaceholder: true,
                                    onChange: { store.updateTaskDueDate(task, to: $0) }
                                )

                                Text(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours))
                                    .font(.system(size: 11.5).monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 60, alignment: .trailing)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .opacity(task.status == .done ? 0.72 : 1.0)
                            .background(
                                isTimed
                                    ? UIStyle.danger.opacity(0.04)
                                    : (isJustCompleted ? UIStyle.success.opacity(0.045) : Color.clear)
                            )
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - 3. Assets Hub

    private var shortcutCategories: [String] {
        Array(Set(projectShortcuts.map(\.category))).sorted()
    }

    private var filteredShortcuts: [FinderShortcut] {
        guard let cat = shortcutCategoryFilter else { return projectShortcuts }
        return projectShortcuts.filter { $0.category == cat }
    }

    private var brokenProjectShortcuts: Int {
        projectShortcuts.filter { !store.systemCache.info(for: $0).exists }.count
    }

    private var assetsHubView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                CleanSection("Thư mục & Tệp Finder", count: projectShortcuts.count) {
                    HStack(spacing: 8) {
                        if brokenProjectShortcuts > 0 {
                            QuietBadge(text: "\(brokenProjectShortcuts) đường dẫn lỗi", color: Color(hex: "#D13B3B"))
                        }
                        Button { isCreatingFolder = true } label: {
                            Label("Tạo thư mục mới", systemImage: "folder.badge.plus")
                        }
                        .controlSize(.small)
                        if let od = store.localOneDriveRoots.first {
                            Button {
                                let urls = MacOSBridge.pickFilesOrFolders(initialDirectory: od, prompt: "Gắn từ OneDrive")
                                store.addFinderShortcuts(urls: urls, to: project.id, category: "OneDrive")
                            } label: {
                                Label("OneDrive-Personal", systemImage: "icloud")
                            }
                            .controlSize(.small)
                        }
                        Button { pickAndAttachFinderItems() } label: {
                            Label("Chọn từ Finder", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .controlSize(.small)
                    }
                } content: {
                    if shortcutCategories.count > 1 {
                        HStack(spacing: 6) {
                            categoryFilterPill("Tất cả", value: nil)
                            ForEach(shortcutCategories, id: \.self) { cat in
                                categoryFilterPill(cat, value: cat)
                            }
                            Spacer()
                        }
                    }

                    if filteredShortcuts.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 24) {
                            Text("Kéo-thả bất kỳ file/folder nào từ Finder vào cửa sổ này hoặc bấm nút ở trên.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    } else {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                ForEach(Array(filteredShortcuts.enumerated()), id: \.element.id) { idx, sc in
                                    FinderShortcutRowView(
                                        shortcut: sc,
                                        cached: store.systemCache.info(for: sc),
                                        accent: accent,
                                        onOpen: { store.openShortcut(sc) },
                                        onReveal: { store.revealShortcut(sc) },
                                        onTerminal: { store.openTerminalForShortcut(sc) },
                                        onCopyPath: {
                                            MacOSBridge.copyToClipboard(store.systemCache.info(for: sc).resolvedPath)
                                            store.showToast("Đã copy đường dẫn: \(sc.label)")
                                        },
                                        onToggleAutoLaunch: {
                                            var copy = sc
                                            copy.autoLaunch.toggle()
                                            store.saveFinderShortcut(copy)
                                        },
                                        onRelocate: { store.relocateShortcut(sc) },
                                        onEdit: { editingShortcut = sc },
                                        onDelete: { store.deleteFinderShortcut(sc) }
                                    )
                                    if idx < filteredShortcuts.count - 1 {
                                        Divider().padding(.leading, 46)
                                    }
                                }
                            }
                        }
                    }
                }

                CleanSection("Liên kết Cloud & Web (OneDrive, Google Drive, Notion cũ)", count: projectCloudLinks.count) {
                    HStack(spacing: 8) {
                        Button {
                            if let raw = MacOSBridge.clipboardString(), SmartURLClassifier.classify(raw) != nil {
                                _ = store.attachSmartItems(urls: [], rawTextStrings: [raw], to: project.id)
                            } else {
                                isAddingCloudLink = true
                            }
                        } label: {
                            Label("Dán URL", systemImage: "doc.on.clipboard")
                        }
                        .controlSize(.small)

                        Button { remoteBrowserProvider = .oneDrive } label: {
                            Label("Duyệt OneDrive", systemImage: "icloud")
                        }
                        .controlSize(.small)

                        Button { remoteBrowserProvider = .googleDrive } label: {
                            Label("Duyệt Google Drive", systemImage: "externaldrive.badge.icloud")
                        }
                        .controlSize(.small)

                        Button { isAddingCloudLink = true } label: {
                            Label("Gắn URL", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .controlSize(.small)
                    }
                } content: {
                    if projectCloudLinks.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 20) {
                            Text("Chưa có tài liệu đám mây nào được gắn vào dự án.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                ForEach(Array(projectCloudLinks.enumerated()), id: \.element.id) { idx, link in
                                    HStack(spacing: 12) {
                                        Image(systemName: link.provider.systemImage)
                                            .foregroundStyle(.secondary)
                                            .frame(width: 22)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(link.title).font(.system(size: 13, weight: .medium))
                                            Text(link.localPath ?? link.webURL)
                                                .font(.caption.monospaced())
                                                .foregroundStyle(.tertiary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        QuietBadge(text: link.provider.displayName, color: link.provider == .oneDrive ? theme.accent : UIStyle.success, showDot: false)
                                        Button("Mở") { store.openCloudLink(link) }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        Button { editingCloudLink = link } label: {
                                            Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .help("Sửa liên kết")
                                        Button { store.deleteCloudLink(link) } label: {
                                            Image(systemName: "trash").font(.caption).foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    if idx < projectCloudLinks.count - 1 {
                                        Divider().padding(.leading, 46)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
            .frame(maxWidth: 1320, alignment: .leading)
        }
    }

    // MARK: - 4. Embedded Project Report Studio (Zero-Lag Async PDF!)

    private var projectReportView: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Xuất báo cáo dự án")
                        .font(.system(size: 16, weight: .semibold))
                    Text("\(metrics.doneCount)/\(metrics.totalTasks) đầu việc · \(metrics.completionPercentage)% hoàn thành")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("NHẬN XÉT KÈM BÁO CÁO")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: $reportExtraNote)
                        .font(.system(size: 12.5))
                        .frame(height: 110)
                        .padding(6)
                        .scrollContentBackground(.hidden)
                        .background(theme.elevatedBg, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.hairline))
                }

                VStack(spacing: 8) {
                    Button {
                        store.exportPDFReport(projectId: project.id, extraNote: reportExtraNote)
                    } label: {
                        Label("Lưu bản in PDF...", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)

                    Button {
                        Task { await store.uploadPDFReportToOneDrive(projectId: project.id, extraNote: reportExtraNote) }
                    } label: {
                        Label("Lưu PDF vào OneDrive", systemImage: "icloud.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    HStack(spacing: 8) {
                        Button {
                            store.exportMarkdownReport(projectId: project.id, extraNote: reportExtraNote)
                        } label: {
                            Text("Markdown").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.exportCSVReport(projectId: project.id, extraNote: reportExtraNote)
                        } label: {
                            Text("CSV Excel").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        let bundle = store.buildReportBundle(projectId: project.id, extraNote: reportExtraNote)
                        MacOSBridge.copyToClipboard(ReportGenerator.generateWeeklySummary(bundle: bundle))
                        store.showToast("Đã copy bản Tóm tắt nhanh dự án")
                    } label: {
                        Label("Copy Tóm tắt nhanh", systemImage: "text.quote")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer()
            }
            .padding(20)
            .frame(width: 280)
            .background(theme.surfaceBg)

            Divider()

            AsyncPDFPreview(store: store, projectId: project.id, extraNote: reportExtraNote)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Helpers

    private func categoryFilterPill(_ title: String, value: String?) -> some View {
        let active = shortcutCategoryFilter == value
        return Button(title) {
            withAnimation(AppleMotion.snappy) { shortcutCategoryFilter = value }
        }
        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(active ? accent.opacity(0.14) : theme.subtleFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(active ? accent.opacity(0.45) : theme.hairline, lineWidth: 0.75))
        .foregroundStyle(active ? accent : .secondary)
        .buttonStyle(.plain)
    }

    private func pickAndAttachFinderItems() {
        let urls = MacOSBridge.pickFilesOrFolders(
            allowFiles: true,
            allowDirectories: true,
            allowsMultiple: true,
            prompt: "Gắn Shortlink vào dự án"
        )
        store.addFinderShortcuts(urls: urls, to: project.id)
    }

    private func handleSmartDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        let projectId = project.id
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    var resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    }
                    if let url = resolvedURL {
                        Task { @MainActor in
                            _ = store.attachSmartItems(urls: [url], to: projectId)
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                    var resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    }
                    if let url = resolvedURL {
                        Task { @MainActor in
                            _ = store.attachSmartItems(urls: [url], to: projectId)
                        }
                    }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                accepted = true
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                    let raw: String?
                    if let str = item as? String {
                        raw = str
                    } else if let data = item as? Data {
                        raw = String(data: data, encoding: .utf8)
                    } else {
                        raw = nil
                    }
                    if let raw, SmartURLClassifier.classify(raw) != nil {
                        Task { @MainActor in
                            _ = store.attachSmartItems(urls: [], rawTextStrings: [raw], to: projectId)
                        }
                    }
                }
            }
        }
        return accepted
    }
}

// MARK: - Isolated Leaf Components (120Hz Zero-Jitter Hover & Zero Main-Thread I/O)

private struct AppLauncherTileView: View {
    let launcher: AppLauncher
    let onLaunch: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onToggleAutoLaunch: () -> Void

    @State private var isHovered = false

    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onLaunch) {
                HStack(spacing: 10) {
                    if launcher.kind == .macApp {
                        NativeFileIcon(path: launcher.appPath, size: 28)
                    } else {
                        Image(systemName: launcher.kind == .webURL ? "globe" : "terminal.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 6))
                    }

                    VStack(alignment: .leading, spacing: 1) {
                        Text(launcher.label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        if let target = launcher.targetPath, !target.isEmpty {
                            Text("→ \(URL(fileURLWithPath: target).lastPathComponent)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else {
                            Text(launcher.kind.displayName)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(TactileTileButtonStyle())

            HStack(spacing: 5) {
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
                .help("Chỉnh sửa nút")

                Button(action: onToggleAutoLaunch) {
                    Image(systemName: launcher.autoLaunch ? "bolt.fill" : "bolt")
                        .font(.system(size: 11))
                        .foregroundStyle(launcher.autoLaunch ? Color(hex: "#C97A18") : .secondary.opacity(isHovered ? 0.7 : 0.25))
                }
                .buttonStyle(.plain)
                .help(launcher.autoLaunch ? "Đang nằm trong Bộ công cụ tự mở" : "Thêm vào nút Mở bộ công cụ")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovered ? theme.elevatedBg : theme.surfaceBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isHovered ? theme.strongHairline : theme.hairline, lineWidth: 0.75)
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button("Khởi chạy ngay", action: onLaunch)
            Button("Chỉnh sửa...", action: onEdit)
            Divider()
            Button("Xóa", role: .destructive, action: onDelete)
        }
    }
}

private struct FinderShortcutRowView: View {
    let shortcut: FinderShortcut
    let cached: CachedShortcutInfo
    let accent: Color
    let onOpen: () -> Void
    let onReveal: () -> Void
    let onTerminal: () -> Void
    let onCopyPath: () -> Void
    let onToggleAutoLaunch: () -> Void
    let onRelocate: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 11) {
            NativeFileIcon(path: cached.resolvedPath, size: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(shortcut.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(cached.exists ? .primary : Color(hex: "#D13B3B"))
                        .lineLimit(1)

                    if shortcut.kind == .oneDriveLocal {
                        Text("OneDrive")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color(hex: "#2F66D0"))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(hex: "#2F66D0").opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
                    }

                    if let appPath = shortcut.openWithAppPath, !appPath.isEmpty {
                        let appName = URL(fileURLWithPath: appPath).deletingPathExtension().lastPathComponent
                        Text("↗ \(appName)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                    }

                    if let metaBadge = cached.metaBadge {
                        Text(metaBadge)
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }

                Text(UIStyle.prettyPath(cached.resolvedPath))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 12)

            // Fixed-width trailing container: bolt stays clickable anytime, extra actions appear cleanly on hover
            HStack(spacing: 6) {
                if !cached.exists {
                    Button("Chọn lại vị trí...", action: onRelocate)
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#D13B3B"))
                        .controlSize(.mini)
                } else {
                    HStack(spacing: 6) {
                        Button("Mở", action: onOpen)
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .controlSize(.mini)

                        Button(action: onReveal) { Image(systemName: "folder") }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Hiện trong Finder")

                        Button(action: onTerminal) { Image(systemName: "terminal") }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Mở Terminal tại thư mục này")

                        Button(action: onEdit) { Image(systemName: "pencil") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Chỉnh sửa shortlink & chọn ứng dụng mở")

                        Button(action: onCopyPath) { Image(systemName: "doc.on.doc") }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Copy đường dẫn")

                        Button(action: onDelete) { Image(systemName: "trash").foregroundStyle(.secondary) }
                            .buttonStyle(.plain)
                            .help("Gỡ shortlink")
                    }
                    .opacity(isHovered ? 1 : 0)
                    .allowsHitTesting(isHovered)

                    Button(action: onToggleAutoLaunch) {
                        Image(systemName: shortcut.autoLaunch ? "bolt.fill" : "bolt")
                            .font(.system(size: 11.5))
                            .foregroundStyle(shortcut.autoLaunch ? Color(hex: "#C97A18") : .secondary.opacity(isHovered ? 0.85 : 0.32))
                    }
                    .buttonStyle(.plain)
                    .help(shortcut.autoLaunch ? "Đang nằm trong Bộ công cụ tự mở — bấm để tắt" : "Bấm để tự mở cùng nút Mở bộ công cụ")
                }
            }
            .frame(width: 224, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture {
            if cached.exists { onOpen() }
        }
        .contextMenu {
            Button("Mở", action: onOpen)
            Button("Hiện trong Finder", action: onReveal)
            Button("Mở Terminal tại đây", action: onTerminal)
            Button("Copy đường dẫn", action: onCopyPath)
            Divider()
            Button("Chỉnh sửa & Chọn app mở...", action: onEdit)
            Button("Chọn lại vị trí...", action: onRelocate)
            Divider()
            Button("Gỡ shortlink", role: .destructive, action: onDelete)
        }
    }
}

// MARK: - Isolated Cockpit Typing Components (Keystrokes Never Re-Render Parent ProjectHubView!)

private struct KanbanQuickAddField: View {
    let accent: Color
    /// Called with the trimmed title on submit (nil when empty).
    let onFinish: (String?) -> Void

    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Tiêu đề (hỗ trợ @mai !cao #tag), Enter...", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .padding(10)
            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(accent, lineWidth: 1.25))
            .focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit {
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = ""
                onFinish(trimmed.isEmpty ? nil : trimmed)
            }
    }
}

private struct ProjectNotesCardView: View {
    @Bindable var store: AppStore
    let project: Project
    let accent: Color

    @State private var notesDraft = ""
    @State private var notesProjectId: UUID? = nil
    @State private var notesSaveState = ""
    @State private var notesViewMode = 0
    @State private var notesDebounceTask: Task<Void, Never>?

    var body: some View {
        CleanSection("Ghi chú & Tài liệu (Markdown)") {
            HStack(spacing: 8) {
                if !notesSaveState.isEmpty {
                    Text(notesSaveState)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                StyledMenu(alignment: .trailing, entries: {
                    [
                        .item(title: "Ghi chú cuộc họp", systemImage: "person.2") {
                            appendNoteTemplate("""
                            ## Ghi chú họp (\(UIStyle.shortDate(Date())))
                            - **Thành phần:**
                            - **Nội dung chính:**
                            - **Việc cần làm tiếp:**
                            - [ ] 
                            """)
                        },
                        .item(title: "Tóm tắt tiến độ tuần", systemImage: "chart.bar.doc.horizontal") {
                            appendNoteTemplate("""
                            ## Tiến độ tuần (\(UIStyle.shortDate(Date())))
                            - **Đã hoàn thành:**
                            - **Đang vướng mắc:**
                            - **Ưu tiên tuần tới:**
                            """)
                        },
                        .item(title: "Brief / Quyết định", systemImage: "doc.text") {
                            appendNoteTemplate("""
                            ## Quyết định dự án
                            > Bối cảnh và lý do lựa chọn phương án.
                            - Phương án chốt:
                            """)
                        }
                    ]
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "text.badge.plus")
                            .font(.system(size: 11))
                        Text("Mẫu")
                            .font(.caption.weight(.medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .fixedSize()

                Picker("Chế độ ghi chú", selection: $notesViewMode) {
                    Text("Soạn").tag(0)
                    Text("Xem").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.mini)
                .frame(width: 96)
            }
        } content: {
            HairlineSurface(cornerRadius: 10, padding: 10) {
                if notesViewMode == 0 {
                    TextEditor(text: $notesDraft)
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .frame(minHeight: 200)
                        .scrollContentBackground(.hidden)
                        .onChange(of: notesDraft) { _, newValue in
                            scheduleAutoSaveNotes(newValue)
                        }
                } else {
                    ScrollView {
                        MarkdownNotesPreview(markdown: notesDraft, accent: accent)
                            .padding(4)
                    }
                    .frame(minHeight: 200, maxHeight: 320)
                }
            }
        }
        .onAppear {
            notesProjectId = project.id
            notesDraft = project.notes
            notesSaveState = ""
        }
        .onDisappear {
            flushPendingNotes()
        }
        .onChange(of: project.id) { _, newId in
            flushPendingNotes()
            notesProjectId = newId
            notesDraft = project.notes
            notesSaveState = ""
        }
    }

    private func scheduleAutoSaveNotes(_ newValue: String) {
        let targetId = notesProjectId ?? project.id
        let currentStored = store.project(for: targetId)?.notes ?? ""
        guard newValue != currentStored else { return }
        notesSaveState = "Đang lưu..."
        notesDebounceTask?.cancel()
        notesDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            store.updateProjectNotes(projectId: targetId, notes: newValue)
            notesSaveState = "Đã lưu"
        }
    }

    private func flushPendingNotes() {
        notesDebounceTask?.cancel()
        guard let targetId = notesProjectId,
              let currentStored = store.project(for: targetId)?.notes,
              notesDraft != currentStored else { return }
        store.updateProjectNotes(projectId: targetId, notes: notesDraft)
    }

    private func appendNoteTemplate(_ snippet: String) {
        if notesDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            notesDraft = snippet
        } else {
            notesDraft += "\n\n" + snippet
        }
        notesViewMode = 0
        scheduleAutoSaveNotes(notesDraft)
    }
}

private struct CockpitTaskRowView: View {
    let task: TaskItem
    let isOverdue: Bool
    let isJustCompleted: Bool
    let subtasksCompleted: Int
    let subtasksTotal: Int
    let isTimerActive: Bool
    let onToggleDone: () -> Void
    let onChangePriority: (PriorityLevel) -> Void
    let onChangeDueDate: (Date?) -> Void
    let onToggleTimer: () -> Void
    let onPushCalendar: () -> Void
    let onEdit: () -> Void

    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 9) {
            Button(action: onToggleDone) {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                    .font(.system(size: 15))
                    .foregroundStyle(theme.color(for: task.status))
            }
            .buttonStyle(.plain)
            .help(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành")

            InlinePriorityMenu(level: task.priority, onSelect: onChangePriority)

            Button(action: onEdit) {
                HStack(spacing: 6) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .medium))
                        .strikethrough(task.status == .done)
                        .foregroundStyle(task.status == .done ? .secondary : .primary)
                        .lineLimit(1)

                    if isJustCompleted {
                        Text("Vừa xong")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(UIStyle.success)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1)
                            .background(UIStyle.success.opacity(0.12), in: Capsule())
                    }

                    SubtaskProgressPill(completed: subtasksCompleted, total: subtasksTotal)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Due date stays ALWAYS visible & clickable — never hidden behind hover icons!
            InlineDueDateButton(
                dueDate: task.dueDate,
                isOverdue: isOverdue,
                showEmptyPlaceholder: isHovered,
                onChange: onChangeDueDate
            )

            Button(action: onToggleTimer) {
                Image(systemName: isTimerActive ? "stop.circle.fill" : "play.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(isTimerActive ? UIStyle.danger : .secondary)
            }
            .buttonStyle(.plain)
            .opacity((isHovered || isTimerActive) ? 1 : 0.35)
            .help(isTimerActive ? "Dừng & lưu giờ" : "Bắt đầu bấm giờ")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .opacity(task.status == .done ? 0.72 : 1.0)
        .background(
            isTimerActive
                ? UIStyle.danger.opacity(0.04)
                : (isJustCompleted ? UIStyle.success.opacity(0.045) : (isHovered ? UIStyle.hoverFill : Color.clear))
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành", action: onToggleDone)
            Button(isTimerActive ? "Dừng & lưu giờ" : "Bắt đầu bấm giờ", action: onToggleTimer)
            Button("Đẩy hạn chót lên lịch", action: onPushCalendar)
            Divider()
            Button("Chỉnh sửa chi tiết...", action: onEdit)
        }
    }
}

private struct KanbanTaskCardView: View {
    let task: TaskItem
    let isOverdue: Bool
    let subtasksCompleted: Int
    let subtasksTotal: Int
    let isTimerActive: Bool
    let onEdit: () -> Void
    let onChangePriority: (PriorityLevel) -> Void
    let onChangeDueDate: (Date?) -> Void
    let onToggleTimer: () -> Void
    let onPushCalendar: () -> Void
    let onMoveStatus: (TaskStatus) -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Button(action: onEdit) {
                    Text(task.title)
                        .font(.system(size: 13, weight: .medium))
                        .strikethrough(task.status == .done)
                        .foregroundStyle(task.status == .done ? .secondary : .primary)
                        .lineSpacing(2)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)

                InlinePriorityMenu(level: task.priority, onSelect: onChangePriority)
            }

            if !task.details.isEmpty {
                Text(task.details)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if !task.tagList.isEmpty || subtasksTotal > 0 {
                HStack(spacing: 4) {
                    SubtaskProgressPill(completed: subtasksCompleted, total: subtasksTotal)
                    ForEach(task.tagList.prefix(3), id: \.self) { tag in
                        TagPill(text: tag, fontSize: 10.5)
                    }
                }
            }

            HStack(spacing: 6) {
                InlineDueDateButton(
                    dueDate: task.dueDate,
                    isOverdue: isOverdue,
                    showEmptyPlaceholder: isHovered,
                    alignment: .leading,
                    onChange: onChangeDueDate
                )

                if task.estimatedHours > 0 || task.actualHours > 0 {
                    Text(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Spacer()

                HStack(spacing: 6) {
                    Button(action: onToggleTimer) {
                        Image(systemName: isTimerActive ? "stop.circle.fill" : "play.circle")
                            .font(.system(size: 12.5))
                            .foregroundStyle(isTimerActive ? UIStyle.danger : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help(isTimerActive ? "Dừng & lưu giờ" : "Bắt đầu bấm giờ")

                    Button(action: onPushCalendar) {
                        Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                            .font(.system(size: 11.5))
                            .foregroundStyle(task.calendarEventId != nil ? UIStyle.success : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Đẩy hạn chót lên lịch")
                }
                .opacity((isHovered || isTimerActive) ? 1 : 0)
                .allowsHitTesting(isHovered || isTimerActive)
            }
        }
        .padding(11)
        .background(isTimerActive ? UIStyle.danger.opacity(0.05) : theme.elevatedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(
                    isTimerActive ? UIStyle.danger.opacity(0.55) : (isOverdue ? UIStyle.danger.opacity(0.45) : (isHovered ? theme.strongHairline : theme.hairline)),
                    lineWidth: isTimerActive ? 1.2 : 0.75
                )
        )
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button(isTimerActive ? "Dừng & lưu bấm giờ" : "Bắt đầu bấm giờ", action: onToggleTimer)
            Divider()
            ForEach(TaskStatus.allCases) { st in
                Button("Chuyển sang: \(st.displayName)") { onMoveStatus(st) }
            }
            Divider()
            Button("Chỉnh sửa chi tiết...", action: onEdit)
            Button("Đẩy lên lịch", action: onPushCalendar)
            Divider()
            Button("Xóa công việc", role: .destructive, action: onDelete)
        }
    }
}
