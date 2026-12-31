import ProjectHubCore
import SwiftUI

enum GlobalTaskFilter: String, CaseIterable, Identifiable {
    case open = "Đang mở"
    case overdue = "Quá hạn"
    case upcoming7d = "Hôm nay & 7 ngày"
    case highPriority = "Ưu tiên cao"
    case completed = "Hoàn thành"

    var id: String { rawValue }
}

enum GlobalTaskSort: String, CaseIterable, Identifiable {
    case dueDate = "Hạn chót"
    case priority = "Ưu tiên"
    case project = "Dự án"
    case hours = "Giờ dự kiến"

    var id: String { rawValue }
}

struct AllTasksView: View {
    @Bindable var store: AppStore

    @State private var scopeFilter: GlobalTaskFilter = .open
    @State private var selectedProjectId: UUID? = nil
    @State private var sortMode: GlobalTaskSort = .dueDate
    @State private var searchQuery = ""
    @State private var editingTask: TaskItem?

    /// Keeps freshly ticked tasks visible in place with strikethrough + undo so checking a task never abruptly vanishes.
    @State private var sessionCompletedIds: Set<UUID> = []
    @State private var isCompletedDrawerExpanded = false
    @Environment(\.appTheme) private var theme

    private var startOfToday: Date {
        Calendar.current.startOfDay(for: Date())
    }

    private func computeScopeCounts(today: Date) -> (open: Int, overdue: Int, upcoming7d: Int, highPriority: Int, completed: Int) {
        let weekLimit = Calendar.current.date(byAdding: .day, value: 7, to: today) ?? today
        var open = 0
        var overdue = 0
        var upcoming = 0
        var high = 0
        var done = 0
        for t in store.tasks {
            if t.status == .done {
                done += 1
            } else {
                open += 1
                if t.isOverdue(relativeTo: today) { overdue += 1 }
                if let d = t.dueDate, d <= weekLimit { upcoming += 1 }
                if t.priority == .urgent || t.priority == .high { high += 1 }
            }
        }
        return (open, overdue, upcoming, high, done)
    }

    private func computeFilteredTasks(today: Date) -> [TaskItem] {
        let weekLimit = Calendar.current.date(byAdding: .day, value: 7, to: today) ?? today
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let base = store.tasks.filter { task in
            if let pid = selectedProjectId, task.projectId != pid { return false }

            let keepInPlace = sessionCompletedIds.contains(task.id)

            switch scopeFilter {
            case .open:
                if task.status == .done && !keepInPlace { return false }
            case .overdue:
                if !task.isOverdue(relativeTo: today) && !keepInPlace { return false }
            case .upcoming7d:
                if !keepInPlace {
                    guard task.status != .done, let d = task.dueDate, d <= weekLimit else { return false }
                }
            case .highPriority:
                if !keepInPlace {
                    guard task.status != .done, (task.priority == .urgent || task.priority == .high) else { return false }
                }
            case .completed:
                if task.status != .done { return false }
            }

            if !q.isEmpty {
                let projectName = store.project(for: task.projectId)?.name.lowercased() ?? ""
                let match = task.title.lowercased().contains(q)
                    || task.tags.lowercased().contains(q)
                    || task.details.lowercased().contains(q)
                    || projectName.contains(q)
                if !match { return false }
            }
            return true
        }

        return base.sorted { lhs, rhs in
            switch sortMode {
            case .dueDate:
                let lo = lhs.isOverdue(relativeTo: today)
                let ro = rhs.isOverdue(relativeTo: today)
                if lo != ro { return lo }
                let d1 = lhs.dueDate ?? .distantFuture
                let d2 = rhs.dueDate ?? .distantFuture
                if d1 != d2 { return d1 < d2 }
                return lhs.priority.sortRank > rhs.priority.sortRank
            case .priority:
                if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            case .project:
                let n1 = store.project(for: lhs.projectId)?.name ?? ""
                let n2 = store.project(for: rhs.projectId)?.name ?? ""
                if n1 != n2 { return n1.localizedCaseInsensitiveCompare(n2) == .orderedAscending }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            case .hours:
                if lhs.estimatedHours != rhs.estimatedHours { return lhs.estimatedHours > rhs.estimatedHours }
                return lhs.priority.sortRank > rhs.priority.sortRank
            }
        }
    }

