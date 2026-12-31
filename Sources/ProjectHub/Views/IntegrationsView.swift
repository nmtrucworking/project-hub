import ProjectHubCore
import SwiftUI

struct IntegrationsView: View {
    @Bindable var store: AppStore

    @State private var msClientId = ""
    @State private var msTenantId = "common"
    @State private var googleClientId = ""
    @State private var googleClientSecret = ""
    @State private var showOneDriveGuide = false
    @State private var showGoogleGuide = false

    private var recentBackups: [URL] {
        guard let dir = MacOSBridge.defaultOneDriveBackupDirectory(),
              let items = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else { return [] }
        return items
            .filter { $0.pathExtension == "sqlite" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tích hợp & Sao lưu")
                        .font(.system(size: 26, weight: .semibold))
                        .tracking(-0.3)
                    Text("Dữ liệu lưu cục bộ bằng SQLite trên máy Mac, đồng bộ OneDrive, Google Calendar và Google Drive.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                // 1. Local SQLite & OneDrive Instant Backup (macOS System Settings grouped list style)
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
                                title: "OneDrive đồng bộ cục bộ",
                                subtitle: store.localOneDriveRoots.isEmpty
                                    ? "Chưa phát hiện thư mục OneDrive trên máy"
                                    : store.localOneDriveRoots.map(\.lastPathComponent).joined(separator: ", ")
                            ) {
                                HStack(spacing: 8) {
                                    if let first = store.localOneDriveRoots.first {
                                        Button("Mở thư mục") {
                                            try? MacOSBridge.revealInFinder(path: first.path)
                                        }
                                        .controlSize(.small)
                                    }
                                    Button("Sao lưu ngay") {
                                        store.backupToLocalOneDrive()
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    .disabled(store.localOneDriveRoots.isEmpty)
                                }
                            }

                            Divider().padding(.leading, 16)

                            settingsRow(
                                title: "Sao lưu & Khôi phục thủ công",
                                subtitle: recentBackups.first.map { "Bản gần nhất: \($0.lastPathComponent)" } ?? "Xuất .sqlite, JSON hoặc khôi phục từ bản cũ"
                            ) {
                                HStack(spacing: 6) {
                                    Button("Lưu ra Finder...") { store.backupToFinder() }
                                        .controlSize(.small)
                                    Button("Xuất JSON") { store.exportJSONSnapshot() }
                                        .controlSize(.small)
                                    Button("Khôi phục...") { store.restoreFromSQLiteFile() }
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }

                // 2. Microsoft OneDrive Cloud API
                CleanSection("Microsoft OneDrive — Graph API (Ưu tiên chính)") {
                    QuietBadge(
                        text: store.oneDriveToken != nil ? "Đã kết nối Cloud" : (store.localOneDriveRoots.isEmpty ? "Chưa kết nối" : "Đang dùng Local Sync"),
                        color: store.oneDriveToken != nil ? Color(hex: "#1F8A65") : Color(hex: "#2F66D0")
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
                                Button("Lưu cấu hình") { saveSettings() }
                                    .controlSize(.small)
                                Button {
                                    saveSettings()
                                    Task { await store.signInOneDrive() }
                                } label: {
                                    Label("Đăng nhập Microsoft OneDrive", systemImage: "person.badge.key")
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(msClientId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isSyncingCloud)
                            }
                        }
                    }
                }

                // 3. Google Calendar & Google Drive API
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
                                Button("Lưu cấu hình") { saveSettings() }
                                    .controlSize(.small)
                                Button {
                                    saveSettings()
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
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: 820, alignment: .leading)
        }
        .onAppear {
            msClientId = store.oauthSettings.microsoftClientId
            msTenantId = store.oauthSettings.microsoftTenantId.isEmpty ? "common" : store.oauthSettings.microsoftTenantId
            googleClientId = store.oauthSettings.googleClientId
            googleClientSecret = store.oauthSettings.googleClientSecret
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

    private func saveSettings() {
        var settings = store.oauthSettings
        settings.microsoftClientId = msClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.microsoftTenantId = msTenantId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.googleClientId = googleClientId.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.googleClientSecret = googleClientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        store.saveOAuthSettings(settings)
    }
}
