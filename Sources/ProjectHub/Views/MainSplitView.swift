import ProjectHubCore
import SwiftUI

struct MainSplitView: View {
    @Bindable var store: AppStore
    @State private var editingProject: Project?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            NavigationSplitView {
                sidebar
                    .navigationSplitViewColumnWidth(min: 228, ideal: 252, max: 300)
            } detail: {
                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(UIStyle.canvasBg)
            }
            .toolbar {
                ToolbarItemGroup(placement: .automatic) {
                    Button {
                        store.backupToLocalOneDrive()
                    } label: {
                        Image(systemName: "externaldrive.badge.icloud")
                    }
                    .help("Sao lưu nhanh SQLite vào OneDrive (⌘⇧B)")

                    Button {
                        store.isNewProjectSheetPresented = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .help("Tạo dự án mới (⌘N)")
                }
            }

            if let toast = store.toast {
                HStack(spacing: 9) {
                    Circle()
                        .fill(toast.isError ? Color(hex: "#D13B3B") : Color(hex: "#1F8A65"))
                        .frame(width: 8, height: 8)
                    Text(toast.message)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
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
        .animation(.easeOut(duration: 0.2), value: store.toast)
        .sheet(isPresented: $store.isNewProjectSheetPresented) {
            ProjectEditorSheet(store: store, project: nil)
        }
        .sheet(item: $editingProject) { project in
            ProjectEditorSheet(store: store, project: project)
        }
        .sheet(isPresented: $store.isCommandPalettePresented) {
            CommandPaletteView(store: store)
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            // Subtle Command Palette Trigger (Raycast / Linear feel)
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
                    sidebarNavRow(title: "Tổng quan", icon: "square.grid.2x2", badge: nil)
                        .tag(SidebarSection.dashboard)

                    let upcomingCount = store.calendarEvents.filter { $0.endDate >= Date() }.count
                    sidebarNavRow(title: "Lịch & Deadline", icon: "calendar", badge: upcomingCount > 0 ? "\(upcomingCount)" : nil)
                        .tag(SidebarSection.calendar)

                    sidebarNavRow(title: "Báo cáo", icon: "doc.text.magnifyingglass", badge: nil)
                        .tag(SidebarSection.reports)

                    sidebarNavRow(title: "Tích hợp & Sao lưu", icon: "icloud", badge: nil)
                        .tag(SidebarSection.integrations)
                }

                let activeProjects = store.projects.filter { $0.status == .active || $0.status == .planning }
                Section {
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

                let otherProjects = store.projects.filter { $0.status == .paused || $0.status == .completed || $0.status == .archived }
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

            // Quiet footer status
            HStack(spacing: 8) {
                Circle()
                    .fill(store.localOneDriveRoots.isEmpty ? Color(hex: "#C97A18") : Color(hex: "#1F8A65"))
                    .frame(width: 6.5, height: 6.5)
                Text(store.localOneDriveRoots.isEmpty ? "SQLite Local" : "SQLite · OneDrive sẵn sàng")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func sidebarNavRow(title: String, icon: String, badge: String?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer()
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
        let accent = Color(hex: project.colorHex)
        return HStack(spacing: 9) {
            CircularProgressRing(progress: m.completionRate, tint: accent, lineWidth: 2.3, size: 16)

            Text(project.name)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)

            Spacer(minLength: 4)

            if m.overdueCount > 0 {
                Circle()
                    .fill(Color(hex: "#D13B3B"))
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
                editingProject = project
            }
            Button("Xóa dự án", role: .destructive) {
                store.deleteProject(project)
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch store.selectedSection ?? .dashboard {
        case .dashboard:
            DashboardView(store: store)
        case .calendar:
            CalendarHubView(store: store)
        case .reports:
            ReportsView(store: store)
        case .integrations:
            IntegrationsView(store: store)
        case .project(let id):
            if let project = store.project(for: id) {
                ProjectHubView(store: store, project: project)
            } else {
                DashboardView(store: store)
            }
        }
    }
}

// MARK: - Raycast-Grade Command Palette (⌘K)

private enum PaletteItem: Identifiable {
    case project(Project)
    case shortcut(FinderShortcut)
    case launcher(AppLauncher)
    case task(TaskItem)
    case action(id: String, title: String, subtitle: String, symbol: String)

    var id: String {
        switch self {
        case .project(let p): return "p-\(p.id)"
        case .shortcut(let s): return "s-\(s.id)"
        case .launcher(let l): return "l-\(l.id)"
        case .task(let t): return "t-\(t.id)"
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

    private var results: [PaletteItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var items: [PaletteItem] = []

        let matchedProjects = store.projects.filter {
            q.isEmpty || $0.name.lowercased().contains(q) || $0.code.lowercased().contains(q)
        }
        items.append(contentsOf: matchedProjects.prefix(5).map { .project($0) })

        let matchedLaunchers = store.launchers.filter {
            q.isEmpty || $0.label.lowercased().contains(q) || $0.appPath.lowercased().contains(q)
        }
        items.append(contentsOf: matchedLaunchers.prefix(5).map { .launcher($0) })

        let matchedShortcuts = store.shortcuts.filter {
            q.isEmpty || $0.label.lowercased().contains(q) || $0.path.lowercased().contains(q)
        }
        items.append(contentsOf: matchedShortcuts.prefix(6).map { .shortcut($0) })

        let matchedTasks = store.tasks.filter {
            !q.isEmpty && ($0.title.lowercased().contains(q) || $0.tags.lowercased().contains(q))
        }
        items.append(contentsOf: matchedTasks.prefix(5).map { .task($0) })

        let quickActions: [PaletteItem] = [
            .action(id: "new-project", title: "Tạo dự án mới", subtitle: "Khởi tạo một Command Center mới", symbol: "plus.square"),
            .action(id: "backup-od", title: "Sao lưu SQLite vào OneDrive", subtitle: "Tạo bản snapshot an toàn ngay lập tức", symbol: "externaldrive.badge.icloud"),
            .action(id: "export-pdf", title: "Xuất báo cáo PDF tổng hợp", subtitle: "Lưu báo cáo tiến độ toàn bộ dự án", symbol: "doc.richtext")
        ]
        if q.isEmpty {
            items.append(contentsOf: quickActions)
        } else {
            items.append(contentsOf: quickActions.filter { item in
                if case .action(_, let title, _, _) = item {
                    return title.lowercased().contains(q)
                }
                return false
            })
        }
        return items
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("Nhảy tới dự án, mở folder Finder, bật ứng dụng...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .focused($searchFocused)
                    .onSubmit { executeSelected() }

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
                        ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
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
                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newIdx, anchor: .center)
                    }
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
                Text("\(results.count) kết quả")
                    .foregroundStyle(.tertiary)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.025))
        }
        .frame(width: 620, height: 440)
        .background(.ultraThinMaterial)
        .onAppear {
            searchFocused = true
            selectedIndex = 0
        }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
        .onKeyPress(.downArrow) {
            if !results.isEmpty { selectedIndex = min(results.count - 1, selectedIndex + 1) }
            return .handled
        }
        .onKeyPress(.upArrow) {
            if !results.isEmpty { selectedIndex = max(0, selectedIndex - 1) }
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
                CircularProgressRing(progress: store.metrics(for: p).completionRate, tint: Color(hex: p.colorHex), lineWidth: 2.5, size: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.name).font(.system(size: 13.5, weight: .medium))
                    Text("Dự án · \(p.status.displayName)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Mở dự án").font(.caption).foregroundStyle(.tertiary)

            case .launcher(let l):
                if l.kind == .macApp && FileManager.default.fileExists(atPath: l.appPath) {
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

            case .task(let t):
                Image(systemName: t.status.systemImage)
                    .foregroundStyle(UIStyle.color(for: t.status))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                    Text("\(store.project(for: t.projectId)?.name ?? "") · \(t.status.displayName)").font(.caption).foregroundStyle(.secondary)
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

    private func executeSelected() {
        guard results.indices.contains(selectedIndex) else { return }
        execute(results[selectedIndex])
    }

    private func execute(_ item: PaletteItem) {
        switch item {
        case .project(let p):
            store.selectedSection = .project(p.id)
        case .launcher(let l):
            store.triggerLauncher(l)
        case .shortcut(let s):
            store.openShortcut(s)
        case .task(let t):
            store.selectedSection = .project(t.projectId)
        case .action(let id, _, _, _):
            if id == "new-project" { store.isNewProjectSheetPresented = true }
            else if id == "backup-od" { store.backupToLocalOneDrive() }
            else if id == "export-pdf" { store.exportPDFReport() }
        }
        dismiss()
    }
}