    private func computeCompletedDrawerTasks() -> [TaskItem] {
        guard scopeFilter == .open else { return [] }
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return store.tasks.filter { task in
            guard task.status == .done, !sessionCompletedIds.contains(task.id) else { return false }
            if let pid = selectedProjectId, task.projectId != pid { return false }
            if !q.isEmpty {
                let projectName = store.project(for: task.projectId)?.name.lowercased() ?? ""
                return task.title.lowercased().contains(q)
                    || task.tags.lowercased().contains(q)
                    || task.details.lowercased().contains(q)
                    || projectName.contains(q)
            }
            return true
        }
        .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        let today = startOfToday
        let counts = computeScopeCounts(today: today)
        let tasks = computeFilteredTasks(today: today)
        let completedDrawerTasks = computeCompletedDrawerTasks()
        let activeSessionDoneCount = sessionCompletedIds.filter { store.task(for: $0)?.status == .done }.count

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    ForEach(GlobalTaskFilter.allCases) { f in
                        filterPill(f, counts: counts)
                    }
                    Spacer()
                }

                // Isolated quick-add bar with shorthand (@mai !cao #tag ~2h) + 1-click pills!
                if !store.projects.isEmpty {
                    SmartQuickTaskInput(
                        store: store,
                        fixedProjectId: nil,
                        defaultDuePreset: 1,
                        placeholder: "Ghi nhanh việc mới vào bất kỳ dự án nào, Enter để tạo (@mai !cao #tag ~2h)...",
                        surfaceWrapped: true
                    )
                }

