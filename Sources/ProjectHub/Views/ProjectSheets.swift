import ProjectHubCore
import SwiftUI

// MARK: - Project Editor Sheet

struct ProjectEditorSheet: View {
    @Bindable var store: AppStore
    let project: Project?
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var code = ""
    @State private var summary = ""
    @State private var clientOrOwner = ""
    @State private var status: ProjectStatus = .active
    @State private var priority: PriorityLevel = .medium
    @State private var colorHex = "#2F66D0"
    @State private var iconName = "square.grid.2x2.fill"
    @State private var hasDueDate = true
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(project == nil ? "Tạo Dự án Mới" : "Chỉnh sửa Dự án")
                    .font(.title2.bold())
                Spacer()
                Button("Hủy") { dismiss() }
            }
            .padding(18)
            Divider()

            Form {
                TextField("Tên dự án *", text: $name)
                HStack {
                    TextField("Mã dự án (VD: PRJ-01)", text: $code)
                    TextField("Khách hàng / Phụ trách", text: $clientOrOwner)
                }
                TextField("Mô tả ngắn", text: $summary, axis: .vertical)
                    .lineLimit(2...4)

                HStack {
                    Picker("Trạng thái", selection: $status) {
                        ForEach(ProjectStatus.allCases) { st in
                            Text(st.displayName).tag(st)
                        }
                    }
                    Picker("Ưu tiên", selection: $priority) {
                        ForEach(PriorityLevel.allCases) { pr in
                            Text(pr.displayName).tag(pr)
                        }
                    }
                }

                Toggle("Có hạn chót (Deadline)", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Ngày đến hạn", selection: $dueDate, displayedComponents: .date)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Màu nhận diện")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(UIStyle.projectColors, id: \.hex) { item in
                            Circle()
                                .fill(Color(hex: item.hex))
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Circle().stroke(Color.primary, lineWidth: colorHex == item.hex ? 2.5 : 0)
                                )
                                .onTapGesture { colorHex = item.hex }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Biểu tượng")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(UIStyle.projectIcons, id: \.self) { sym in
                            Image(systemName: sym)
                                .frame(width: 30, height: 30)
                                .background(iconName == sym ? Color(hex: colorHex).opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                                .foregroundStyle(iconName == sym ? Color(hex: colorHex) : .secondary)
                                .onTapGesture { iconName = sym }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button(project == nil ? "Tạo Dự án" : "Lưu thay đổi") {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    var item = project ?? Project(name: trimmed)
                    item.name = trimmed
                    item.code = code.trimmingCharacters(in: .whitespacesAndNewlines)
                    item.summary = summary
                    item.clientOrOwner = clientOrOwner
                    item.status = status
                    item.priority = priority
                    item.colorHex = colorHex
                    item.iconName = iconName
                    item.dueDate = hasDueDate ? dueDate : nil
                    store.saveProject(item, selectAfterSave: project == nil)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 540, height: 530)
        .onAppear {
            if let p = project {
                name = p.name
                code = p.code
                summary = p.summary
                clientOrOwner = p.clientOrOwner
                status = p.status
                priority = p.priority
                colorHex = p.colorHex
                iconName = p.iconName
                hasDueDate = p.dueDate != nil
                dueDate = p.dueDate ?? Date()
            }
        }
    }
}

// MARK: - Task Editor Sheet

