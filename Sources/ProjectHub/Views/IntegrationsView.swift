import ProjectHubCore
import SwiftUI

struct IntegrationsView: View {
    @Bindable var store: AppStore

    @State private var msClientId = ""
    @State private var msTenantId = "common"
    @State private var googleClientId = ""
    @State private var googleClientSecret = ""
    @State private var autoBackupEnabled = true
    @State private var preferredBackupFolder = ""
    @State private var autoCheckUpdates = true
    @State private var updateGitHubRepo = "nmtrucworking/project-hub"
    @State private var updateGitHubToken = ""
    @State private var showOneDriveGuide = false
    @State private var showGoogleGuide = false
    @State private var pendingRestoreBackup: BackupFileInfo?
    @State private var showImportJSONConfirm = false
    @Environment(\.appTheme) private var theme
    @State private var didLoadInitialSettings = false
    @State private var autoSaveIndicator = ""
    @State private var autoSaveTask: Task<Void, Never>?

    private var settingsChangeKey: String {
        [
            msClientId, msTenantId, googleClientId, googleClientSecret,
            preferredBackupFolder, updateGitHubRepo, updateGitHubToken
        ].joined(separator: "|")
    }

    private var recentBackups: [BackupFileInfo] {
        store.systemCache.recentBackups
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                CleanSection("Cơ sở dữ liệu Local-First (SQLite)") {
                    HairlineSurface(cornerRadius: 10) {
                        VStack(spacing: 0) {
                            settingsRow(
                                title: "Tệp dữ liệu chính",
                                subtitle: UIStyle.prettyPath(store.database.databasePath)
                            ) {
                                Button("Hiện trong Finder") {
                                    try? MacOSBridge.revealInFinder(path: store.database.databasePath)
                                }
                                .controlSize(.small)
                            }

                            Divider().padding(.leading, 16)

                            settingsRow(
                                title: "Tự động sao lưu định kỳ (mỗi 12 giờ)",
                                subtitle: store.oauthSettings.lastAutoBackupAt.map { "Lần tự sao lưu gần nhất: \(UIStyle.dateTime($0)) · Tự dọn giữ 15 bản" }
                                    ?? "Tự động tạo bản snapshot SQLite khi mở app nếu đã qua 12 giờ"
                            ) {
                                Toggle("", isOn: $autoBackupEnabled)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .onChange(of: autoBackupEnabled) { _, newValue in
                                        var updated = store.oauthSettings
                                        updated.autoBackupToOneDrive = newValue
                                        store.saveOAuthSettings(updated, silent: true)
                                    }
                            }

                            Divider().padding(.leading, 16)

                            settingsRow(
                                title: "Thư mục lưu bản sao lưu",
                                subtitle: store.backupDirectoryURL().map { UIStyle.prettyPath($0.path) }
                                    ?? "Chưa phát hiện OneDrive — hãy chọn thư mục sao lưu tùy chỉnh"
                            ) {
                                HStack(spacing: 6) {
                                    if !preferredBackupFolder.isEmpty {
                                        Button("Mặc định") {
                                            preferredBackupFolder = ""
                                            saveSettings()
                                        }
                                        .controlSize(.small)
                                    }
                                    Button("Chọn thư mục...") {
                                        if let picked = MacOSBridge.pickBackupDirectory(initialDirectory: store.backupDirectoryURL()) {
                                            preferredBackupFolder = picked.path
                                            saveSettings()
                                        }
                                    }
                                    .controlSize(.small)
                                    if let dir = store.backupDirectoryURL(), FileManager.default.fileExists(atPath: dir.path) {
                                        Button("Mở") {
                                            try? MacOSBridge.revealInFinder(path: dir.path)
                                        }
                                        .controlSize(.small)
                                    }
                                    Button("Sao lưu ngay") {
                                        store.backupToLocalOneDrive()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(store.backupDirectoryURL() == nil)
                                }
                            }

                            Divider().padding(.leading, 16)

                            settingsRow(
                                title: "Sao lưu, Xuất & Nhập thủ công",
                                subtitle: "Hỗ trợ .sqlite và JSON snapshot (tự tạo bản an toàn trước khi khôi phục)"
                            ) {
                                HStack(spacing: 6) {
                                    Button("Lưu .sqlite...") { store.backupToFinder() }
                                        .controlSize(.small)
                                    Button("Xuất JSON") { store.exportJSONSnapshot() }
                                        .controlSize(.small)
                                    Button("Nhập JSON...") { showImportJSONConfirm = true }
                                        .controlSize(.small)
                                    Button("Khôi phục .sqlite...") { store.restoreFromSQLiteFile() }
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }

                if !recentBackups.isEmpty {
                    CleanSection("Các bản sao lưu gần đây", count: recentBackups.count) {
                        Button("Làm mới") {
                            store.systemCache.refreshRecentOneDriveBackups(customFolder: store.oauthSettings.preferredBackupFolder)
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    } content: {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                let visible = Array(recentBackups.prefix(8))
                                ForEach(Array(visible.enumerated()), id: \.element.id) { idx, info in
                                    HStack(spacing: 12) {
                                        Image(systemName: "externaldrive.fill.badge.checkmark")
                                            .foregroundStyle(Color(hex: "#1F8A65"))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(info.fileName)
                                                .font(.system(size: 12.5, weight: .medium).monospaced())
                                            HStack(spacing: 8) {
                                                Text(info.formattedSize)
                                                if let mod = info.modifiedAt {
                                                    Text("· \(UIStyle.dateTime(mod))")
                                                }
                                            }
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Button("Khôi phục") {
                                            pendingRestoreBackup = info
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)

                                        Button {
                                            try? MacOSBridge.revealInFinder(path: info.url.path)
                                        } label: {
                                            Image(systemName: "folder").font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.secondary)
                                        .help("Hiện trong Finder")

                                        Button {
                                            store.deleteBackupFile(info)
                                        } label: {
                                            Image(systemName: "trash").font(.caption)
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.secondary)
                                        .help("Xóa bản sao lưu này")
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)

                                    if idx < visible.count - 1 {
                                        Divider().padding(.leading, 40)
                                    }
                                }
                            }
                        }
                    }
                }

                CleanSection("Microsoft OneDrive — Graph API (Ưu tiên chính)") {
                    QuietBadge(
                        text: store.oneDriveToken != nil ? "Đã kết nối Cloud" : (store.localOneDriveRoots.isEmpty ? "Chưa kết nối" : "Đang dùng Local Sync"),
                        color: store.oneDriveToken != nil ? UIStyle.success : theme.accent
                    )
                } content: {
                    HairlineSurface(cornerRadius: 10, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            if let token = store.oneDriveToken {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(token.accountName ?? "Tài khoản Microsoft")
                                            .font(.system(size: 13.5, weight: .semibold))
                                        Text(token.accountEmail ?? "Token lưu an toàn trong macOS Keychain")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Backup lên Cloud") {
                                        Task { await store.backupToOneDriveCloud() }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(store.isSyncingCloud)

                                    Button("Đăng xuất", role: .destructive) {
                                        store.signOutOneDrive()
                                    }
                                    .controlSize(.small)
                                }
                                Divider()
                            }

                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Application (Client) ID").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    TextField("xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx", text: $msClientId)
                                        .textFieldStyle(.roundedBorder)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Tenant ID").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    TextField("common", text: $msTenantId)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 150)
                                }
                            }

                            DisclosureGroup("Hướng dẫn lấy Client ID Microsoft Entra / Azure", isExpanded: $showOneDriveGuide) {
                                Text("1. Vào portal.azure.com → App registrations → New registration.\n2. Chọn Accounts in any organizational directory and personal Microsoft accounts.\n3. Tại Authentication → Add a platform → Mobile and desktop applications → thêm Redirect URI: http://127.0.0.1.\n4. Bật quyền Microsoft Graph: User.Read, Files.ReadWrite, offline_access rồi dán Client ID vào ô trên.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 6)
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                            HStack {
                                Button {
                                    saveSettings(silent: true)
                                    Task { await store.signInOneDrive() }
                                } label: {
                                    Label("Đăng nhập Microsoft OneDrive", systemImage: "person.badge.key")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(msClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncingCloud)

                                Spacer()
                                Text("Tự động lưu khi bạn gõ")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }

                CleanSection("Google Calendar & Google Drive") {
                    QuietBadge(
                        text: store.googleToken != nil ? "Đã kết nối Google" : "Chưa đăng nhập",
                        color: store.googleToken != nil ? Color(hex: "#1F8A65") : .secondary
                    )
                } content: {
                    HairlineSurface(cornerRadius: 10, padding: 16) {
                        VStack(alignment: .leading, spacing: 14) {
                            if let token = store.googleToken {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(token.accountName ?? "Tài khoản Google")
                                            .font(.system(size: 13.5, weight: .semibold))
                                        Text(token.accountEmail ?? "Calendar & Drive đã sẵn sàng")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Đồng bộ Lịch") {
                                        Task { await store.syncGoogleCalendar() }
                                    }
                                    .controlSize(.small)
                                    Button("Backup lên Drive") {
                                        Task { await store.backupToGoogleDrive() }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    Button("Đăng xuất", role: .destructive) {
                                        store.signOutGoogle()
                                    }
                                    .controlSize(.small)
                                }
                                Divider()
                            }

                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Google Desktop Client ID").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    TextField("xxxxx.apps.googleusercontent.com", text: $googleClientId)
                                        .textFieldStyle(.roundedBorder)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Client Secret (tùy chọn)").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                    SecureField("Nếu Desktop client yêu cầu", text: $googleClientSecret)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 210)
                                }
                            }

                            DisclosureGroup("Hướng dẫn tạo Google OAuth Desktop Client ID", isExpanded: $showGoogleGuide) {
                                Text("1. Mở console.cloud.google.com → APIs & Services → Enable Google Calendar API & Google Drive API.\n2. Vào Credentials → Create Credentials → OAuth client ID → chọn Application type là Desktop app.\n3. Dán Client ID (và Client Secret nếu có) vào ô trên rồi bấm Đăng nhập. Google hỗ trợ sẵn loopback http://127.0.0.1.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 6)
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                            HStack(spacing: 10) {
                                Button {
                                    saveSettings(silent: true)
                                    Task { await store.signInGoogle() }
                                } label: {
                                    Label("Đăng nhập Google", systemImage: "globe")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(googleClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncingCloud)

                                Spacer()

                                Button {
                                    Task { await store.syncAppleCalendar() }
                                } label: {
                                    Label("Dùng Apple Calendar (không cần API)", systemImage: "apple.logo")
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }

                CleanSection("Cập nhật ứng dụng (Local Build & GitHub Releases)") {
                    if let update = store.availableUpdate {
                        QuietBadge(text: "Có bản mới v\(update.latestVersion)", color: Color(hex: "#1F8A65"))
                    } else {
                        QuietBadge(text: "v\(store.currentAppVersion) (Build \(store.currentAppBuild))", color: .secondary, showDot: false)
                    }
                } content: {
                    HairlineSurface(cornerRadius: 10) {
                        VStack(spacing: 0) {
                            settingsRow(
                                title: "Phiên bản hiện tại: v\(store.currentAppVersion) (Build \(store.currentAppBuild))",
                                subtitle: store.lastUpdateCheckSummary
                                    ?? store.oauthSettings.lastUpdateCheckAt.map { "Kiểm tra gần nhất: \(UIStyle.dateTime($0))" }
                                    ?? "Tự động theo dõi bản build mới trên máy & GitHub Releases"
                            ) {
                                HStack(spacing: 8) {
                                    if store.isCheckingUpdates {
                                        ProgressView().controlSize(.small)
                                    }
                                    if store.availableUpdate != nil {
                                        Button("Xem bản cập nhật") {
                                            store.isUpdateSheetPresented = true
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(Color(hex: "#1F8A65"))
                                        .controlSize(.small)
                                    }
                                    Button("Kiểm tra ngay") {
                                        saveSettings()
                                        Task { await store.checkForUpdates(userInitiated: true) }
                                    }
                                    .controlSize(.small)
                                    .disabled(store.isCheckingUpdates)
                                }
                            }

                            Divider().padding(.leading, 16)

                            settingsRow(
                                title: "Tự động kiểm tra & thông báo khi có bản cập nhật",
                                subtitle: "Hiển thị banner trong app và macOS Notification Center khi phát hiện bản build mới hoặc GitHub Release mới"
                            ) {
                                Toggle("", isOn: $autoCheckUpdates)
                                    .labelsHidden()
                                    .toggleStyle(.switch)
                                    .controlSize(.small)
                                    .onChange(of: autoCheckUpdates) { _, newValue in
                                        var updated = store.oauthSettings
                                        updated.autoCheckUpdates = newValue
                                        store.saveOAuthSettings(updated, silent: true)
                                    }
                            }

                            Divider().padding(.leading, 16)

                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("GitHub Repository (owner/repo)")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        TextField("nmtrucworking/project-hub", text: $updateGitHubRepo)
                                            .textFieldStyle(.roundedBorder)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("GitHub Token (tùy chọn nếu repo Private)")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(.secondary)
                                        SecureField("ghp_...", text: $updateGitHubToken)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 230)
                                    }
                                }
                                HStack {
                                    Text("Tự động lưu cấu hình cập nhật")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                    Spacer()
                                    if !store.oauthSettings.skippedUpdateVersion.isEmpty {
                                        Button("Hiện lại bản đã bỏ qua (v\(store.oauthSettings.skippedUpdateVersion))") {
                                            var updated = store.oauthSettings
                                            updated.skippedUpdateVersion = ""
                                            store.saveOAuthSettings(updated, silent: true)
                                            Task { await store.checkForUpdates(userInitiated: true) }
                                        }
                                        .controlSize(.small)
                                    }
                                }
                            }
                            .padding(16)
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: 820, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tích hợp & Sao lưu")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                        Text("Local-first SQLite, Microsoft OneDrive, Google Calendar và Google Drive")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !autoSaveIndicator.isEmpty {
                        Text(autoSaveIndicator)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                Divider()
            }
            .background(ThemedHeaderBackground())
        }
        .onAppear {
            didLoadInitialSettings = false
            msClientId = store.oauthSettings.microsoftClientId
            msTenantId = store.oauthSettings.microsoftTenantId.isEmpty ? "common" : store.oauthSettings.microsoftTenantId
            googleClientId = store.oauthSettings.googleClientId
            googleClientSecret = store.oauthSettings.googleClientSecret
            autoBackupEnabled = store.oauthSettings.autoBackupToOneDrive
            preferredBackupFolder = store.oauthSettings.preferredBackupFolder
            autoCheckUpdates = store.oauthSettings.autoCheckUpdates
            updateGitHubRepo = store.oauthSettings.updateGitHubRepo.isEmpty ? "nmtrucworking/project-hub" : store.oauthSettings.updateGitHubRepo
            updateGitHubToken = store.oauthSettings.updateGitHubToken
            store.systemCache.refreshRecentOneDriveBackups(customFolder: store.oauthSettings.preferredBackupFolder)
            DispatchQueue.main.async {
                didLoadInitialSettings = true
            }
        }
        .onChange(of: settingsChangeKey) { _, _ in
            guard didLoadInitialSettings else { return }
            scheduleAutoSave()
        }
        .onDisappear {
            autoSaveTask?.cancel()
            if didLoadInitialSettings {
                saveSettings(silent: true)
            }
        }
        .confirmationDialog(
            "Khôi phục từ \"\(pendingRestoreBackup?.fileName ?? "")\"?",
            isPresented: Binding(
                get: { pendingRestoreBackup != nil },
                set: { if !$0 { pendingRestoreBackup = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Khôi phục dữ liệu", role: .destructive) {
                if let info = pendingRestoreBackup {
                    store.restoreFromBackupURL(info.url)
                    pendingRestoreBackup = nil
                }
            }
            Button("Hủy", role: .cancel) { pendingRestoreBackup = nil }
        } message: {
            Text("ProjectHub sẽ tự động tạo 1 bản sao lưu an toàn của dữ liệu hiện tại trước khi khôi phục.")
        }
        .confirmationDialog(
            "Nhập dữ liệu từ JSON Snapshot?",
            isPresented: $showImportJSONConfirm,
            titleVisibility: .visible
        ) {
            Button("Thay thế toàn bộ dữ liệu hiện tại", role: .destructive) {
                store.importJSONSnapshot(replaceExisting: true)
            }
            Button("Gộp thêm vào dữ liệu hiện có") {
                store.importJSONSnapshot(replaceExisting: false)
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("ProjectHub sẽ tự động tạo bản sao lưu an toàn (SafetyBackup) trước khi nhập tệp JSON.")
        }
    }

    private func settingsRow<Trailing: View>(
        title: String,
        subtitle: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func scheduleAutoSave() {
        autoSaveIndicator = "Đang tự lưu..."
        autoSaveTask?.cancel()
        autoSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            saveSettings(silent: true)
            autoSaveIndicator = "Đã tự động lưu"
        }
    }

    private func saveSettings(silent: Bool = false) {
        var settings = store.oauthSettings
        settings.microsoftClientId = msClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.microsoftTenantId = msTenantId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.googleClientId = googleClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.googleClientSecret = googleClientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.autoBackupToOneDrive = autoBackupEnabled
        settings.preferredBackupFolder = preferredBackupFolder.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.autoCheckUpdates = autoCheckUpdates
        settings.updateGitHubRepo = updateGitHubRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.updateGitHubToken = updateGitHubToken.trimmingCharacters(in: .whitespacesAndNewlines)
        store.saveOAuthSettings(settings, silent: silent)
    }
}
