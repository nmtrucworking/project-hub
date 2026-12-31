import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

struct MainSplitView: View {
    @Bindable var store: AppStore
    @State private var editingProject: Project?
    @Environment(\.appTheme) private var theme

    var body: some View {
        NavigationSplitView {
            MainSidebarView(store: store, onEditProject: { editingProject = $0 })
                .navigationSplitViewColumnWidth(min: 228, ideal: 256, max: 310)
        } detail: {
            VStack(spacing: 0) {
                MainUpdateBannerSlot(store: store)
                MainDetailContentView(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.canvasBg)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                LiveTimerToolbarPill(store: store)
                MainToolbarUpdateButton(store: store)

                Button {
                    store.isQuickTaskSheetPresented = true
                } label: {
                    Image(systemName: "checklist.unchecked")
                }
                .help("Tạo nhanh công việc (⌘⇧T)")

                Button {
                    store.backupToLocalOneDrive()
                } label: {
                    Image(systemName: "externaldrive.badge.icloud")
                }
                .help("Sao lưu nhanh SQLite (⌘⇧B)")

                Button {
                    store.isNewProjectSheetPresented = true
                } label: {
                    Image(systemName: "plus")
                }
                .help("Tạo dự án mới (⌘N)")

                MainToolbarProfileButton(store: store)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            ToastOverlayView(store: store)
        }
        .sheet(isPresented: $store.isNewProjectSheetPresented) {
            ProjectEditorSheet(store: store, project: nil)
        }
        .sheet(isPresented: $store.isQuickTaskSheetPresented) {
            QuickTaskCaptureSheet(store: store)
        }
        .sheet(item: $editingProject) { project in
            ProjectEditorSheet(store: store, project: project)
        }
        .sheet(isPresented: $store.isCommandPalettePresented) {
            CommandPaletteView(store: store)
        }
        .sheet(isPresented: $store.isUpdateSheetPresented) {
            UpdateDetailsSheet(store: store)
        }
        .confirmationDialog(
            "Xóa dự án \"\(store.projectPendingDeletion?.name ?? "")\"?",
            isPresented: Binding(
                get: { store.projectPendingDeletion != nil },
                set: { if !$0 { store.projectPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Xóa vĩnh viễn dự án", role: .destructive) {
                if let p = store.projectPendingDeletion {
                    store.deleteProject(p)
                }
            }
            Button("Hủy", role: .cancel) {
                store.projectPendingDeletion = nil
            }
        } message: {
            Text("Toàn bộ công việc, checklist, mốc quan trọng, Finder shortlink và nút mở ứng dụng thuộc dự án này sẽ bị xóa khỏi SQLite.")
        }
    }
}

// MARK: - Isolated Toolbar & Overlay Slices (Zero Cross-Tree Invalidation)

private struct MainUpdateBannerSlot: View {
    @Bindable var store: AppStore

    var body: some View {
        Group {
            if let update = store.availableUpdate, !store.isUpdateBannerDismissed {
                UpdateBannerBar(store: store, update: update)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(AppleMotion.snappy, value: store.availableUpdate?.id)
        .animation(AppleMotion.snappy, value: store.isUpdateBannerDismissed)
    }
}

private struct MainToolbarUpdateButton: View {
    @Bindable var store: AppStore
    @Environment(\.appTheme) private var theme

    var body: some View {
        if let update = store.availableUpdate {
            Button {
                store.isUpdateSheetPresented = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: update.source == .localBundle ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.down.circle.fill")
                        .foregroundStyle(update.source == .localBundle ? UIStyle.success : theme.accent)
                    Text("Cập nhật")
                        .font(.system(size: 11.5, weight: .semibold))
                }
            }
            .help("Có bản cập nhật mới: \(update.title)")
        }
    }
}

private struct MainToolbarProfileButton: View {
    @Bindable var store: AppStore

    var body: some View {
        Button {
            store.selectedSection = .profile
        } label: {
            UserAvatarView(
                profile: store.userProfile,
                cachedImage: store.avatarNSImage,
                size: 23,
                showStatusBadge: false,
                showRing: store.selectedSection == .profile
            )
        }
        .buttonStyle(.plain)
        .help("\(store.userProfile.effectiveDisplayName)\(store.userProfile.formattedStatus.map { " · \($0)" } ?? "") — Hồ sơ & Cá nhân hóa (⌘,)")
    }
}

private struct ToastOverlayView: View {
    @Bindable var store: AppStore

    var body: some View {
        ZStack {
            if let toast = store.toast {
                HStack(spacing: 10) {
                    Circle()
                        .fill(toast.isError ? UIStyle.danger : UIStyle.success)
                        .frame(width: 8, height: 8)
                    Text(toast.message)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if let actionTitle = toast.actionTitle {
                        Button(actionTitle) {
                            store.triggerToastAction()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(UIStyle.strongHairline, lineWidth: 0.75)
                )
                .shadow(color: .black.opacity(0.12), radius: 14, y: 5)
                .padding(18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(AppleMotion.snappy, value: store.toast)
    }
}

private struct MainDetailContentView: View {
    @Bindable var store: AppStore

    var body: some View {
        switch store.selectedSection ?? .dashboard {
        case .dashboard:
            DashboardView(store: store)
        case .allTasks:
            AllTasksView(store: store)
        case .calendar:
            CalendarHubView(store: store)
        case .reports:
            ReportsView(store: store)
        case .integrations:
            IntegrationsView(store: store)
        case .profile:
            UserProfileView(store: store)
        case .project(let id):
            if let project = store.project(for: id) {
                ProjectHubView(store: store, project: project)
            } else {
                DashboardView(store: store)
            }
        }
    }
}

// MARK: - Isolated Sidebar View (Hover & Search Never Re-Render Main Canvas)

private struct MainSidebarView: View {
    @Bindable var store: AppStore
    let onEditProject: (Project) -> Void

    @State private var sidebarProjectFilter = ""
    @State private var isProfileCardHovered = false
    @Environment(\.appTheme) private var theme
    @State private var isSidebarDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            Button {
                store.isCommandPalettePresented = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Tìm nhanh...")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    KeyCap(text: "⌘K")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline, lineWidth: 0.75))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 6)

            List(selection: $store.selectedSection) {
                Section {
                    sidebarNavRow(section: .dashboard, title: "Tổng quan", icon: "square.grid.2x2", badge: nil)
                        .tag(SidebarSection.dashboard)

                    sidebarNavRow(
                        section: .allTasks,
                        title: "Việc của tôi",
                        icon: "checklist",
                        badge: store.openTasksCount > 0 ? "\(store.openTasksCount)" : nil,
                        alertDot: store.overdueTasksCount > 0
                    )
                    .tag(SidebarSection.allTasks)

                    sidebarNavRow(
                        section: .calendar,
                        title: "Lịch & Deadline",
                        icon: "calendar",
                        badge: store.upcomingEventsCount > 0 ? "\(store.upcomingEventsCount)" : nil
                    )
                    .tag(SidebarSection.calendar)

                    sidebarNavRow(section: .reports, title: "Báo cáo & Biểu đồ", icon: "chart.bar.doc.horizontal", badge: nil)
                        .tag(SidebarSection.reports)

                    sidebarNavRow(section: .integrations, title: "Tích hợp & Sao lưu", icon: "icloud", badge: nil)
                        .tag(SidebarSection.integrations)
                }

                let q = sidebarProjectFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let filteredProjects = q.isEmpty ? store.projects : store.projects.filter {
                    $0.name.lowercased().contains(q) || $0.code.lowercased().contains(q)
                }

                let activeProjects = filteredProjects.filter { $0.status == .active || $0.status == .planning }
                Section {
                    if store.projects.count >= 5 {
                        HStack(spacing: 5) {
                            Image(systemName: "line.3.horizontal.decrease")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            TextField("Lọc dự án...", text: $sidebarProjectFilter)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5))
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                    }

                    ForEach(activeProjects) { project in
                        sidebarProjectRow(project)
                    }
                } header: {
                    HStack {
                        Text("Dự án")
                        Spacer()
                        Button {
                            store.isNewProjectSheetPresented = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Tạo dự án mới")
                    }
                }

                let otherProjects = filteredProjects.filter { $0.status == .paused || $0.status == .completed || $0.status == .archived }
                if !otherProjects.isEmpty {
                    Section("Đã xong & Lưu trữ") {
                        ForEach(otherProjects) { project in
                            sidebarProjectRow(project)
                        }
                    }
                }
            }
            .listStyle(.sidebar)

            Divider()

            sidebarProfileCard

            Divider()

            sidebarFooterStatus
        }
        .overlay {
            if isSidebarDropTargeted {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(store.accentColor.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(store.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    )
                    .overlay {
                        VStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 22))
                                .foregroundStyle(store.accentColor)
                            Text("Thả thư mục để tạo dự án mới")
                                .font(.system(size: 12, weight: .semibold))
                                .multilineTextAlignment(.center)
                        }
                        .padding(14)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isSidebarDropTargeted) { providers in
            handleSidebarFolderDrop(providers: providers)
        }
    }

    private func handleSidebarFolderDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else {
                    url = item as? URL
                }
                guard let url, url.isFileURL else { return }
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
                   isDir.boolValue,
                   url.pathExtension.lowercased() != "app" {
                    Task { @MainActor in
                        _ = store.createProjectFromDroppedFolder(url)
                    }
                }
            }
        }
        return accepted
    }

    private func sidebarNavRow(section: SidebarSection, title: String, icon: String, badge: String?, alertDot: Bool = false) -> some View {
        let isSelected = store.selectedSection == section
        return HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(theme.sidebarIconColor(for: section, isSelected: isSelected))
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
            Spacer()
            if alertDot {
                Circle()
                    .fill(UIStyle.danger)
                    .frame(width: 5.5, height: 5.5)
            }
            if let badge {
                Text(badge)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 1)
    }

    private func sidebarProjectRow(_ project: Project) -> some View {
        let m = store.metrics(for: project)
        return HStack(spacing: 8) {
            ProjectLogoView(project: project, size: 19, cornerRadius: 5)

            Text(project.name)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)

            Spacer(minLength: 4)

            if m.overdueCount > 0 {
                Circle()
                    .fill(UIStyle.danger)
                    .frame(width: 5.5, height: 5.5)
                    .help("\(m.overdueCount) việc quá hạn")
            }

            Text("\(m.completionPercentage)%")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .tag(SidebarSection.project(project.id))
        .contextMenu {
            Button("Mở bộ công cụ dự án") {
                store.launchWorkspace(for: project.id)
            }
            Button("Xuất báo cáo PDF") {
                store.exportPDFReport(projectId: project.id)
            }
            Divider()
            Button("Chỉnh sửa dự án...") {
                onEditProject(project)
            }
            Button("Nhân bản dự án") {
                store.duplicateProject(project)
            }
            Divider()
            Button("Xóa dự án", role: .destructive) {
                store.requestDeleteProject(project)
            }
        }
    }

    private var sidebarProfileCard: some View {
        let isSelected = store.selectedSection == .profile
        let profile = store.userProfile
        let secondaryLine: String = {
            if let status = profile.formattedStatus { return status }
            if !profile.subtitleLine.isEmpty { return profile.subtitleLine }
            return "Hồ sơ & Cá nhân hóa"
        }()

        return Button {
            store.selectedSection = .profile
        } label: {
            HStack(spacing: 10) {
                UserAvatarView(
                    profile: profile,
                    cachedImage: store.avatarNSImage,
                    size: 32,
                    showStatusBadge: true,
                    showRing: isSelected
                )

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(profile.effectiveDisplayName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(secondaryLine)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isSelected ? store.accentColor : .secondary)
                    .opacity(isSelected || isProfileCardHovered ? 1 : 0.45)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? store.accentColor.opacity(0.13) : (isProfileCardHovered ? UIStyle.hoverFill : Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? store.accentColor.opacity(0.28) : Color.clear, lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .onHover { hovering in
            isProfileCardHovered = hovering
        }
        .help("Mở Hồ sơ & Cá nhân hóa (⌘,) · Chuột phải để đổi trạng thái nhanh")
        .contextMenu {
            Button("Mở Hồ sơ & Cá nhân hóa...") {
                store.selectedSection = .profile
            }
            Button("Đổi ảnh đại diện...") {
                store.pickAndSetAvatarFromFile()
            }
            Divider()
            Menu("Đổi trạng thái nhanh") {
                ForEach(UserStatusPreset.defaults) { preset in
                    Button("\(preset.emoji) \(preset.text)") {
                        store.setQuickStatus(emoji: preset.emoji, text: preset.text)
                    }
                }
                if profile.hasCustomStatus {
                    Divider()
                    Button("Xóa trạng thái") {
                        store.setQuickStatus(emoji: "🎯", text: "")
                    }
                }
            }
            Menu("Giao diện (Sáng / Tối)") {
                ForEach(AppAppearanceMode.allCases) { mode in
                    Button {
                        store.setAppearanceMode(mode)
                    } label: {
                        HStack {
                            Text(mode.displayName)
                            if profile.appearanceMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Menu("Chủ đề màu sắc") {
                ForEach(AppColorTheme.allCases) { colorTheme in
                    Button {
                        store.setColorTheme(colorTheme)
                    } label: {
                        HStack {
                            Text(colorTheme.displayName)
                            if profile.colorTheme == colorTheme {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Menu("Độ phủ màu") {
                ForEach(ColorVibrancy.allCases) { level in
                    Button {
                        store.setColorVibrancy(level)
                    } label: {
                        HStack {
                            Text(level.displayName)
                            if profile.colorVibrancy == level {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }
    }

    private var sidebarFooterStatus: some View {
        let hasBackupDir = store.backupDirectoryURL() != nil
        let brokenCount = store.brokenShortcutCount
        return HStack(spacing: 8) {
            Circle()
                .fill(hasBackupDir ? UIStyle.success : UIStyle.warning)
                .frame(width: 6.5, height: 6.5)
            Text(hasBackupDir ? "SQLite · Sẵn sàng" : "SQLite Local")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            if brokenCount > 0 {
                Text("\(brokenCount) lỗi")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(UIStyle.danger)
                    .help("Có \(brokenCount) Finder shortlink bị đổi đường dẫn hoặc không tồn tại")
            }

            if let update = store.availableUpdate {
                Button {
                    store.isUpdateSheetPresented = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 10.5))
                        Text("v\(update.latestVersion)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    }
                    .foregroundStyle(UIStyle.success)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(UIStyle.success.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Có bản cập nhật mới: \(update.title)")
            } else {
                Button {
                    Task { await store.checkForUpdates(userInitiated: true) }
                } label: {
                    HStack(spacing: 3) {
                        if store.isCheckingUpdates {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 9.5))
                        }
                        Text("v\(store.currentAppVersion)")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.05), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(store.isCheckingUpdates)
                .help("Phiên bản v\(store.currentAppVersion) (Build \(store.currentAppBuild)) — Bấm để kiểm tra cập nhật")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

// MARK: - Raycast-Grade Command Palette (⌘K)

private enum PaletteItem: Identifiable {
    case project(Project)
    case workspace(Project)
    case shortcut(FinderShortcut)
    case launcher(AppLauncher)
    case cloudLink(CloudLink)
    case task(TaskItem)
    case navigate(section: SidebarSection, title: String, subtitle: String, symbol: String)
    case action(id: String, title: String, subtitle: String, symbol: String)

    var id: String {
        switch self {
        case .project(let p): return "p-\(p.id)"
        case .workspace(let p): return "w-\(p.id)"
        case .shortcut(let s): return "s-\(s.id)"
        case .launcher(let l): return "l-\(l.id)"
        case .cloudLink(let c): return "c-\(c.id)"
        case .task(let t): return "t-\(t.id)"
        case .navigate(_, let title, _, _): return "n-\(title)"
        case .action(let id, _, _, _): return "a-\(id)"
        }
    }
}

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    private func computeResults() -> [PaletteItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var items: [PaletteItem] = []

        let matchedProjects = store.projects.filter {
            q.isEmpty || $0.name.lowercased().contains(q) || $0.code.lowercased().contains(q)
        }
        items.append(contentsOf: matchedProjects.prefix(5).map { .project($0) })

        let workspaceProjects = matchedProjects.filter { p in
            let autoCount = store.launchers(for: p.id).filter(\.autoLaunch).count + store.shortcuts(for: p.id).filter(\.autoLaunch).count
            return autoCount > 0 && (q.isEmpty || "mở bộ công cụ \(p.name)".lowercased().contains(q) || p.name.lowercased().contains(q))
        }
        items.append(contentsOf: workspaceProjects.prefix(3).map { .workspace($0) })

        let matchedLaunchers = store.launchers.filter {
            q.isEmpty || $0.label.lowercased().contains(q) || $0.appPath.lowercased().contains(q)
        }
        items.append(contentsOf: matchedLaunchers.prefix(5).map { .launcher($0) })

        let matchedShortcuts = store.shortcuts.filter {
            q.isEmpty || $0.label.lowercased().contains(q) || $0.path.lowercased().contains(q)
        }
        items.append(contentsOf: matchedShortcuts.prefix(6).map { .shortcut($0) })

        if !q.isEmpty {
            let matchedCloud = store.cloudLinks.filter {
                $0.title.lowercased().contains(q) || $0.webURL.lowercased().contains(q)
            }
            items.append(contentsOf: matchedCloud.prefix(4).map { .cloudLink($0) })

            let matchedTasks = store.tasks.filter {
                $0.title.lowercased().contains(q) || $0.tags.lowercased().contains(q)
            }
            items.append(contentsOf: matchedTasks.prefix(5).map { .task($0) })

            let navItems: [PaletteItem] = [
                .navigate(section: .dashboard, title: "Đi tới: Tổng quan", subtitle: "Bảng điều khiển tổng hợp (⌘1)", symbol: "square.grid.2x2"),
                .navigate(section: .allTasks, title: "Đi tới: Việc của tôi", subtitle: "Toàn bộ công việc mọi dự án (⌘2)", symbol: "checklist"),
                .navigate(section: .calendar, title: "Đi tới: Lịch & Deadline", subtitle: "Google Calendar, Apple Calendar & hạn chót (⌘3)", symbol: "calendar"),
                .navigate(section: .reports, title: "Đi tới: Báo cáo & Biểu đồ", subtitle: "Swift Charts, PDF & Markdown (⌘4)", symbol: "chart.bar.doc.horizontal"),
                .navigate(section: .integrations, title: "Đi tới: Tích hợp & Sao lưu", subtitle: "OneDrive, Google & SQLite Backup (⌘5)", symbol: "icloud"),
                .navigate(section: .profile, title: "Đi tới: Hồ sơ & Cá nhân hóa", subtitle: "Ảnh đại diện, màu chủ đạo, giao diện & lời chào (⌘,)", symbol: "person.crop.circle")
            ]
            items.append(contentsOf: navItems.filter { item in
                if case .navigate(_, let title, let sub, _) = item {
                    return title.lowercased().contains(q) || sub.lowercased().contains(q)
                }
                return false
            })
        }

        var quickActions: [PaletteItem] = [
            .action(id: "new-task", title: "Tạo nhanh công việc", subtitle: "Thêm việc mới vào bất kỳ dự án nào (⌘⇧T)", symbol: "checklist.unchecked"),
            .action(id: "new-project", title: "Tạo dự án mới", subtitle: "Khởi tạo từ mẫu hoặc dự án trống (⌘N)", symbol: "plus.square"),
            .action(id: "open-profile", title: "Cá nhân hóa hồ sơ & ảnh đại diện", subtitle: "Đổi avatar, tên hiển thị, trạng thái & màu chủ đạo (⌘,)", symbol: "person.crop.circle"),
            .action(id: "toggle-appearance", title: "Đổi chế độ Sáng / Tối", subtitle: "Hiện tại: \(store.userProfile.appearanceMode.displayName)", symbol: store.userProfile.appearanceMode == .dark ? "sun.max.fill" : "moon.stars.fill"),
            .action(id: "backup-od", title: "Sao lưu SQLite ngay", subtitle: "Tạo bản snapshot an toàn vào thư mục sao lưu (⌘⇧B)", symbol: "externaldrive.badge.icloud"),
            .action(id: "export-pdf", title: "Xuất báo cáo PDF tổng hợp", subtitle: "Lưu báo cáo tiến độ toàn bộ dự án (⌘⇧E)", symbol: "doc.richtext"),
            .action(id: "check-updates", title: "Kiểm tra cập nhật ProjectHub", subtitle: "Kiểm tra bản build mới trên máy & GitHub Releases", symbol: "arrow.triangle.2.circlepath")
        ]
        if case .project(let pid) = store.selectedSection, let proj = store.project(for: pid) {
            quickActions.insert(
                .action(id: "smart-paste", title: "Dán tệp Finder / URL vào \"\(proj.name)\"", subtitle: "Tự nhận diện tệp, thư mục, ứng dụng .app hoặc link Web (⌘⇧V)", symbol: "doc.on.clipboard"),
                at: 0
            )
        }
        if store.activeTimer != nil {
            quickActions.insert(
                .action(id: "stop-timer", title: "Dừng & lưu đồng hồ bấm giờ", subtitle: "Cộng thời gian đang chạy vào công việc", symbol: "stop.circle.fill"),
                at: 0
            )
        }
        if q.isEmpty {
            items.append(contentsOf: quickActions)
        } else {
            items.append(contentsOf: quickActions.filter { item in
                if case .action(_, let title, let sub, _) = item {
                    return title.lowercased().contains(q) || sub.lowercased().contains(q)
                }
                return false
            })
        }
        return items
    }

    var body: some View {
        let items = computeResults()

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Nhảy tới dự án, mở folder Finder, bật ứng dụng...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .focused($searchFocused)
                    .onSubmit {
                        if items.indices.contains(selectedIndex) {
                            execute(items[selectedIndex])
                        }
                    }

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
                KeyCap(text: "ESC")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            paletteRow(item: item, isSelected: index == selectedIndex)
                                .id(index)
                                .onTapGesture {
                                    selectedIndex = index
                                    execute(item)
                                }
                        }
                    }
                    .padding(10)
                }
                .onChange(of: selectedIndex) { _, newIdx in
                    proxy.scrollTo(newIdx, anchor: .center)
                }
            }

            Divider()

            HStack(spacing: 14) {
                HStack(spacing: 4) {
                    KeyCap(text: "↑")
                    KeyCap(text: "↓")
                    Text("Chọn")
                }
                HStack(spacing: 4) {
                    KeyCap(text: "⏎")
                    Text("Thực thi")
                }
                Spacer()
                Text("\(items.count) kết quả")
                    .foregroundStyle(.tertiary)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.025))
        }
        .adaptiveModalFrame(
            minWidth: 500,
            idealWidth: 640,
            maxWidth: 860,
            minHeight: 340,
            idealHeight: 460,
            maxHeight: 700
        )
        .onAppear {
            searchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
        .onKeyPress(.downArrow) {
            if !items.isEmpty { selectedIndex = min(items.count - 1, selectedIndex + 1) }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !items.isEmpty { selectedIndex = max(0, selectedIndex - 1) }
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }

    @ViewBuilder
    private func paletteRow(item: PaletteItem, isSelected: Bool) -> some View {
        HStack(spacing: 11) {
            switch item {
            case .project(let p):
                ProjectLogoView(project: p, size: 22, cornerRadius: 5.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).font(.system(size: 13.5, weight: .medium))
                    Text("Dự án · \(p.status.displayName) · \(store.metrics(for: p).completionPercentage)%").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Mở dự án").font(.caption).foregroundStyle(.tertiary)

            case .workspace(let p):
                ProjectLogoView(project: p, size: 22, cornerRadius: 5.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Mở bộ công cụ: \(p.name)").font(.system(size: 13.5, weight: .medium))
                    Text("Khởi chạy đồng loạt App & Finder đã gắn tia sét").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "bolt.fill")
                    .font(.caption)
                    .foregroundStyle(UIStyle.warning)

            case .launcher(let l):
                if l.kind == .macApp {
                    NativeFileIcon(path: l.appPath, size: 22)
                } else {
                    Image(systemName: l.kind == .webURL ? "globe" : "terminal")
                        .frame(width: 22)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(l.label).font(.system(size: 13.5, weight: .medium))
                    Text("Ứng dụng · \(store.project(for: l.projectId)?.name ?? "")").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Khởi chạy").font(.caption).foregroundStyle(.tertiary)

            case .shortcut(let s):
                NativeFileIcon(path: s.path, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.label).font(.system(size: 13.5, weight: .medium))
                    Text(UIStyle.prettyPath(s.path)).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Text("Finder").font(.caption).foregroundStyle(.tertiary)

            case .cloudLink(let c):
                Image(systemName: c.provider.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(c.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                    Text("\(c.provider.displayName) · \(store.project(for: c.projectId)?.name ?? "")").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Cloud").font(.caption).foregroundStyle(.tertiary)

            case .task(let t):
                if let p = store.project(for: t.projectId) {
                    ProjectLogoView(project: p, size: 22, cornerRadius: 5.5)
                } else {
                    Image(systemName: t.status.systemImage)
                        .foregroundStyle(UIStyle.color(for: t.status))
                        .frame(width: 22)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                    Text("\(store.project(for: t.projectId)?.name ?? "") · \(t.status.displayName)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()

            case .navigate(_, let title, let subtitle, let symbol):
                Image(systemName: symbol)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13.5, weight: .medium))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()

            case .action(_, let title, let subtitle, let symbol):
                Image(systemName: symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13.5, weight: .medium))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
    }

    private func execute(_ item: PaletteItem) {
        switch item {
        case .project(let p):
            store.selectedSection = .project(p.id)
        case .workspace(let p):
            store.launchWorkspace(for: p.id)
        case .launcher(let l):
            store.triggerLauncher(l)
        case .shortcut(let s):
            store.openShortcut(s)
        case .cloudLink(let c):
            store.openCloudLink(c)
        case .task(let t):
            store.selectedSection = .project(t.projectId)
        case .navigate(let section, _, _, _):
            store.selectedSection = section
        case .action(let id, _, _, _):
            if id == "new-project" { store.isNewProjectSheetPresented = true }
            else if id == "new-task" { store.isQuickTaskSheetPresented = true }
            else if id == "smart-paste" {
                if case .project(let pid) = store.selectedSection {
                    _ = store.smartPasteFromClipboard(into: pid)
                }
            }
            else if id == "open-profile" { store.selectedSection = .profile }
            else if id == "toggle-appearance" {
                let next: AppAppearanceMode = store.userProfile.appearanceMode == .dark ? .light : .dark
                store.setAppearanceMode(next)
            }
            else if id == "stop-timer" { store.stopAndLogTimer() }
            else if id == "backup-od" { store.backupToLocalOneDrive() }
            else if id == "export-pdf" { store.exportPDFReport() }
            else if id == "check-updates" { Task { await store.checkForUpdates(userInitiated: true) } }
        }
        dismiss()
    }
}
