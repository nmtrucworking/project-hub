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

    // Inline Quick-Add & Auto-save Notes
    @State private var quickTaskTitle = ""
    @State private var kanbanQuickAddColumn: TaskStatus?
    @State private var kanbanQuickAddText = ""
    @State private var notesDraft = ""
    @State private var notesSaveState: String = ""
    @State private var notesDebounceTask: Task<Void, Never>?

    // Hover states
    @State private var hoveredLauncherId: UUID?
    @State private var hoveredShortcutId: UUID?
    @State private var hoveredTaskId: UUID?
    @State private var dropTargetedColumn: TaskStatus?

    // Modals & Filters
    @State private var isEditingProject = false
    @State private var editingTask: TaskItem?
    @State private var isAddingTask = false
    @State private var isAddingMilestone = false
    @State private var isAddingLauncher = false
    @State private var editingLauncher: AppLauncher?
    @State private var isAddingCloudLink = false
    @State private var remoteBrowserProvider: CloudProvider?
    @State private var taskViewMode = 0
    @State private var taskSearchQuery = ""
    @State private var reportExtraNote = ""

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
        VStack(spacing: 0) {
            unifiedHeader

            Divider()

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

                // Crisp full-area Finder drop overlay when dragging files over the project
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
                                Text("Thả tệp hoặc thư mục Finder để gắn Shortlink")
                                    .font(.headline)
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
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFileDrop(providers: providers)
            }
        }
        .onAppear {
            notesDraft = project.notes
            notesSaveState = ""
        }
        .onChange(of: project.id) { _, _ in
            notesDebounceTask?.cancel()
            notesDraft = project.notes
            notesSaveState = ""
        }
        .sheet(isPresented: $isEditingProject) {
            ProjectEditorSheet(store: store, project: project)
        }
        .sheet(isPresented: $isAddingTask) {
            TaskEditorSheet(store: store, projectId: project.id, task: nil)
        }
        .sheet(item: $editingTask) { task in
            TaskEditorSheet(store: store, projectId: project.id, task: task)
        }
        .sheet(isPresented: $isAddingMilestone) {
            MilestoneEditorSheet(store: store, projectId: project.id)
        }
        .sheet(isPresented: $isAddingLauncher) {
            AppLauncherEditorSheet(store: store, projectId: project.id, launcher: nil)
        }
        .sheet(item: $editingLauncher) { launcher in
            AppLauncherEditorSheet(store: store, projectId: project.id, launcher: launcher)
        }
        .sheet(isPresented: $isAddingCloudLink) {
            CloudLinkEditorSheet(store: store, projectId: project.id)
        }
        .sheet(item: $remoteBrowserProvider) { provider in
            RemoteFileBrowserSheet(store: store, projectId: project.id, provider: provider)
        }
    }

    // MARK: - Single Unified Header + Underline Tab Strip

    private var unifiedHeader: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                // Minimal tactile project icon
                Image(systemName: project.iconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 34, height: 34)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(accent.opacity(0.22), lineWidth: 0.75))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(project.name)
                            .font(.system(size: 19, weight: .semibold))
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
                            Text(project.summary)
                                .lineLimit(1)
                        }
                        if let due = project.dueDate {
                            Text("· Hạn \(UIStyle.shortDate(due))")
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                }

                Spacer()

                // Quiet status switcher
                Menu {
                    ForEach(ProjectStatus.allCases) { st in
                        Button {
                            var copy = project
                            copy.status = st
                            store.saveProject(copy)
                        } label: {
                            Label(st.displayName, systemImage: st.systemImage)
                        }
                    }
                } label: {
                    QuietBadge(text: project.status.displayName, color: UIStyle.color(for: project.status))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Inline slim progress
                HStack(spacing: 7) {
                    LinearSlimProgress(progress: metrics.completionRate, tint: accent, height: 5)
                        .frame(width: 64)
                    Text("\(metrics.completionPercentage)%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                // Signature 1-click Workspace Launch Button
                Button {
                    store.launchWorkspace(for: project.id)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11))
                        Text(autoLaunchCount > 0 ? "Mở bộ công cụ (\(autoLaunchCount))" : "Mở bộ công cụ")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.regular)
                .help("Khởi chạy đồng loạt các ứng dụng và thư mục Finder đã đánh dấu Tia sét")

                Menu {
                    Button("Chỉnh sửa dự án...") { isEditingProject = true }
                    Button("Xuất báo cáo PDF...") { store.exportPDFReport(projectId: project.id) }
                    Divider()
                    Button("Xóa dự án", role: .destructive) { store.deleteProject(project) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 24)
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // Integrated Underline Tab Strip (Linear / Xcode craft)
            HStack(spacing: 4) {
                ForEach(ProjectHubTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 7) {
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
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .padding(.horizontal, 10)
                            .padding(.top, 4)

                            ZStack {
                                Rectangle().fill(Color.clear).frame(height: 2)
                                if isSelected {
                                    Capsule()
                                        .fill(accent)
                                        .frame(height: 2)
                                        .matchedGeometryEffect(id: "ActiveTabUnderline", in: tabNamespace)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // Subtle inline utility actions
                HStack(spacing: 6) {
                    Button {
                        pickAndAttachFinderItems()
                    } label: {
                        Label("Finder", systemImage: "folder.badge.plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        isAddingLauncher = true
                    } label: {
                        Label("App", systemImage: "plus.app")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        isAddingTask = true
                    } label: {
                        Label("Việc mới", systemImage: "plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.bottom, 6)
            }
            .padding(.horizontal, 24)
        }
        .background(UIStyle.canvasBg)
    }

    // MARK: - 1. Cockpit View (Calm, Airy, High-Signal)

    private var cockpitView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Project Launchpad (macOS Dock Strip)
                CleanSection("Bộ công cụ & Ứng dụng", count: projectLaunchers.count) {
                    Button {
                        isAddingLauncher = true
                    } label: {
                        Label("Thêm ứng dụng", systemImage: "plus")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                } content: {
                    if projectLaunchers.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 14) {
                            HStack {
                                Image(systemName: "app.dashed")
                                    .foregroundStyle(.tertiary)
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
                                appLauncherTile(launcher)
                            }
                        }
                    }
                }

                // Finder Shortlinks Hub (Signature feature)
                CleanSection("Shortlink Finder & OneDrive", count: projectShortcuts.count) {
                    HStack(spacing: 10) {
                        if let od = store.localOneDriveRoots.first {
                            Button {
                                let urls = MacOSBridge.pickFilesOrFolders(initialDirectory: od, prompt: "Gắn từ OneDrive")
                                store.addFinderShortcuts(urls: urls, to: project.id, category: "OneDrive")
                            } label: {
                                Label("OneDrive-Personal", systemImage: "icloud")
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                        Button {
                            pickAndAttachFinderItems()
                        } label: {
                            Label("Chọn từ Finder", systemImage: "plus")
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(accent)
                    }
                } content: {
                    if projectShortcuts.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 20) {
                            HStack(spacing: 12) {
                                Image(systemName: "folder.badge.plus")
                                    .font(.title3)
                                    .foregroundStyle(.tertiary)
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
                                    finderShortcutRow(sc)
                                    if idx < projectShortcuts.count - 1 {
                                        Divider().padding(.leading, 46)
                                    }
                                }
                            }
                        }
                    }
                }

                // Balanced Lower 2-Column Cockpit
                HStack(alignment: .top, spacing: 26) {
                    // Left: Inline Quick-Add + Active Tasks + Milestones
                    VStack(alignment: .leading, spacing: 24) {
                        CleanSection("Công việc đang mở", count: projectTasks.filter { $0.status != .done }.count) {
                            Button("Mở bảng Kanban →") {
                                withAnimation(.easeOut(duration: 0.16)) { selectedTab = .tasks }
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(accent)
                        } content: {
                            HairlineSurface(cornerRadius: 10) {
                                VStack(spacing: 0) {
                                    // Inline Quick-Add Bar (Things 3 / Linear zero-friction)
                                    HStack(spacing: 10) {
                                        Image(systemName: "plus.circle")
                                            .font(.system(size: 14))
                                            .foregroundStyle(accent)
                                        TextField("Thêm công việc nhanh, nhấn Enter để tạo...", text: $quickTaskTitle)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 13))
                                            .onSubmit { submitQuickTask() }
                                        if !quickTaskTitle.isEmpty {
                                            KeyCap(text: "⏎")
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(UIStyle.subtleFill)

                                    let activeTasks = projectTasks
                                        .filter { $0.status != .done }
                                        .sorted { lhs, rhs in
                                            if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue }
                                            if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                                            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
                                        }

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
                                        ForEach(activeTasks.prefix(8)) { task in
                                            Divider().padding(.leading, 38)
                                            cockpitTaskRow(task)
                                        }
                                    }
                                }
                            }
                        }

                        CleanSection("Mốc quan trọng", count: projectMilestones.count) {
                            Button {
                                isAddingMilestone = true
                            } label: {
                                Label("Thêm mốc", systemImage: "plus")
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        } content: {
                            if projectMilestones.isEmpty {
                                Text("Chưa có mốc quan trọng nào.")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            } else {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(projectMilestones.enumerated()), id: \.element.id) { idx, ms in
                                            HStack(spacing: 10) {
                                                Button {
                                                    withAnimation(.easeOut(duration: 0.15)) {
                                                        store.toggleMilestone(ms)
                                                    }
                                                } label: {
                                                    Image(systemName: ms.isCompleted ? "checkmark.circle.fill" : "circle")
                                                        .font(.system(size: 14))
                                                        .foregroundStyle(ms.isCompleted ? Color(hex: "#1F8A65") : .secondary)
                                                }
                                                .buttonStyle(.plain)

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
                                                Spacer()
                                                Text(UIStyle.compactDate(ms.dueDate))
                                                    .font(.system(size: 11.5).monospacedDigit())
                                                    .foregroundStyle(.secondary)
                                                Button {
                                                    store.deleteMilestone(ms)
                                                } label: {
                                                    Image(systemName: "xmark")
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(.tertiary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)

                                            if idx < projectMilestones.count - 1 {
                                                Divider().padding(.leading, 38)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right Rail: Auto-saving Brief Notes + Cloud Links + Project Events
                    VStack(alignment: .leading, spacing: 24) {
                        CleanSection("Ghi chú & Brief") {
                            if !notesSaveState.isEmpty {
                                Text(notesSaveState)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        } content: {
                            HairlineSurface(cornerRadius: 10, padding: 10) {
                                TextEditor(text: $notesDraft)
                                    .font(.system(size: 13))
                                    .lineSpacing(3)
                                    .frame(minHeight: 190)
                                    .scrollContentBackground(.hidden)
                                    .onChange(of: notesDraft) { _, newValue in
                                        scheduleAutoSaveNotes(newValue)
                                    }
                            }
                        }

                        CleanSection("Tài liệu Cloud", count: projectCloudLinks.count) {
                            HStack(spacing: 8) {
                                Button("OneDrive") { remoteBrowserProvider = .oneDrive }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(accent)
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
                                        ForEach(Array(projectCloudLinks.prefix(5).enumerated()), id: \.element.id) { idx, link in
                                            HStack(spacing: 9) {
                                                Image(systemName: link.provider.systemImage)
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 18)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(link.title)
                                                        .font(.system(size: 12.5, weight: .medium))
                                                        .lineLimit(1)
                                                    Text(link.provider.displayName)
                                                        .font(.caption2)
                                                        .foregroundStyle(.tertiary)
                                                }
                                                Spacer()
                                                Image(systemName: "arrow.up.right")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(.tertiary)
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .contentShape(Rectangle())
                                            .onTapGesture { store.openCloudLink(link) }

                                            if idx < min(projectCloudLinks.count, 5) - 1 {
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
                                        ForEach(Array(projectEvents.prefix(4).enumerated()), id: \.element.id) { idx, ev in
                                            HStack(spacing: 10) {
                                                RoundedRectangle(cornerRadius: 2)
                                                    .fill(accent)
                                                    .frame(width: 3, height: 26)
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(ev.title)
                                                        .font(.system(size: 12.5, weight: .medium))
                                                        .lineLimit(1)
                                                    Text("\(UIStyle.dateTime(ev.startDate)) · \(ev.source.displayName)")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            if idx < min(projectEvents.count, 4) - 1 {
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
            .padding(.vertical, 22)
            .frame(maxWidth: 1320, alignment: .leading)
        }
    }

    // MARK: - App Launcher Tactile Tile

    private func appLauncherTile(_ launcher: AppLauncher) -> some View {
        let isHovered = hoveredLauncherId == launcher.id
        return HStack(spacing: 10) {
            Button {
                store.triggerLauncher(launcher)
            } label: {
                HStack(spacing: 10) {
                    if launcher.kind == .macApp && FileManager.default.fileExists(atPath: launcher.appPath) {
                        NativeFileIcon(path: launcher.appPath, size: 28)
                    } else {
                        Image(systemName: launcher.kind == .webURL ? "globe" : "terminal.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 6))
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
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                if isHovered {
                    Button {
                        editingLauncher = launcher
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Chỉnh sửa nút")
                }

                Button {
                    var copy = launcher
                    copy.autoLaunch.toggle()
                    store.saveAppLauncher(copy)
                } label: {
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
                .fill(isHovered ? UIStyle.elevatedBg : UIStyle.surfaceBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isHovered ? UIStyle.strongHairline : UIStyle.hairline, lineWidth: 1)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredLauncherId = hovering ? launcher.id : nil
            }
        }
        .contextMenu {
            Button("Khởi chạy ngay") { store.triggerLauncher(launcher) }
            Button("Chỉnh sửa...") { editingLauncher = launcher }
            Divider()
            Button("Xóa", role: .destructive) { store.deleteAppLauncher(launcher) }
        }
    }

    // MARK: - Finder Shortlink Clean Row (Hover-Revealed Precision Controls)

    private func finderShortcutRow(_ shortcut: FinderShortcut) -> some View {
        let resolved = MacOSBridge.resolveShortcut(shortcut)
        let isHovered = hoveredShortcutId == shortcut.id
        let metaBadge = resolved.exists ? UIStyle.fileMetadataBadge(path: resolved.url.path, isDirectory: resolved.isDirectory) : nil

        return HStack(spacing: 11) {
            NativeFileIcon(path: resolved.url.path, size: 24)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(shortcut.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(resolved.exists ? .primary : Color(hex: "#D13B3B"))
                        .lineLimit(1)

                    if shortcut.kind == .oneDriveLocal {
                        Text("OneDrive")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color(hex: "#2F66D0"))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(hex: "#2F66D0").opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
                    }

                    if let metaBadge {
                        Text(metaBadge)
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }

                Text(UIStyle.prettyPath(resolved.url.path))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if !resolved.exists {
                Button("Chọn lại vị trí...") {
                    store.relocateShortcut(shortcut)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "#D13B3B"))
                .controlSize(.mini)
            } else if isHovered {
                HStack(spacing: 6) {
                    Button {
                        store.openShortcut(shortcut)
                    } label: {
                        Text("Mở")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.mini)

                    Button {
                        store.revealShortcut(shortcut)
                    } label: {
                        Image(systemName: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Hiện trong Finder")

                    Button {
                        store.openTerminalForShortcut(shortcut)
                    } label: {
                        Image(systemName: "terminal")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Mở Terminal tại thư mục này")

                    Button {
                        MacOSBridge.copyToClipboard(resolved.url.path)
                        store.showToast("Đã copy đường dẫn: \(shortcut.label)")
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Copy đường dẫn")

                    Button {
                        var copy = shortcut
                        copy.autoLaunch.toggle()
                        store.saveFinderShortcut(copy)
                    } label: {
                        Image(systemName: shortcut.autoLaunch ? "bolt.fill" : "bolt")
                            .foregroundStyle(shortcut.autoLaunch ? Color(hex: "#C97A18") : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Tự mở cùng Bộ công cụ")

                    Button {
                        store.deleteFinderShortcut(shortcut)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Gỡ shortlink")
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 8) {
                    if shortcut.autoLaunch {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: "#C97A18"))
                    }
                    Circle()
                        .fill(Color(hex: "#1F8A65"))
                        .frame(width: 6, height: 6)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredShortcutId = hovering ? shortcut.id : nil
            }
        }
        .onTapGesture {
            if resolved.exists { store.openShortcut(shortcut) }
        }
    }

    // MARK: - Cockpit Task Row

    private func cockpitTaskRow(_ task: TaskItem) -> some View {
        let isHovered = hoveredTaskId == task.id
        return HStack(spacing: 10) {
            Button {
                let next: TaskStatus = task.status == .todo ? .inProgress : .done
                withAnimation(.easeOut(duration: 0.15)) {
                    store.updateTaskStatus(task, to: next)
                }
            } label: {
                Image(systemName: task.status == .inProgress ? "circle.inset.filled" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(UIStyle.color(for: task.status))
            }
            .buttonStyle(.plain)
            .help(task.status == .todo ? "Bắt đầu làm" : "Hoàn thành")

            PriorityIndicator(level: task.priority)

            Text(task.title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)

            Spacer()

            if isHovered {
                HStack(spacing: 8) {
                    Button {
                        Task { await store.pushTaskDeadlineToCalendar(task) }
                    } label: {
                        Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                            .font(.system(size: 12))
                            .foregroundStyle(task.calendarEventId != nil ? Color(hex: "#1F8A65") : .secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Đẩy hạn chót lên Google Calendar")

                    Button {
                        editingTask = task
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity)
            }

            if let due = task.dueDate {
                Text(UIStyle.compactDate(due))
                    .font(.system(size: 11.5, weight: task.isOverdue ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(task.isOverdue ? Color(hex: "#D13B3B") : .secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredTaskId = hovering ? task.id : nil
            }
        }
        .onTapGesture(count: 2) { editingTask = task }
    }

    // MARK: - 2. Linear-Style Tasks View (Kanban + List)

    private var tasksView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    viewSwitchPill("Kanban", icon: "rectangle.split.3x1", active: taskViewMode == 0) { taskViewMode = 0 }
                    viewSwitchPill("Danh sách", icon: "list.bullet", active: taskViewMode == 1) { taskViewMode = 1 }
                }
                .padding(3)
                .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    TextField("Lọc công việc theo tiêu đề hoặc thẻ...", text: $taskSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(UIStyle.surfaceBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline))
                .frame(maxWidth: 300)

                Spacer()

                Text("\(filteredTasks.count) công việc")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 10)

            Divider()

            if taskViewMode == 0 {
                kanbanBoard
            } else {
                taskListView
            }
        }
    }

    private func viewSwitchPill(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(active ? UIStyle.elevatedBg : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .foregroundStyle(active ? .primary : .secondary)
        }
        .buttonStyle(.plain)
    }

    private var filteredTasks: [TaskItem] {
        let q = taskSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return projectTasks }
        return projectTasks.filter {
            $0.title.lowercased().contains(q)
                || $0.tags.lowercased().contains(q)
                || $0.details.lowercased().contains(q)
        }
    }

    private var kanbanBoard: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(TaskStatus.allCases) { columnStatus in
                    let colTasks = filteredTasks.filter { $0.status == columnStatus }
                    let isTargeted = dropTargetedColumn == columnStatus

                    VStack(alignment: .leading, spacing: 10) {
                        // Clean Linear Column Header
                        HStack(spacing: 7) {
                            Circle()
                                .fill(UIStyle.color(for: columnStatus))
                                .frame(width: 7, height: 7)
                            Text(columnStatus.displayName)
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(colTasks.count)")
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundStyle(.tertiary)
                            Spacer()
                            Button {
                                kanbanQuickAddColumn = (kanbanQuickAddColumn == columnStatus) ? nil : columnStatus
                                kanbanQuickAddText = ""
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Thêm nhanh vào cột \(columnStatus.displayName)")
                        }
                        .padding(.horizontal, 4)

                        // Per-column inline creator
                        if kanbanQuickAddColumn == columnStatus {
                            TextField("Tiêu đề việc mới (Enter)...", text: $kanbanQuickAddText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .padding(10)
                                .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(accent, lineWidth: 1.25))
                                .onSubmit {
                                    let trimmed = kanbanQuickAddText.trimmingCharacters(in: .whitespacesAndNewlines)
                                    if !trimmed.isEmpty {
                                        store.saveTask(TaskItem(projectId: project.id, title: trimmed, status: columnStatus))
                                    }
                                    kanbanQuickAddText = ""
                                    kanbanQuickAddColumn = nil
                                }
                        }

                        ScrollView {
                            LazyVStack(spacing: 8) {
                                ForEach(colTasks) { task in
                                    kanbanCard(task)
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
                            .fill(isTargeted ? accent.opacity(0.06) : UIStyle.subtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isTargeted ? accent.opacity(0.55) : UIStyle.hairline, lineWidth: isTargeted ? 1.5 : 0.75)
                    )
                    .dropDestination(for: String.self) { items, _ in
                        guard let idStr = items.first,
                              let uuid = UUID(uuidString: idStr),
                              let task = projectTasks.first(where: { $0.id == uuid }) else {
                            return false
                        }
                        store.updateTaskStatus(task, to: columnStatus)
                        return true
                    } isTargeted: { targeted in
                        withAnimation(.easeOut(duration: 0.12)) {
                            dropTargetedColumn = targeted ? columnStatus : (dropTargetedColumn == columnStatus ? nil : dropTargetedColumn)
                        }
                    }
                }
            }
            .padding(22)
        }
    }

    private func kanbanCard(_ task: TaskItem) -> some View {
        let isHovered = hoveredTaskId == task.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Text(task.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineSpacing(2)
                    .lineLimit(3)
                Spacer(minLength: 4)
                PriorityIndicator(level: task.priority)
            }

            if !task.details.isEmpty {
                Text(task.details)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if !task.tagList.isEmpty {
                HStack(spacing: 4) {
                    ForEach(task.tagList.prefix(3), id: \.self) { tag in
                        Text(tag)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
            }

            HStack(spacing: 8) {
                if let due = task.dueDate {
                    HStack(spacing: 3) {
                        Image(systemName: "calendar")
                            .font(.system(size: 10))
                        Text(UIStyle.compactDate(due))
                            .font(.system(size: 11, weight: task.isOverdue ? .semibold : .regular).monospacedDigit())
                    }
                    .foregroundStyle(task.isOverdue ? Color(hex: "#D13B3B") : .secondary)
                }
                if task.estimatedHours > 0 {
                    Text(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours))
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                Spacer()

                if isHovered {
                    HStack(spacing: 6) {
                        Button {
                            Task { await store.pushTaskDeadlineToCalendar(task) }
                        } label: {
                            Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                                .font(.system(size: 11.5))
                                .foregroundStyle(task.calendarEventId != nil ? Color(hex: "#1F8A65") : .secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            editingTask = task
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .transition(.opacity)
                }
            }
        }
        .padding(11)
        .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(task.isOverdue ? Color(hex: "#D13B3B").opacity(0.45) : (isHovered ? UIStyle.strongHairline : UIStyle.hairline), lineWidth: 1)
        )
        .shadow(color: .black.opacity(isHovered ? 0.06 : 0.02), radius: isHovered ? 5 : 2, y: 1)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredTaskId = hovering ? task.id : nil
            }
        }
        .onTapGesture(count: 2) { editingTask = task }
        .contextMenu {
            ForEach(TaskStatus.allCases) { st in
                Button("Chuyển sang: \(st.displayName)") { store.updateTaskStatus(task, to: st) }
            }
            Divider()
            Button("Chỉnh sửa...") { editingTask = task }
            Button("Đẩy lên Google Calendar") { Task { await store.pushTaskDeadlineToCalendar(task) } }
            Divider()
            Button("Xóa công việc", role: .destructive) { store.deleteTask(task) }
        }
    }

    private var taskListView: some View {
        ScrollView {
            HairlineSurface(cornerRadius: 10) {
                VStack(spacing: 0) {
                    ForEach(Array(filteredTasks.enumerated()), id: \.element.id) { idx, task in
                        HStack(spacing: 12) {
                            Menu {
                                ForEach(TaskStatus.allCases) { st in
                                    Button(st.displayName) { store.updateTaskStatus(task, to: st) }
                                }
                            } label: {
                                Image(systemName: task.status.systemImage)
                                    .foregroundStyle(UIStyle.color(for: task.status))
                            }
                            .menuStyle(.borderlessButton)
                            .frame(width: 22)

                            PriorityIndicator(level: task.priority)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(task.title).font(.system(size: 13.5, weight: .medium))
                                if !task.details.isEmpty {
                                    Text(task.details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                            QuietBadge(text: task.status.displayName, color: UIStyle.color(for: task.status))
                            Text(UIStyle.compactDate(task.dueDate))
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(task.isOverdue ? Color(hex: "#D13B3B") : .secondary)
                                .frame(width: 72, alignment: .trailing)
                            Text(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours))
                                .font(.system(size: 11.5).monospacedDigit())
                                .foregroundStyle(.tertiary)
                                .frame(width: 64, alignment: .trailing)
                            Button("Sửa") { editingTask = task }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        if idx < filteredTasks.count - 1 {
                            Divider().padding(.leading, 44)
                        }
                    }
                }
            }
            .padding(24)
        }
    }

    // MARK: - 3. Assets Hub (Finder + OneDrive + Google Drive)

    private var assetsHubView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                CleanSection("Thư mục & Tệp Finder", count: projectShortcuts.count) {
                    HStack(spacing: 8) {
                        if let od = store.localOneDriveRoots.first {
                            Button {
                                let urls = MacOSBridge.pickFilesOrFolders(initialDirectory: od, prompt: "Gắn từ OneDrive")
                                store.addFinderShortcuts(urls: urls, to: project.id, category: "OneDrive")
                            } label: {
                                Label("Chọn từ OneDrive-Personal", systemImage: "icloud")
                            }
                            .controlSize(.small)
                        }
                        Button {
                            pickAndAttachFinderItems()
                        } label: {
                            Label("Chọn từ Finder", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .controlSize(.small)
                    }
                } content: {
                    if projectShortcuts.isEmpty {
                        HairlineSurface(cornerRadius: 10, padding: 24) {
                            Text("Kéo-thả bất kỳ file/folder nào từ Finder vào cửa sổ này hoặc bấm nút ở trên.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    } else {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                ForEach(Array(projectShortcuts.enumerated()), id: \.element.id) { idx, sc in
                                    finderShortcutRow(sc)
                                    if idx < projectShortcuts.count - 1 {
                                        Divider().padding(.leading, 46)
                                    }
                                }
                            }
                        }
                    }
                }

                CleanSection("Liên kết Cloud & Web (OneDrive, Google Drive, Notion cũ)", count: projectCloudLinks.count) {
                    HStack(spacing: 8) {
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
                                        QuietBadge(text: link.provider.displayName, color: link.provider == .oneDrive ? Color(hex: "#2F66D0") : Color(hex: "#1F8A65"), showDot: false)
                                        Button("Mở") { store.openCloudLink(link) }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        Button {
                                            store.deleteCloudLink(link)
                                        } label: {
                                            Image(systemName: "trash")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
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
            .padding(.vertical, 22)
            .frame(maxWidth: 1320, alignment: .leading)
        }
    }

    // MARK: - 4. Embedded Project Report Studio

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
                        .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(UIStyle.hairline))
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
                            Text("Markdown")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.exportCSVReport(projectId: project.id, extraNote: reportExtraNote)
                        } label: {
                            Text("CSV Excel")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                Spacer()
            }
            .padding(20)
            .frame(width: 280)
            .background(UIStyle.surfaceBg)

            Divider()

            let bundle = store.buildReportBundle(projectId: project.id, extraNote: reportExtraNote)
            PDFPreviewRepresentable(data: ReportGenerator.generatePDF(bundle: bundle))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Helpers

    private func submitQuickTask() {
        let trimmed = quickTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.saveTask(TaskItem(projectId: project.id, title: trimmed, status: .todo, priority: .medium))
        quickTaskTitle = ""
    }

    private func scheduleAutoSaveNotes(_ newValue: String) {
        guard newValue != project.notes else { return }
        notesSaveState = "Đang lưu..."
        notesDebounceTask?.cancel()
        notesDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(750))
            guard !Task.isCancelled else { return }
            var updated = project
            updated.notes = newValue
            try? store.database.saveProject(updated)
            store.reloadAll()
            notesSaveState = "Đã lưu"
        }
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

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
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
                            store.addFinderShortcuts(urls: [url], to: project.id)
                        }
                    }
                }
            }
        }
        return accepted
    }
}
