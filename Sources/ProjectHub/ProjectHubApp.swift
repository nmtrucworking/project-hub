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
            MainSplitView(store: store)
                .frame(minWidth: 1140, minHeight: 740)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1400, height: 880)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Dự án mới...") {
                    store.isNewProjectSheetPresented = true
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("Tìm kiếm nhanh (Command Palette)") {
                    store.isCommandPalettePresented.toggle()
                }
                .keyboardShortcut("k", modifiers: [.command])

                Divider()

                Button("Sao lưu nhanh vào OneDrive") {
                    store.backupToLocalOneDrive()
                }
                .keyboardShortcut("b", modifiers: [.command, .shift])

                Button("Xuất báo cáo PDF tổng hợp...") {
                    store.exportPDFReport()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
        }
    }
}
