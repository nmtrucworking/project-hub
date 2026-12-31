# Hướng dẫn Đóng góp (Contributing to ProjectHub)

Cảm ơn bạn đã quan tâm đóng góp cho **ProjectHub**! Mọi báo cáo lỗi, đề xuất cải tiến giao diện macOS, tối ưu hiệu năng hay Pull Request đều rất được hoan nghênh.

## Yêu cầu môi trường phát triển

- **Hệ điều hành:** macOS 14.0 (Sonoma) trở lên
- **Công cụ:** Xcode 16+ hoặc Swift 6.0+ Command Line Tools (`swift --version`)
- **Kiến trúc:** Apple Silicon (`arm64`) hoặc Intel (`x86_64`)

## Cấu trúc mã nguồn

```text
ProjectHub/
├── Package.swift                      # Swift Package Manager (Swift 6.0, macOS 14+)
├── Sources/
│   ├── ProjectHubCore/                # Core library không phụ thuộc SwiftUI
│   │   ├── Models/                    # Data models, ColorHex, Workspace Themes
│   │   ├── Database/                  # SQLiteDatabase (WAL, backup/restore, migrations)
│   │   └── Services/                  # MacOSBridge, OAuthPKCE, OneDrive, Google, PDF, UpdateService, SmartInputParser
│   ├── ProjectHub/                    # Ứng dụng macOS SwiftUI + AppKit
│   │   ├── State/                     # AppStore (@Observable + O(1) cache), SystemCache
│   │   ├── Theme/                     # DesignSystem, AppThemePalette, InlineControls
│   │   └── Views/                     # Dashboard, ProjectHub, AllTasks, Calendar, Reports, Profile, MenuBar
│   └── ProjectHubTestRunner/          # Bộ kiểm thử tự động cho toàn bộ Core
├── scripts/
│   └── build-app.sh                   # Build release + tạo .icns + đóng gói ProjectHub.app
└── docs/assets/                       # Tài nguyên hình ảnh & ảnh chụp màn hình
```

## Quy trình phát triển cục bộ

1. **Clone repository và tạo nhánh làm việc:**
   ```bash
   git clone https://github.com/nmtrucworking/project-hub.git
   cd project-hub
   git checkout -b feat/ten-tinh-nang
   ```

2. **Chạy toàn bộ Unit Tests trước và sau khi chỉnh sửa:**
   ```bash
   swift run ProjectHubTestRunner
   ```

3. **Chạy ứng dụng ở chế độ debug hoặc đóng gói `.app` bản release:**
   ```bash
   # Chạy nhanh khi phát triển
   swift run ProjectHub

   # Hoặc build đầy đủ ProjectHub.app
   ./scripts/build-app.sh
   open build/ProjectHub.app
   ```

## Nguyên tắc thiết kế & Code Style

- **Chuẩn Apple HIG & Native macOS:** Ưu tiên thành phần native của SwiftUI/AppKit, hỗ trợ đầy đủ cả **Light Mode** và **Dark Mode**, dùng token từ `@Environment(\.appTheme)` thay vì hardcode màu nền.
- **Không giật lag trên Main Thread:** Mọi thao tác I/O, khám phá ứng dụng macOS, tải icon hay truy vấn mạng đều chạy bất đồng bộ ngoài luồng chính; giữ chỉ mục O(1) trong `AppStore`.
- **Tách biệt Core & UI:** Logic xử lý dữ liệu, parser, SQLite và dịch vụ hệ thống đặt trong `ProjectHubCore` để có thể kiểm thử trực tiếp qua `ProjectHubTestRunner`.
- **An toàn dữ liệu SQLite:** Mọi thay đổi schema cần có migration tương thích ngược và giữ nguyên khả năng đọc JSON Snapshot từ phiên bản cũ.

## Gửi Pull Request

Trước khi mở PR, vui lòng kiểm tra:
- [ ] `swift run ProjectHubTestRunner` pass 100% (bổ sung test mới cho tính năng/sửa lỗi mới).
- [ ] `swift build -c release` biên dịch sạch không lỗi.
- [ ] Đã kiểm tra giao diện trên cả **Light Mode** và **Dark Mode** nếu có thay đổi UI.
- [ ] Mô tả rõ thay đổi, đính kèm ảnh chụp màn hình trước/sau nếu thay đổi giao diện.
