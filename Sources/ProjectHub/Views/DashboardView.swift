import Charts
import ProjectHubCore
import SwiftUI

struct DashboardView: View {
    @Bindable var store: AppStore

    /// Keeps recently completed focus tasks visible in place with strikethrough + toggle-back.
    @State private var sessionCompletedIds: Set<UUID> = []
    @Environment(\.appTheme) private var theme
    @State private var editingTask: TaskItem?

    private var metricsList: [ProjectMetrics] { store.allProjectMetrics }
    private var totalTasks: Int { store.tasks.count }
    private var doneTasks: Int { store.completedTasksCount }
    private var overdueCount: Int { store.overdueTasksCount }
    private var overallPct: Int {
        totalTasks > 0 ? Int((Double(doneTasks) / Double(totalTasks) * 100).rounded()) : 0
    }

    private func computeFocusTasks(today: Date) -> [TaskItem] {
        store.tasks
            .filter { $0.status != .done || sessionCompletedIds.contains($0.id) }
            .sorted { lhs, rhs in
                let lo = lhs.isOverdue(relativeTo: today)
                let ro = rhs.isOverdue(relativeTo: today)
                if lo != ro { return lo }
                if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    private var greeting: String {
        store.userProfile.formattedGreeting()
    }

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let focusTasks = computeFocusTasks(today: today)
        let activeSessionDoneCount = sessionCompletedIds.filter { store.task(for: $0)?.status == .done }.count
        let chartEntries = metricsList.map {
            DashboardProgressDatum(
                id: $0.project.id,
                label: $0.project.code.isEmpty ? $0.project.name : $0.project.code,
                percentage: $0.completionPercentage,
                colorHex: $0.project.colorHex
            )
        }

        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Quiet Executive Metric Strip
                HairlineSurface(cornerRadius: 10) {
                    HStack(spacing: 0) {
                        metricCell(
                            label: "Dự án hoạt động",
                            value: "\(store.activeProjectsCount)",
                            meta: "trên \(store.projects.count) dự án",
                            accent: theme.vibrancy == .subtle ? nil : theme.accent
                        )
                        metricDivider
                        metricCell(
                            label: "Tiến độ chung",
                            value: "\(overallPct)%",
                            meta: "\(doneTasks)/\(totalTasks) việc hoàn thành",
                            accent: overallPct >= 80 ? UIStyle.success : nil
                        )
                        metricDivider
                        metricCell(
                            label: "Quá hạn",
                            value: "\(overdueCount)",
                            meta: overdueCount == 0 ? "Đúng tiến độ" : "Cần ưu tiên xử lý",
                            accent: overdueCount > 0 ? UIStyle.danger : nil
                        )
                        metricDivider
                        metricCell(
                            label: "Phím tắt hệ thống",
                            value: "\(store.shortcuts.count + store.launchers.count)",
                            meta: "\(store.shortcuts.count) Finder · \(store.launchers.count) App"
                        )
                    }
                }

                // Balanced 2-Column Workspace
                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 26) {
                        CleanSection("Ưu tiên & Hạn chót sắp tới", count: store.openTasksCount) {
                            HStack(spacing: 10) {
                                if activeSessionDoneCount > 0 {
                                    Button("Ẩn vừa xong (\(activeSessionDoneCount))") {
                                        withAnimation(AppleMotion.snappy) {
                                            sessionCompletedIds.removeAll()
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(UIStyle.success)
                                }
                                Button("Tất cả việc →") { store.selectedSection = .allTasks }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(theme.accent)
                                Button("Mở Lịch") { store.selectedSection = .calendar }
                                    .buttonStyle(.plain)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } content: {
                            HairlineSurface(cornerRadius: 10) {
                                LazyVStack(spacing: 0) {
                                    if !store.projects.isEmpty {
                                        SmartQuickTaskInput(
                                            store: store,
                                            fixedProjectId: nil,
                                            defaultDuePreset: 1,
                                            placeholder: "Thêm nhanh việc mới, Enter để tạo (@mai !cao #tag)..."
                                        )
                                    }

                                    if focusTasks.isEmpty {
                                        if !store.projects.isEmpty { Divider() }
                                        HStack {
                                            Image(systemName: "checkmark.circle")
                                                .foregroundStyle(UIStyle.success)
                                            Text("Mọi công việc đều đã hoàn tất.")
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                        }
                                        .padding(18)
                                    } else {
                                        let visible = Array(focusTasks.prefix(8))
                                        ForEach(Array(visible.enumerated()), id: \.element.id) { idx, task in
                                            let subs = store.subtasks(for: task.id)
                                            let isTimed = store.activeTimer?.taskId == task.id
                                            if !store.projects.isEmpty || idx > 0 {
                                                Divider().padding(.leading, 38)
                                            }
                                            DashboardFocusTaskRow(
                                                task: task,
                                                project: store.project(for: task.projectId),
                                                isOverdue: task.isOverdue(relativeTo: today),
                                                isJustCompleted: sessionCompletedIds.contains(task.id) && task.status == .done,
                                                subtasksCompleted: subs.filter(\.isCompleted).count,
                                                subtasksTotal: subs.count,
                                                isTimerActive: isTimed,
                                                onToggleComplete: {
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
                                                onPushCalendar: {
                                                    Task { await store.pushTaskDeadlineToCalendar(task) }
                                                },
                                                onEditTask: { editingTask = task },
                                                onOpenProject: {
                                                    store.selectedSection = .project(task.projectId)
                                                }
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        CleanSection("Danh mục Dự án", count: metricsList.count) {
                            HairlineSurface(cornerRadius: 10) {
                                if metricsList.isEmpty {
                                    VStack(spacing: 8) {
                                        Text("Chưa có dự án nào")
                                            .font(.subheadline.weight(.medium))
                                        Button("Tạo dự án đầu tiên") { store.isNewProjectSheetPresented = true }
                                            .buttonStyle(.borderedProminent)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(28)
                                } else {
                                    LazyVStack(spacing: 0) {
                                        ForEach(Array(metricsList.enumerated()), id: \.element.project.id) { idx, m in
                                            DashboardProjectRow(
                                                metrics: m,
                                                onOpen: { store.selectedSection = .project(m.project.id) },
                                                onLaunchWorkspace: { store.launchWorkspace(for: m.project.id) }
                                            )
                                            if idx < metricsList.count - 1 {
                                                Divider().padding(.leading, 52)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right Rail
                    VStack(alignment: .leading, spacing: 26) {
                        if !store.launchers.isEmpty || !store.shortcuts.isEmpty {
                            CleanSection("Truy cập hệ thống nhanh") {
                                VStack(alignment: .leading, spacing: 10) {
                                    if !store.launchers.isEmpty {
                                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                                            ForEach(store.launchers.prefix(6)) { launcher in
                                                DashboardLauncherPill(launcher: launcher) {
                                                    store.triggerLauncher(launcher)
                                                }
                                            }
                                        }
                                    }

                                    if !store.shortcuts.isEmpty {
                                        HairlineSurface(cornerRadius: 10) {
                                            VStack(spacing: 0) {
                                                let visible = Array(store.shortcuts.prefix(4))
                                                ForEach(Array(visible.enumerated()), id: \.element.id) { idx, sc in
                                                    DashboardShortcutRow(
                                                        shortcut: sc,
                                                        cached: store.systemCache.info(for: sc),
                                                        onOpen: { store.openShortcut(sc) },
                                                        onReveal: { store.revealShortcut(sc) }
                                                    )
                                                    if idx < visible.count - 1 {
                                                        Divider().padding(.leading, 38)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if !chartEntries.isEmpty {
                            CleanSection("Phân bổ tiến độ") {
                                DashboardProgressChartCard(entries: chartEntries)
                                    .equatable()
                            }
                        }

                        CleanSection("Gần đây") {
                            if store.activityLogs.isEmpty {
                                Text("Chưa có lịch sử hoạt động.")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            } else {
                                VStack(alignment: .leading, spacing: 9) {
                                    ForEach(store.activityLogs.prefix(6)) { log in
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            Text(UIStyle.dateTime(log.createdAt))
                                                .font(.system(size: 10.5).monospacedDigit())
                                                .foregroundStyle(.tertiary)
                                                .frame(width: 78, alignment: .leading)
                                            Text(log.detail)
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: 340)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: 1320, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 14) {
                    if store.userProfile.showAvatarInDashboard {
                        Button {
                            store.selectedSection = .profile
                        } label: {
                            UserAvatarView(
                                profile: store.userProfile,
                                cachedImage: store.avatarNSImage,
                                size: 42,
                                showStatusBadge: true
                            )
                        }
                        .buttonStyle(.plain)
                        .help("Mở Hồ sơ & Cá nhân hóa (⌘,)")
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 8) {
                            Text(UIStyle.fullVietnameseDate())
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.secondary)

                            if store.userProfile.showDailyFocusMotto, let status = store.userProfile.formattedStatus {
                                Button {
                                    store.selectedSection = .profile
                                } label: {
                                    Text(status)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 1.5)
                                        .background(store.accentColor.opacity(0.11), in: Capsule())
                                        .overlay(Capsule().stroke(store.accentColor.opacity(0.22), lineWidth: 0.6))
                                }
                                .buttonStyle(.plain)
                                .help("Đổi trạng thái cá nhân")
                            }
                        }

                        Text(greeting)
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)

                        if store.userProfile.showDailyFocusMotto {
                            let motto = store.userProfile.bioOrMotto.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !motto.isEmpty {
                                Text(motto)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            store.exportPDFReport()
                        } label: {
                            Label("Xuất PDF", systemImage: "doc.text")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            store.isNewProjectSheetPresented = true
                        } label: {
                            Label("Dự án mới", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                Divider()
            }
            .background(ThemedHeaderBackground())
        }
        .sheet(item: $editingTask) { task in
            TaskEditorSheet(store: store, projectId: task.projectId, task: task)
        }
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(theme.hairline)
            .frame(width: 1, height: 34)
    }

    private func metricCell(label: String, value: String, meta: String, accent: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .foregroundStyle(accent ?? .primary)
                    .contentTransition(.numericText())
                Text(meta)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Equatable Swift Chart Card (Prevents Redundant Chart Re-Layouts)

private struct DashboardProgressDatum: Identifiable, Equatable {
    let id: UUID
    let label: String
    let percentage: Int
    let colorHex: String
}

private struct DashboardProgressChartCard: View, Equatable {
    let entries: [DashboardProgressDatum]

    var body: some View {
        HairlineSurface(cornerRadius: 10, padding: 14) {
            Chart(entries) { item in
                BarMark(
                    x: .value("Tiến độ", item.percentage),
                    y: .value("Dự án", item.label)
                )
                .foregroundStyle(Color(hex: item.colorHex))
                .cornerRadius(4)
                .annotation(position: .trailing) {
                    Text("\(item.percentage)%")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .chartXScale(domain: 0...110)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks { _ in
                    AxisValueLabel()
                        .font(.system(size: 11, design: .monospaced))
                }
            }
            .frame(height: max(110, CGFloat(entries.count * 34)))
        }
    }
}

// MARK: - Isolated Leaf Rows (Zero Parent Re-Render & Zero Hover Animation Pileup)

private struct DashboardFocusTaskRow: View {
    let task: TaskItem
    let project: Project?
    let isOverdue: Bool
    let isJustCompleted: Bool
    let subtasksCompleted: Int
    let subtasksTotal: Int
    let isTimerActive: Bool
    let onToggleComplete: () -> Void
    let onChangePriority: (PriorityLevel) -> Void
    let onChangeDueDate: (Date?) -> Void
    let onToggleTimer: () -> Void
    let onPushCalendar: () -> Void
    let onEditTask: () -> Void
    let onOpenProject: () -> Void

    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleComplete) {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                    .font(.system(size: 15))
                    .foregroundStyle(theme.color(for: task.status))
            }
            .buttonStyle(.plain)
            .help(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành")

            InlinePriorityMenu(level: task.priority, onSelect: onChangePriority)

            VStack(alignment: .leading, spacing: 2) {
                Button(action: onEditTask) {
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

                        SubtaskProgressPill(completed: subtasksCompleted, total: subtasksTotal)
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if let project {
                    Button(action: onOpenProject) {
                        HStack(spacing: 5) {
                            ProjectLogoView(project: project, size: 14, cornerRadius: 3.5)
                            Text(project.name)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Đi tới dự án \(project.name)")
                }
            }

            Spacer(minLength: 8)

            // Due date stays ALWAYS visible & 1-click editable (never hidden behind hover actions!)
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
        .padding(.vertical, 9.5)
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
            Button(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành", action: onToggleComplete)
            Button(isTimerActive ? "Dừng & lưu giờ" : "Bắt đầu bấm giờ", action: onToggleTimer)
            Button("Chỉnh sửa chi tiết...", action: onEditTask)
            Button("Đi tới dự án", action: onOpenProject)
            Divider()
            Button("Đẩy hạn chót lên lịch", action: onPushCalendar)
        }
    }
}

private struct DashboardProjectRow: View {
    let metrics: ProjectMetrics
    let onOpen: () -> Void
    let onLaunchWorkspace: () -> Void

    @State private var isHovered = false

    var body: some View {
        let accent = Color(hex: metrics.project.colorHex)
        HStack(spacing: 12) {
            ProjectLogoView(project: metrics.project, size: 28, cornerRadius: 7)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(metrics.project.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    if !metrics.project.code.isEmpty {
                        Text(metrics.project.code)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 8) {
                    Text("\(metrics.doneCount)/\(metrics.totalTasks) việc")
                    Text("·")
                    Text("\(metrics.shortcutCount) Finder")
                    Text("·")
                    Text("\(metrics.launcherCount) App")
                    if let due = metrics.project.dueDate {
                        Text("· Hạn \(UIStyle.compactDate(due))")
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            ZStack(alignment: .trailing) {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(metrics.completionPercentage)%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                    LinearSlimProgress(progress: metrics.completionRate, tint: accent, height: 4)
                        .frame(width: 72)
                }
                .opacity(isHovered ? 0 : 1)

                Button(action: onLaunchWorkspace) {
                    Label("Mở bộ công cụ", systemImage: "bolt.fill")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .opacity(isHovered ? 1 : 0)
                .allowsHitTesting(isHovered)
            }
            .frame(width: 126, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(perform: onOpen)
    }
}

private struct DashboardLauncherPill: View {
    let launcher: AppLauncher
    let onLaunch: () -> Void
    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        Button(action: onLaunch) {
            HStack(spacing: 8) {
                if launcher.kind == .macApp {
                    NativeFileIcon(path: launcher.appPath, size: 20)
                } else {
                    Image(systemName: launcher.kind == .webURL ? "globe" : "terminal")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Text(launcher.label)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isHovered ? theme.elevatedBg : theme.surfaceBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isHovered ? theme.strongHairline : theme.hairline, lineWidth: 0.75))
        }
        .buttonStyle(TactileTileButtonStyle())
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

private struct DashboardShortcutRow: View {
    let shortcut: FinderShortcut
    let cached: CachedShortcutInfo
    let onOpen: () -> Void
    let onReveal: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            NativeFileIcon(path: cached.resolvedPath, size: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(shortcut.label)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(UIStyle.prettyPath(cached.resolvedPath))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(action: onReveal) {
                Image(systemName: "folder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .opacity(isHovered ? 1 : 0.45)
            .help("Hiện trong Finder")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(perform: onOpen)
    }
}