                // Search, Project Filter & Sort Strip
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        TextField("Tìm theo tên công việc, thẻ, mô tả hoặc tên dự án...", text: $searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                        if !searchQuery.isEmpty {
                            Button { searchQuery = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(theme.surfaceBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(theme.hairline))
                    .frame(maxWidth: 360)

                    Picker("Lọc dự án", selection: $selectedProjectId) {
                        Text("Tất cả dự án").tag(UUID?.none)
                        ForEach(store.projects) { p in
                            Text(p.name).tag(UUID?.some(p.id))
                        }
                    }
                    .labelsHidden()
                    .frame(width: 185)

                    Picker("Sắp xếp", selection: $sortMode) {
                        ForEach(GlobalTaskSort.allCases) { s in
                            Text("Xếp: \(s.rawValue)").tag(s)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)

                    Spacer()

                    if activeSessionDoneCount > 0 && scopeFilter != .completed {
                        Button {
                            withAnimation(AppleMotion.snappy) {
                                sessionCompletedIds.removeAll()
                            }
                        } label: {
                            Label("Ẩn việc vừa xong (\(activeSessionDoneCount))", systemImage: "eye.slash")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Text("\(tasks.count) đầu việc")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                // Task List
                if tasks.isEmpty {
                    HairlineSurface(cornerRadius: 10, padding: 36) {
                        VStack(spacing: 8) {
                            Image(systemName: scopeFilter == .overdue ? "checkmark.seal" : "tray")
                                .font(.title2)
                                .foregroundStyle(scopeFilter == .overdue ? UIStyle.success : .secondary)
                            Text(scopeFilter == .overdue ? "Không có công việc quá hạn nào!" : "Không tìm thấy công việc phù hợp.")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    HairlineSurface(cornerRadius: 10) {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(tasks.enumerated()), id: \.element.id) { idx, task in
                                taskRow(task: task, today: today, isJustCompleted: sessionCompletedIds.contains(task.id) && task.status == .done)
                                if idx < tasks.count - 1 {
                                    Divider().padding(.leading, 42)
                                }
                            }
                        }
                    }
                }

                // Collapsible Completed Tasks Drawer under "Đang mở" so completed work is always 1 click away
                if scopeFilter == .open && !completedDrawerTasks.isEmpty {
                    HairlineSurface(cornerRadius: 10) {
                        VStack(spacing: 0) {
                            Button {
                                withAnimation(AppleMotion.snappy) {
                                    isCompletedDrawerExpanded.toggle()
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: isCompletedDrawerExpanded ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 14)
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(UIStyle.success)
                                    Text("Đã hoàn thành")
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text("\(completedDrawerTasks.count)")
                                        .font(.caption2.monospacedDigit().weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(UIStyle.subtleFill, in: Capsule())
                                    Spacer()
                                    Text(isCompletedDrawerExpanded ? "Thu gọn" : "Hiển thị")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isCompletedDrawerExpanded {
                                Divider()
                                LazyVStack(spacing: 0) {
                                    ForEach(Array(completedDrawerTasks.enumerated()), id: \.element.id) { idx, task in
                                        taskRow(task: task, today: today, isJustCompleted: false)
                                        if idx < completedDrawerTasks.count - 1 {
                                            Divider().padding(.leading, 42)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: 1320, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(UIStyle.fullVietnameseDate())
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("Việc của tôi")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        if counts.overdue > 0 {
                            QuietBadge(text: "\(counts.overdue) quá hạn", color: UIStyle.danger)
                        }
                        Button {
                            store.isQuickTaskSheetPresented = true
                        } label: {
                            Label("Việc mới", systemImage: "plus")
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
        .onChange(of: scopeFilter) { _, _ in
            sessionCompletedIds.removeAll()
        }
        .sheet(item: $editingTask) { task in
            TaskEditorSheet(store: store, projectId: task.projectId, task: task)
        }
    }

    private func taskRow(task: TaskItem, today: Date, isJustCompleted: Bool) -> some View {
        let subs = store.subtasks(for: task.id)
        let isTimed = store.activeTimer?.taskId == task.id
        return AllTasksRowView(
            task: task,
            project: store.project(for: task.projectId),
            isOverdue: task.isOverdue(relativeTo: today),
            isJustCompleted: isJustCompleted,
            subtasksCompleted: subs.filter(\.isCompleted).count,
            subtasksTotal: subs.count,
            isTimerActive: isTimed,
            onToggleDone: {
                let nextStatus = store.toggleTaskCompletion(task)
                if nextStatus == .done {
                    sessionCompletedIds.insert(task.id)
                } else {
                    sessionCompletedIds.remove(task.id)
                }
            },
            onChangeStatus: { newStatus in
                if newStatus == .done && task.status != .done {
                    sessionCompletedIds.insert(task.id)
                } else if newStatus != .done {
                    sessionCompletedIds.remove(task.id)
                }
                store.updateTaskStatus(task, to: newStatus)
            },
            onChangePriority: { store.updateTaskPriority(task, to: $0) },
            onChangeDueDate: { store.updateTaskDueDate(task, to: $0) },
            onToggleTimer: {
                if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
            },
            onPushCalendar: { target in
                Task { await store.pushTaskDeadlineToCalendar(task, target: target) }
            },
            onOpenProject: {
                store.selectedSection = .project(task.projectId)
            },
            onEdit: { editingTask = task },
            onDelete: {
                sessionCompletedIds.remove(task.id)
                store.deleteTask(task)
            }
        )
    }

    private func countForFilter(_ f: GlobalTaskFilter, counts: (open: Int, overdue: Int, upcoming7d: Int, highPriority: Int, completed: Int)) -> Int {
        switch f {
        case .open: return counts.open
        case .overdue: return counts.overdue
        case .upcoming7d: return counts.upcoming7d
        case .highPriority: return counts.highPriority
        case .completed: return counts.completed
        }
    }

    private func filterPill(_ f: GlobalTaskFilter, counts: (open: Int, overdue: Int, upcoming7d: Int, highPriority: Int, completed: Int)) -> some View {
        let active = scopeFilter == f
        let count = countForFilter(f, counts: counts)
        let isUrgentBadge = f == .overdue && count > 0

        return Button {
            withAnimation(AppleMotion.snappy) { scopeFilter = f }
        } label: {
            HStack(spacing: 6) {
                Text(f.rawValue)
                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isUrgentBadge ? UIStyle.danger : .secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(
                        (isUrgentBadge ? UIStyle.danger : Color.primary).opacity(0.08),
                        in: Capsule()
                    )
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(active ? theme.accent.opacity(0.14) : theme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(active ? theme.accent.opacity(0.45) : theme.hairline, lineWidth: 0.75))
            .foregroundStyle(active ? theme.accent : .secondary)
        }
        .buttonStyle(.plain)
    }
}

private struct AllTasksRowView: View {
    let task: TaskItem
    let project: Project?
    let isOverdue: Bool
    let isJustCompleted: Bool
    let subtasksCompleted: Int
    let subtasksTotal: Int
    let isTimerActive: Bool
    let onToggleDone: () -> Void
    let onChangeStatus: (TaskStatus) -> Void
    let onChangePriority: (PriorityLevel) -> Void
    let onChangeDueDate: (Date?) -> Void
    let onToggleTimer: () -> Void
    let onPushCalendar: (CalendarSource) -> Void
    let onOpenProject: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleDone) {
                Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                    .font(.system(size: 16))
                    .foregroundStyle(theme.color(for: task.status))
            }
            .buttonStyle(.plain)
            .help(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành")

            InlinePriorityMenu(level: task.priority, onSelect: onChangePriority)

            VStack(alignment: .leading, spacing: 2.5) {
                Button(action: onEdit) {
                    HStack(spacing: 7) {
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

                        ForEach(task.tagList.prefix(2), id: \.self) { tag in
                            TagPill(text: tag, fontSize: 10)
                        }
                        Spacer(minLength: 4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                HStack(spacing: 7) {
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
                    }
                    if !task.details.isEmpty {
                        Text("· \(task.details)")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 8)

            StyledMenu(alignment: .trailing, entries: {
                TaskStatus.allCases.map { st in
                    .item(
                        title: st.displayName,
                        systemImage: st.systemImage,
                        isSelected: st == task.status
                    ) {
                        onChangeStatus(st)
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

            Button(action: onToggleTimer) {
                Image(systemName: isTimerActive ? "stop.circle.fill" : "play.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isTimerActive ? UIStyle.danger : .secondary)
            }
            .buttonStyle(.plain)
            .opacity(isTimerActive || isHovered ? 1 : 0.45)
            .help(isTimerActive ? "Dừng & lưu giờ" : "Bắt đầu bấm giờ")

            InlineDueDateButton(
                dueDate: task.dueDate,
                isOverdue: isOverdue,
                showEmptyPlaceholder: isHovered,
                onChange: onChangeDueDate
            )

            Text(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 58, alignment: .trailing)

            StyledMenu(alignment: .trailing, entries: {
                [
                    .item(title: "Google Calendar", systemImage: "calendar") { onPushCalendar(.googleCalendar) },
                    .item(title: "Apple Calendar (macOS)", systemImage: "calendar") { onPushCalendar(.appleCalendar) },
                    .item(title: "Lịch nội bộ ProjectHub", systemImage: "calendar.badge.plus") { onPushCalendar(.local) }
                ]
            }) {
                Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                    .font(.system(size: 12.5))
                    .foregroundStyle(task.calendarEventId != nil ? UIStyle.success : .secondary)
                    .frame(width: 22, height: 22)
            }
            .fixedSize()
            .opacity(isHovered || task.calendarEventId != nil ? 1 : 0.35)
            .help("Đẩy hạn chót lên lịch")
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
            Button(task.status == .done ? "Đánh dấu chưa xong" : "Đánh dấu hoàn thành", action: onToggleDone)
            Button(isTimerActive ? "Dừng & lưu bấm giờ" : "Bắt đầu bấm giờ", action: onToggleTimer)
            Button("Chỉnh sửa chi tiết...", action: onEdit)
            Button("Đi tới dự án", action: onOpenProject)
            Divider()
            Menu("Đẩy lên lịch") {
                Button("Google Calendar") { onPushCalendar(.googleCalendar) }
                Button("Apple Calendar (macOS)") { onPushCalendar(.appleCalendar) }
                Button("Lịch nội bộ") { onPushCalendar(.local) }
            }
            Divider()
            Button("Xóa công việc", role: .destructive, action: onDelete)
        }
    }
}