struct TaskEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let task: TaskItem?
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var details = ""
    @State private var status: TaskStatus = .todo
    @State private var priority: PriorityLevel = .medium
    @State private var tags = ""
    @State private var hasDueDate = true
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var estimatedHours: Double = 2.0
    @State private var actualHours: Double = 0.0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(task == nil ? "Thêm Công việc" : "Chỉnh sửa Công việc")
                    .font(.title2.bold())
                Spacer()
                Button("Hủy") { dismiss() }
            }
            .padding(18)
            Divider()

            Form {
                TextField("Tiêu đề công việc *", text: $title)
                TextField("Mô tả chi tiết", text: $details, axis: .vertical)
                    .lineLimit(3...6)
                HStack {
                    Picker("Trạng thái", selection: $status) {
                        ForEach(TaskStatus.allCases) { st in
                            Text(st.displayName).tag(st)
                        }
                    }
                    Picker("Ưu tiên", selection: $priority) {
                        ForEach(PriorityLevel.allCases) { pr in
                            Text(pr.displayName).tag(pr)
                        }
                    }
                }
                TextField("Thẻ (ngăn cách bằng dấu phẩy, VD: Design, API)", text: $tags)
                Toggle("Có hạn chót", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Hạn hoàn thành", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                }
                HStack {
                    TextField("Giờ dự kiến", value: $estimatedHours, format: .number)
                    TextField("Giờ thực tế", value: $actualHours, format: .number)
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                if let task {
                    Button("Xóa việc", role: .destructive) {
                        store.deleteTask(task)
                        dismiss()
                    }
                }
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Lưu") {
                    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    var item = task ?? TaskItem(projectId: projectId, title: trimmed)
                    item.title = trimmed
                    item.details = details
                    item.status = status
                    item.priority = priority
                    item.tags = tags
                    item.dueDate = hasDueDate ? dueDate : nil
                    item.estimatedHours = max(0, estimatedHours)
                    item.actualHours = max(0, actualHours)
                    store.saveTask(item)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(16)
        }
        .frame(width: 520, height: 470)
        .onAppear {
            if let t = task {
                title = t.title
                details = t.details
                status = t.status
                priority = t.priority
                tags = t.tags
                hasDueDate = t.dueDate != nil
                dueDate = t.dueDate ?? Date()
                estimatedHours = t.estimatedHours
                actualHours = t.actualHours
            }
        }
    }
}

// MARK: - Milestone Editor Sheet

struct MilestoneEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var details = ""
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()

    var body: some View {
        VStack(spacing: 0) {
            Text("Thêm Mốc quan trọng (Milestone)")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()
            Form {
                TextField("Tên mốc *", text: $title)
                TextField("Mô tả / Tiêu chí hoàn thành", text: $details)
                DatePicker("Ngày mục tiêu", selection: $dueDate, displayedComponents: .date)
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Thêm mốc") {
                    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    store.saveMilestone(Milestone(projectId: projectId, title: trimmed, details: details, dueDate: dueDate))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 440, height: 290)
    }
}

// MARK: - App Launcher Editor Sheet

