import ProjectHubCore
import SwiftUI

// MARK: - Non-Intrusive Translucent Update Banner

struct UpdateBannerBar: View {
    @Bindable var store: AppStore
    let update: AppUpdateInfo
    @Environment(\.appTheme) private var theme

    private var accentColor: Color {
        update.source == .localBundle ? UIStyle.success : theme.accent
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: update.source == .localBundle ? "arrow.triangle.2.circlepath.circle.fill" : "sparkles")
                .font(.system(size: 16))
                .foregroundStyle(accentColor)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 7) {
                    Text(update.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    Text("v\(update.currentVersion) → v\(update.latestVersion)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(accentColor.opacity(0.12), in: Capsule())
                }
                Text(update.source == .localBundle
                     ? "Bản build mới đã sẵn sàng trên máy — khởi động lại để áp dụng ngay."
                     : "Phiên bản mới đã phát hành trên GitHub Releases.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button("Chi tiết") {
                store.isUpdateSheetPresented = true
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            if update.source == .localBundle {
                Button {
                    store.relaunchToApplyUpdate()
                } label: {
                    Label("Khởi động lại ngay", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.small)
            } else {
                Button {
                    store.openUpdateInBrowser(update)
                } label: {
                    Label("Tải cập nhật", systemImage: "arrow.down.circle")
                }
                .buttonStyle(.borderedProminent)
                .tint(accentColor)
                .controlSize(.small)
            }

            Button {
                store.dismissUpdateBanner()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help("Ẩn thông báo này")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(accentColor.opacity(0.07))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

// MARK: - Update Changelog & Action Sheet

struct UpdateDetailsSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            if let update = store.availableUpdate {
                let accentColor = update.source == .localBundle ? UIStyle.success : theme.accent

                // Header
                HStack(spacing: 14) {
                    Image(systemName: update.source == .localBundle ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.down.app.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(accentColor)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(update.title)
                            .font(.title3.bold())
                        HStack(spacing: 8) {
                            QuietBadge(text: update.source.displayName, color: accentColor)
                            Text("Hiện tại: v\(update.currentVersion)  →  Mới: v\(update.latestVersion)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                            if let pub = update.publishedAt {
                                Text("· \(UIStyle.dateTime(pub))")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    Spacer()
                }
                .padding(20)

                Divider()

                // Release Notes (Rendered Markdown)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("CHI TIẾT BẢN CẬP NHẬT")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        HairlineSurface(cornerRadius: 10, padding: 14) {
                            MarkdownNotesPreview(markdown: update.releaseNotes, accent: accentColor)
                        }
                    }
                    .padding(20)
                }

                Divider()

                // Footer Actions
                HStack(spacing: 10) {
                    if update.source == .gitHubRelease {
                        Button("Bỏ qua bản này") {
                            store.skipUpdateVersion(update)
                            dismiss()
                        }
                        .controlSize(.regular)
                    }

                    Spacer()

                    Button("Để sau") {
                        dismiss()
                    }

                    if update.source == .localBundle {
                        Button {
                            store.relaunchToApplyUpdate()
                        } label: {
                            Label("Khởi động lại ngay", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentColor)
                    } else {
                        if let releaseURL = update.releaseURL, releaseURL != update.downloadURL {
                            Button("Mở trang Release") {
                                NSWorkspace.shared.open(releaseURL)
                            }
                        }
                        Button {
                            store.openUpdateInBrowser(update)
                        } label: {
                            Label("Tải bản cập nhật", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accentColor)
                    }
                }
                .padding(16)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(Color(hex: "#1F8A65"))
                    Text("ProjectHub đang ở phiên bản mới nhất")
                        .font(.title3.bold())
                    Text("Phiên bản hiện tại: v\(store.currentAppVersion) (Build \(store.currentAppBuild))")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button {
                            Task { await store.checkForUpdates(userInitiated: true) }
                        } label: {
                            Label("Kiểm tra lại", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .disabled(store.isCheckingUpdates)

                        Button("Đóng") { dismiss() }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 6)
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .adaptiveModalFrame(
            minWidth: 460,
            idealWidth: 580,
            maxWidth: 820,
            minHeight: store.availableUpdate == nil ? 230 : 380,
            idealHeight: store.availableUpdate == nil ? 250 : 480,
            maxHeight: 760
        )
    }
}
