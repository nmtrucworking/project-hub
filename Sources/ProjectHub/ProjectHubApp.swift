import AppKit
import SwiftUI

@main
struct ProjectHubApp: App {
    @State private var store = AppStore()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        DispatchQueue.main.async {
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }

    var body: some Scene {
        WindowGroup("ProjectHub") {
            RootWindowView(store: store)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1400, height: 880)
        .commands {
            CommandGroup(after: .appInfo) {
                Divider()
                Button("Kiểm tra cập nhật...") {
                    Task { await store.checkForUpdates(userInitiated: true) }
                }
            }

            CommandGroup(replacing: .appSettings) {
                Button("Hồ sơ & Cá nhân hóa...") {
                    store.selectedSection = .profile
                }
                .keyboardShortcut(",", modifiers: [.command])
            }

            CommandGroup(after: .newItem) {
                Button("Dự án mới...") {
                    store.isNewProjectSheetPresented = true
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("Tạo nhanh công việc...") {
                    store.isQuickTaskSheetPresented = true
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])

                Button("Tìm kiếm nhanh (Command Palette)") {
                    store.isCommandPalettePresented.toggle()
                }
                .keyboardShortcut("k", modifiers: [.command])

                Divider()

                Button("Mở bộ công cụ dự án đang chọn") {
                    if case .project(let pid) = store.selectedSection {
                        store.launchWorkspace(for: pid)
                    } else if let first = store.projects.first(where: { $0.status == .active }) {
                        store.launchWorkspace(for: first.id)
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button("Dán tệp / ứng dụng / URL vào dự án đang mở") {
                    if case .project(let pid) = store.selectedSection {
                        _ = store.smartPasteFromClipboard(into: pid)
                    } else if let first = store.projects.first(where: { $0.status == .active }) {
                        _ = store.smartPasteFromClipboard(into: first.id)
                    }
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Button("Sao lưu nhanh SQLite") {
                    store.backupToLocalOneDrive()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Button("Xuất báo cáo PDF tổng hợp...") {
                    store.exportPDFReport()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            CommandMenu("Điều hướng") {
                Button("Tổng quan") { store.selectedSection = .dashboard }
                    .keyboardShortcut("1", modifiers: [.command])
                Button("Việc của tôi") { store.selectedSection = .allTasks }
                    .keyboardShortcut("2", modifiers: [.command])
                Button("Lịch & Deadline") { store.selectedSection = .calendar }
                    .keyboardShortcut("3", modifiers: [.command])
                Button("Báo cáo & Biểu đồ") { store.selectedSection = .reports }
                    .keyboardShortcut("4", modifiers: [.command])
                Button("Tích hợp & Sao lưu") { store.selectedSection = .integrations }
                    .keyboardShortcut("5", modifiers: [.command])
                Divider()
                Button("Hồ sơ & Cá nhân hóa") { store.selectedSection = .profile }
                    .keyboardShortcut("6", modifiers: [.command])
            }
        }

        MenuBarExtra {
            MenuBarRootView(store: store)
        } label: {
            MenuBarStatusIcon(store: store)
        }
        .menuBarExtraStyle(.window)
    }
}

// MARK: - Scene-isolated roots
// The App/Scene body must not read observable store properties: any read there re-evaluates the
// whole Scene graph (window, commands, menu bar) on every profile/timer change. Each root below
// observes only what it renders.

private struct RootWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme {
        store.preferredColorScheme ?? systemColorScheme
    }

    private var theme: AppThemePalette {
        AppThemePalette.resolve(profile: store.userProfile, colorScheme: effectiveColorScheme)
    }

    var body: some View {
        MainSplitView(store: store)
            .frame(minWidth: 1140, minHeight: 740)
            .tint(theme.accent)
            .environment(\.appTheme, theme)
            .preferredColorScheme(store.preferredColorScheme)
            .onAppear {
                store.applyAppearance()
            }
    }
}

private struct MenuBarRootView: View {
    @Bindable var store: AppStore
    @Environment(\.colorScheme) private var systemColorScheme

    private var effectiveColorScheme: ColorScheme {
        store.preferredColorScheme ?? systemColorScheme
    }

    private var theme: AppThemePalette {
        AppThemePalette.resolve(profile: store.userProfile, colorScheme: effectiveColorScheme)
    }

    var body: some View {
        MenuBarHubView(store: store)
            .tint(theme.accent)
            .environment(\.appTheme, theme)
            .preferredColorScheme(store.preferredColorScheme)
    }
}

private struct MenuBarStatusIcon: View {
    let store: AppStore

    var body: some View {
        Image(systemName: store.activeTimer != nil
            ? "timer"
            : (store.availableUpdate != nil ? "arrow.down.circle.fill" : "square.grid.2x2.fill"))
    }
}