struct AppLauncherEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let launcher: AppLauncher?
    @Environment(\.dismiss) private var dismiss

    @State private var kind: LauncherKind = .macApp
    @State private var label = ""
    @State private var appPath = ""
    @State private var targetPath = ""
    @State private var arguments = ""
    @State private var autoLaunch = true
    @State private var appSearch = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(launcher == nil ? "Thêm Nút mở Ứng dụng / Công cụ" : "Sửa Nút mở Ứng dụng")
                    .font(.title3.bold())
                Spacer()
                Button("Hủy") { dismiss() }
            }
            .padding(16)
            Divider()

            Form {
                Picker("Loại hành động", selection: $kind) {
                    ForEach(LauncherKind.allCases) { k in
                        Text(k.displayName).tag(k)
                    }
                }
                .pickerStyle(.segmented)

                TextField("Tên nút hiển thị *", text: $label)

                if kind == .macApp {
                    HStack {
                        TextField("Đường dẫn .app", text: $appPath)
                        Button("Chọn từ /Applications...") {
                            if let url = MacOSBridge.pickApplication() {
                                appPath = url.path
                                if label.isEmpty {
                                    label = url.deletingPathExtension().lastPathComponent
                                }
                            }
                        }
                    }

                    // Quick searchable picker of installed apps!
                    VStack(alignment: .leading, spacing: 6) {
                        TextField("Tìm nhanh ứng dụng đã cài trên Mac...", text: $appSearch)
                            .textFieldStyle(.roundedBorder)
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 4) {
                                let apps = store.installedApps.filter {
                                    appSearch.isEmpty || $0.name.localizedCaseInsensitiveContains(appSearch)
                                }
                                ForEach(apps.prefix(25)) { app in
                                    Button {
                                        appPath = app.path
                                        if label.isEmpty || store.installedApps.contains(where: { $0.name == label }) {
                                            label = app.name
                                        }
                                    } label: {
                                        HStack(spacing: 8) {
                                            NativeFileIcon(path: app.path, size: 20)
                                            Text(app.name).foregroundStyle(.primary)
                                            Spacer()
                                            Text(app.category).font(.caption2).foregroundStyle(.secondary)
                                        }
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(appPath == app.path ? Color.blue.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .frame(height: 120)
                    }

                    HStack {
                        TextField("Mở kèm file/folder (tùy chọn)", text: $targetPath)
                        Button("Chọn...") {
                            if let url = MacOSBridge.pickFilesOrFolders(allowsMultiple: false, prompt: "Chọn tệp/thư mục mở kèm").first {
                                targetPath = url.path
                            }
                        }
                    }
                } else if kind == .webURL {
                    TextField("URL trang web (VD: https://onedrive.live.com/...)", text: $appPath)
                } else {
                    TextField("Lệnh Terminal (VD: npm run dev hoặc open .)", text: $arguments)
                    HStack {
                        TextField("Thư mục chạy lệnh (tùy chọn)", text: $targetPath)
                        Button("Chọn thư mục...") {
                            if let url = MacOSBridge.pickFilesOrFolders(allowFiles: false, allowDirectories: true, allowsMultiple: false).first {
                                targetPath = url.path
                            }
                        }
                    }
                }

                Toggle("Tự động khởi chạy khi bấm nút \"Mở bộ công cụ\" (Tia sét)", isOn: $autoLaunch)
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Lưu nút") {
                    let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedLabel.isEmpty else { return }
                    var item = launcher ?? AppLauncher(projectId: projectId, label: trimmedLabel, appPath: appPath)
                    item.kind = kind
                    item.label = trimmedLabel
                    item.appPath = appPath
                    item.targetPath = targetPath.isEmpty ? nil : targetPath
                    item.arguments = arguments
                    item.autoLaunch = autoLaunch
                    store.saveAppLauncher(item)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 560, height: 520)
        .onAppear {
            if let l = launcher {
                kind = l.kind
                label = l.label
                appPath = l.appPath
                targetPath = l.targetPath ?? ""
                arguments = l.arguments
                autoLaunch = l.autoLaunch
            }
        }
    }
}

// MARK: - Cloud Link Editor Sheet

struct CloudLinkEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    @Environment(\.dismiss) private var dismiss

    @State private var provider: CloudProvider = .oneDrive
    @State private var title = ""
    @State private var webURL = ""
    @State private var notes = ""

    var body: some View {
        VStack(spacing: 0) {
            Text("Gắn tài liệu Cloud / Đường dẫn ngoài")
                .font(.title3.bold())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()
            Form {
                Picker("Nguồn", selection: $provider) {
                    ForEach(CloudProvider.allCases) { p in
                        Label(p.displayName, systemImage: p.systemImage).tag(p)
                    }
                }
                TextField("Tên hiển thị *", text: $title)
                TextField("Đường dẫn URL *", text: $webURL)
                TextField("Ghi chú", text: $notes)
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Lưu liên kết") {
                    let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let u = webURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !t.isEmpty, !u.isEmpty else { return }
                    store.saveCloudLink(CloudLink(projectId: projectId, provider: provider, title: t, webURL: u, notes: notes))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(title.isEmpty || webURL.isEmpty)
            }
            .padding(14)
        }
        .frame(width: 470, height: 320)
    }
}

// MARK: - Remote / Local Cloud File Browser Sheet (OneDrive & Google Drive)

