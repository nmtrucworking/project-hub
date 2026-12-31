import AppKit
import ProjectHubCore
import SwiftUI

struct MenuBarHubView: View {
    @Bindable var store: AppStore
    @State private var quickTitle = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var sessionCompletedIds: Set<UUID> = []
    @Environment(\.appTheme) private var theme

    private var urgentTasks: [TaskItem] {
        let today = Calendar.current.startOfDay(for: Date())
        return store.tasks
            .filter { $0.status != .done || sessionCompletedIds.contains($0.id) }
            .sorted { lhs, rhs in
                let lo = lhs.isOverdue(relativeTo: today)
                let ro = rhs.isOverdue(relativeTo: today)
                if lo != ro { return lo }
                if lhs.priority.sortRank != rhs.priority.sortRank { return lhs.priority.sortRank > rhs.priority.sortRank }
                return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
            }
    }

    private var activeProjects: [Project] {
        store.projects.filter { $0.status == .active || $0.status == .planning }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                Button {
                    store.selectedSection = .profile
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    if let win = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                } label: {
                    HStack(spacing: 8) {
                        UserAvatarView(
                            profile: store.userProfile,
                            cachedImage: store.avatarNSImage,
                            size: 26,
                            showStatusBadge: true
                        )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(store.userProfile.effectiveWorkspaceName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(store.userProfile.formattedStatus ?? store.userProfile.effectiveDisplayName)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help("Mở Hồ sơ & Cá nhân hóa")

                Spacer()
                Button {
                    store.backupToLocalOneDrive()
                } label: {
                    Image(systemName: "externaldrive.badge.icloud")
                        .font(.system(size: 12))
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Sao lưu nhanh SQLite")

                Button("Mở cửa sổ") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    if let win = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                        win.makeKeyAndOrderFront(nil)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }

            // Update Available Strip if detected
            if let update = store.availableUpdate {
                let color = update.source == .localBundle ? UIStyle.success : theme.accent
                HStack(spacing: 8) {
                    Image(systemName: update.source == .localBundle ? "arrow.triangle.2.circlepath.circle.fill" : "sparkles")
                        .font(.system(size: 13))
                        .foregroundStyle(color)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(update.source == .localBundle ? "Có bản build mới (v\(update.latestVersion))" : "ProjectHub v\(update.latestVersion) mới")
                            .font(.system(size: 11.5, weight: .semibold))
                            .lineLimit(1)
                        Text(update.source == .localBundle ? "Khởi động lại để áp dụng" : "Có trên GitHub Releases")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    if update.source == .localBundle {
                        Button("Khởi động lại") {
                            store.relaunchToApplyUpdate()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(color)
                        .controlSize(.mini)
                    } else {
                        Button("Xem") {
                            store.isUpdateSheetPresented = true
                            NSApplication.shared.activate(ignoringOtherApps: true)
                            if let win = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                                win.makeKeyAndOrderFront(nil)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(color)
                        .controlSize(.mini)
                    }
                }
                .padding(9)
                .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(color.opacity(0.24), lineWidth: 0.75))
            }

            // Live Timer Strip if active
            if let timer = store.activeTimer, let task = store.task(for: timer.taskId) {
                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(timer.isPaused ? Color(hex: "#C97A18") : Color(hex: "#D13B3B"))
                            .frame(width: 7, height: 7)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(task.title)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Text(timer.formattedElapsed(at: context.date))
                                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            store.togglePauseTimer()
                        } label: {
                            Image(systemName: timer.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)

                        Button {
                            store.stopAndLogTimer()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(hex: "#D13B3B"))
                        .controlSize(.mini)
                        .help("Dừng & lưu giờ")
                    }
                    .padding(10)
                    .background(Color(hex: "#D13B3B").opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: "#D13B3B").opacity(0.22), lineWidth: 0.75))
                }
            }

            // Quick Capture
            if !store.projects.isEmpty {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        TextField("Ghi nhanh công việc (Enter)...", text: $quickTitle)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .onSubmit { submitQuickCapture() }
                        Button {
                            submitQuickCapture()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(quickTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    HStack {
                        Text("Dự án:")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Picker("Dự án", selection: $selectedProjectId) {
                            ForEach(store.projects) { p in
                                Text(p.name).tag(UUID?.some(p.id))
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)
                    }
                }
            }

            Divider()

            // Top Focus Tasks
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("VIỆC CẦN ƯU TIÊN")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(urgentTasks.count) đang mở")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }

                if urgentTasks.isEmpty {
                    Text("Mọi đầu việc đều đã hoàn tất.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(urgentTasks.prefix(5)) { task in
                        let isTimed = store.activeTimer?.taskId == task.id
                        HStack(spacing: 8) {
                            Button {
                                let next = store.toggleTaskCompletion(task)
                                if next == .done {
                                    sessionCompletedIds.insert(task.id)
                                } else {
                                    sessionCompletedIds.remove(task.id)
                                }
                            } label: {
                                Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(theme.color(for: task.status))
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(task.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .strikethrough(task.status == .done)
                                    .foregroundStyle(task.status == .done ? .secondary : .primary)
                                    .lineLimit(1)
                                HStack(spacing: 4) {
                                    Text(store.project(for: task.projectId)?.name ?? "")
                                    if let d = task.dueDate {
                                        Text("· \(UIStyle.compactDate(d))")
                                            .foregroundStyle(task.isOverdue ? UIStyle.danger : .secondary)
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 4)

                            Button {
                                if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                            } label: {
                                Image(systemName: isTimed ? "stop.circle.fill" : "play.circle")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(isTimed ? UIStyle.danger : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help(isTimed ? "Dừng bấm giờ" : "Bấm giờ việc này")
                        }
                        .padding(.vertical, 2)
                        .opacity(task.status == .done ? 0.68 : 1.0)
                    }
                }
            }

            if !activeProjects.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("MỞ NHANH BỘ CÔNG CỤ DỰ ÁN")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)

                    ForEach(activeProjects.prefix(4)) { project in
                        HStack(spacing: 8) {
                            ProjectLogoView(project: project, size: 17, cornerRadius: 4.5)
                            Text(project.name)
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                store.launchWorkspace(for: project.id)
                            } label: {
                                Label("Mở bộ", systemImage: "bolt.fill")
                                    .font(.caption2)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 348)
        .onAppear {
            sessionCompletedIds.removeAll()
            if selectedProjectId == nil {
                selectedProjectId = activeProjects.first?.id ?? store.projects.first?.id
            }
        }
    }

    private func submitQuickCapture() {
        guard let pid = selectedProjectId ?? store.projects.first?.id else { return }
        let defaultDue = Calendar.current.date(bySettingHour: 17, minute: 0, second: 0, of: Date())
        if store.createQuickTask(
            rawInput: quickTitle,
            projectId: pid,
            defaultStatus: .todo,
            defaultPriority: .medium,
            defaultDueDate: defaultDue
        ) != nil {
            quickTitle = ""
        }
    }
}
