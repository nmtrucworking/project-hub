import Charts
import ProjectHubCore
import SwiftUI

struct DashboardView: View {
    @Bindable var store: AppStore
    @State private var hoveredProjectId: UUID?
    @State private var hoveredTaskId: UUID?

    private var metricsList: [ProjectMetrics] { store.allProjectMetrics }
    private var totalTasks: Int { store.tasks.count }
    private var doneTasks: Int { store.tasks.filter { $0.status == .done }.count }
    private var overdueCount: Int { store.tasks.filter(\.isOverdue).count }
    private var overallPct: Int {
        totalTasks > 0 ? Int((Double(doneTasks) / Double(totalTasks) * 100).rounded()) : 0
    }

    private var focusTasks: [TaskItem] {
        store.tasks
            .filter { $0.status != .done }
            .sorted { lhs, rhs in
                if lhs.isOverdue != rhs.isOverdue { return lhs.isOverdue }
                if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Chào buổi sáng"
        case 12..<18: return "Chào buổi chiều"
        default: return "Chào buổi tối"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // 1. Calm Editorial Header (zero marketing fluff)
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(UIStyle.fullVietnameseDate())
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(greeting)
                            .font(.system(size: 28, weight: .semibold, design: .default))
                            .tracking(-0.4)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            store.exportPDFReport()
                        } label: {
                            Label("Xuất PDF", systemImage: "doc.text")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.regular)

                        Button {
                            store.isNewProjectSheetPresented = true
                        } label: {
                            Label("Dự án mới", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.regular)
                    }
                }

                // 2. Quiet Executive Metric Strip (replaces bloated rainbow KPI boxes)
                HairlineSurface(cornerRadius: 10) {
                    HStack(spacing: 0) {
                        metricCell(
                            label: "Dự án hoạt động",
                            value: "\(store.projects.filter { $0.status == .active }.count)",
                            meta: "trên \(store.projects.count) dự án"
                        )
                        metricDivider
                        metricCell(
                            label: "Tiến độ chung",
                            value: "\(overallPct)%",
                            meta: "\(doneTasks)/\(totalTasks) việc hoàn thành"
                        )
                        metricDivider
                        metricCell(
                            label: "Quá hạn",
                            value: "\(overdueCount)",
                            meta: overdueCount == 0 ? "Đúng tiến độ" : "Cần ưu tiên xử lý",
                            accent: overdueCount > 0 ? Color(hex: "#D13B3B") : nil
                        )
                        metricDivider
                        metricCell(
                            label: "Phím tắt hệ thống",
                            value: "\(store.shortcuts.count + store.launchers.count)",
                            meta: "\(store.shortcuts.count) Finder · \(store.launchers.count) App"
                        )
                    }
                }