struct RemoteFileBrowserSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let provider: CloudProvider
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0 // 0 = Local OneDrive, 1 = Cloud API
    @State private var currentLocalDir: URL?
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(
                    provider == .oneDrive ? "Duyệt Microsoft OneDrive" : "Duyệt Google Drive",
                    systemImage: provider.systemImage
                )
                .font(.title3.bold())

                Spacer()

                if provider == .oneDrive {
                    Picker("Chế độ", selection: $mode) {
                        Text("OneDrive trên máy Mac").tag(0)
                        Text("OneDrive Cloud API").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 290)
                }

                Button("Đóng") { dismiss() }
            }
            .padding(16)

            Divider()

            if provider == .oneDrive && mode == 0 {
                localOneDriveBrowser
            } else {
                cloudAPIBrowser
            }
        }
        .frame(width: 680, height: 500)
        .onAppear {
            if provider == .oneDrive {
                currentLocalDir = store.localOneDriveRoots.first
                if currentLocalDir == nil { mode = 1 }
            } else {
                mode = 1
                Task { await store.refreshGoogleDriveFiles() }
            }
        }
        .onChange(of: mode) { _, newMode in
            if provider == .oneDrive && newMode == 1 {
                Task { await store.refreshOneDriveCloudItems() }
            }
        }
    }

    private var localOneDriveBrowser: some View {
        VStack(spacing: 0) {
            if let dir = currentLocalDir {
                HStack {
                    Button {
                        if let root = store.localOneDriveRoots.first, dir.path != root.path {
                            currentLocalDir = dir.deletingLastPathComponent()
                        }
                    } label: {
                        Label("Lên thư mục cha", systemImage: "chevron.left")
                    }
                    .disabled(store.localOneDriveRoots.contains(dir))

                    Text(dir.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)

                    Spacer()

                    Button("Gắn thư mục này") {
                        store.addFinderShortcuts(urls: [dir], to: projectId, category: "OneDrive")
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
                Divider()

                let items = store.oneDriveService.listLocalItems(in: dir)
                List(items) { item in
                    HStack(spacing: 10) {
                        if let local = item.localPath {
                            NativeFileIcon(path: local, size: 22)
                        }
                        Text(item.name)
                            .font(.subheadline)
                        Spacer()
                        if item.isFolder, let path = item.localPath {
                            Button("Mở thư mục") {
                                currentLocalDir = URL(fileURLWithPath: path)
                            }
                            .controlSize(.small)
                        }
                        Button("Gắn vào dự án") {
                            if let path = item.localPath {
                                store.addFinderShortcuts(urls: [URL(fileURLWithPath: path)], to: projectId, category: "OneDrive")
                                dismiss()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            } else {
                ContentUnavailableView(
                    "Chưa phát hiện thư mục OneDrive cục bộ",
                    systemImage: "icloud.slash",
                    description: Text("Chuyển sang tab OneDrive Cloud API hoặc cài ứng dụng OneDrive trên macOS.")
                )
            }
        }
    }

    private var cloudAPIBrowser: some View {
        let isSignedIn = provider == .oneDrive ? store.oneDriveService.isCloudSignedIn() : store.googleService.isSignedIn()
        let items = provider == .oneDrive ? store.oneDriveRemoteItems : store.googleDriveRemoteItems

        return VStack(spacing: 0) {
            if !isSignedIn {
                ContentUnavailableView {
                    Label("Chưa đăng nhập \(provider.displayName) Cloud API", systemImage: "person.crop.circle.badge.exclamationmark")
                } description: {
                    Text("Vào mục \"Tích hợp & Sao lưu\" ở thanh bên trái để nhập Client ID và đăng nhập OAuth2.")
                } actions: {
                    Button("Đi tới Cài đặt Tích hợp") {
                        store.selectedSection = .integrations
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                HStack {
                    TextField("Tìm file trên \(provider.displayName)...", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    Button("Tìm / Làm mới") {
                        Task {
                            if provider == .oneDrive {
                                await store.refreshOneDriveCloudItems(query: searchText)
                            } else {
                                await store.refreshGoogleDriveFiles(query: searchText)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(12)
                Divider()

                if store.isSyncingCloud {
                    ProgressView("Đang tải danh sách từ \(provider.displayName)...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(items) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.isFolder ? "folder.fill" : "doc.fill")
                                .foregroundStyle(item.isFolder ? .blue : .secondary)
                            VStack(alignment: .leading) {
                                Text(item.name).font(.subheadline.weight(.medium))
                                if let mod = item.modifiedAt {
                                    Text("Sửa: \(UIStyle.dateTime(mod))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if item.isFolder && provider == .oneDrive {
                                Button("Mở") {
                                    Task { await store.refreshOneDriveCloudItems(folderId: item.id) }
                                }
                                .controlSize(.small)
                            }
                            Button("Gắn vào dự án") {
                                store.saveCloudLink(CloudLink(
                                    projectId: projectId,
                                    provider: provider,
                                    title: item.name,
                                    remoteId: item.id,
                                    webURL: item.webURL,
                                    mimeType: item.mimeType
                                ))
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
    }
}