                // 3. Balanced 2-Column Main Workspace
                HStack(alignment: .top, spacing: 26) {
                    // Left: Focus Tasks + Active Projects Matrix
                    VStack(alignment: .leading, spacing: 26) {
                        CleanSection("Ưu tiên & Hạn chót sắp tới", count: focusTasks.count) {
                            Button("Mở Lịch") { store.selectedSection = .calendar }
                                .buttonStyle(.link)
                                .font(.caption)
                        } content: {
                            if focusTasks.isEmpty {
                                HairlineSurface(cornerRadius: 10, padding: 20) {
                                    HStack {
                                        Image(systemName: "checkmark.circle")
                                            .foregroundStyle(Color(hex: "#1F8A65"))
                                        Text("Mọi công việc đều đã hoàn tất.")
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                    }
                                }
                            } else {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        ForEach(Array(focusTasks.prefix(7).enumerated()), id: \.element.id) { idx, task in
                                            focusTaskRow(task)
                                            if idx < min(focusTasks.count, 7) - 1 {
                                                Divider().padding(.leading, 38)
                                            }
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
                                    VStack(spacing: 0) {
                                        ForEach(Array(metricsList.enumerated()), id: \.element.project.id) { idx, m in
                                            projectMatrixRow(m)
                                            if idx < metricsList.count - 1 {
                                                Divider().padding(.leading, 46)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // Right Rail: Quick Launch Apps/Finder + Progress Chart + Activity
                    VStack(alignment: .leading, spacing: 26) {
                        // Direct Launchpad right from Dashboard!
                        if !store.launchers.isEmpty || !store.shortcuts.isEmpty {
                            CleanSection("Truy cập hệ thống nhanh") {
                                VStack(alignment: .leading, spacing: 10) {
                                    if !store.launchers.isEmpty {
                                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                                            ForEach(store.launchers.prefix(6)) { launcher in
                                                Button {
                                                    store.triggerLauncher(launcher)
                                                } label: {
                                                    HStack(spacing: 8) {
                                                        if launcher.kind == .macApp && FileManager.default.fileExists(atPath: launcher.appPath) {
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
                                                    .background(UIStyle.surfaceBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(UIStyle.hairline))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }

                                    if !store.shortcuts.isEmpty {
                                        HairlineSurface(cornerRadius: 10) {
                                            VStack(spacing: 0) {
                                                ForEach(Array(store.shortcuts.prefix(4).enumerated()), id: \.element.id) { idx, sc in
                                                    HStack(spacing: 9) {
                                                        NativeFileIcon(path: sc.path, size: 18)
                                                        VStack(alignment: .leading, spacing: 1) {
                                                            Text(sc.label)
                                                                .font(.system(size: 12.5, weight: .medium))
                                                                .lineLimit(1)
                                                            Text(UIStyle.prettyPath(sc.path))
                                                                .font(.system(size: 10.5))
                                                                .foregroundStyle(.tertiary)
                                                                .lineLimit(1)
                                                                .truncationMode(.middle)
                                                        }
                                                        Spacer()
                                                        Button {
                                                            store.revealShortcut(sc)
                                                        } label: {
                                                            Image(systemName: "folder")
                                                                .font(.caption)
                                                                .foregroundStyle(.secondary)
                                                        }
                                                        .buttonStyle(.plain)
                                                        .help("Hiện trong Finder")
                                                    }
                                                    .padding(.horizontal, 12)
                                                    .padding(.vertical, 8)
                                                    .contentShape(Rectangle())
                                                    .onTapGesture { store.openShortcut(sc) }

                                                    if idx < min(store.shortcuts.count, 4) - 1 {
                                                        Divider().padding(.leading, 38)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Clean Horizontal Chart
                        if !metricsList.isEmpty {
                            CleanSection("Phân bổ tiến độ") {
                                HairlineSurface(cornerRadius: 10, padding: 14) {
                                    Chart(metricsList, id: \.project.id) { item in
                                        BarMark(
                                            x: .value("Tiến độ", item.completionPercentage),
                                            y: .value("Dự án", item.project.code.isEmpty ? item.project.name : item.project.code)
                                        )
                                        .foregroundStyle(Color(hex: item.project.colorHex))
                                        .cornerRadius(4)
                                        .annotation(position: .trailing) {
                                            Text("\(item.completionPercentage)%")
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
                                    .frame(height: max(110, CGFloat(metricsList.count * 34)))
                                }
                            }
                        }

                        // Quiet Recent Activity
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
            .padding(.vertical, 24)
            .frame(maxWidth: 1320, alignment: .leading)
        }
    }

    // MARK: - Subviews

    private var metricDivider: some View {
        Rectangle()
            .fill(UIStyle.hairline)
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

    private func focusTaskRow(_ task: TaskItem) -> some View {
        let isHovered = hoveredTaskId == task.id
        let project = store.project(for: task.projectId)

        return HStack(spacing: 10) {
            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    store.updateTaskStatus(task, to: .done)
                }
            } label: {
                Image(systemName: task.status == .inProgress ? "circle.inset.filled" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(UIStyle.color(for: task.status))
            }
            .buttonStyle(.plain)
            .help("Đánh dấu hoàn thành")

            PriorityIndicator(level: task.priority)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.system(size: 13.5, weight: .medium))
                    .lineLimit(1)
                if let project {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(hex: project.colorHex))
                            .frame(width: 5.5, height: 5.5)
                        Text(project.name)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            if isHovered {
                HStack(spacing: 6) {
                    Button {
                        Task { await store.pushTaskDeadlineToCalendar(task) }
                    } label: {
                        Image(systemName: "calendar.badge.plus")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Đẩy lên lịch")

                    Button("Mở") {
                        store.selectedSection = .project(task.projectId)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .transition(.opacity)
            }

            if let due = task.dueDate {
                Text(UIStyle.compactDate(due))
                    .font(.system(size: 11.5, weight: task.isOverdue ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(task.isOverdue ? Color(hex: "#D13B3B") : .secondary)
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredTaskId = hovering ? task.id : nil
            }
        }
        .onTapGesture {
            store.selectedSection = .project(task.projectId)
        }
    }

    private func projectMatrixRow(_ m: ProjectMetrics) -> some View {
        let isHovered = hoveredProjectId == m.project.id
        let accent = Color(hex: m.project.colorHex)

        return HStack(spacing: 12) {
            CircularProgressRing(progress: m.completionRate, tint: accent, lineWidth: 2.8, size: 22)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(m.project.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .lineLimit(1)
                    if !m.project.code.isEmpty {
                        Text(m.project.code)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 10) {
                    Text("\(m.doneCount)/\(m.totalTasks) việc")
                    Text("·")
                    Text("\(m.shortcutCount) Finder")
                    Text("·")
                    Text("\(m.launcherCount) App")
                    if let due = m.project.dueDate {
                        Text("· Hạn \(UIStyle.compactDate(due))")
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }

            Spacer()

            if isHovered {
                Button {
                    store.launchWorkspace(for: m.project.id)
                } label: {
                    Label("Mở bộ công cụ", systemImage: "bolt.fill")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .transition(.opacity)
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(m.completionPercentage)%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                    LinearSlimProgress(progress: m.completionRate, tint: accent, height: 4)
                        .frame(width: 72)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredProjectId = hovering ? m.project.id : nil
            }
        }
        .onTapGesture {
            store.selectedSection = .project(m.project.id)
        }
    }
}
