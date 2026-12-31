# Changelog

Tất cả các thay đổi đáng chú ý của **ProjectHub** đều được ghi nhận tại đây theo chuẩn [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) và [Semantic Versioning](https://semver.org/).

## [1.2.0] - 2026-12-31

### Tính năng mới (Added)
- **Hệ thống Chủ đề Không gian làm việc & Chọn màu tự do (Unrestricted Color System):**
  - 8 chủ đề bề mặt thích ứng hoàn toàn cho cả Light & Dark Mode (*macOS Native, Tinted, Warm Paper, Nordic, Botanical, Midnight, Rose Quartz, Custom Surface*).
  - Bảng chọn màu tự do tích hợp bánh xe màu macOS, ống hút màu màn hình (Eyedropper), nhập mã `#Hex`, lưu màu dùng gần đây và cân bằng tương phản WCAG 2.1 tự động.
  - 3 mức độ phủ sắc độ (*Nhẹ nhàng / Cân bằng / Sinh động*) và tô màu tự động ổn định cho thẻ phân loại (`TagPill`).
- **Tạo việc thông minh (Smart Quick-Task Shorthand):** Hỗ trợ cú pháp tốc ký ngay trong ô nhập việc (`!khẩn`, `!cao`, `@nay`, `@mai`, `@+3d`, `@25/06`, `#Tag`, `~1.5h`) tương tự Linear / Todoist.
- **Kéo-thả & Dán thông minh (`⌘⇧V`):** Kéo-thả hoặc dán trực tiếp ứng dụng `.app`, thư mục/tệp Finder hay URL (Figma, GitHub, Google Docs/Sheets, OneDrive, Notion) vào dự án để tự động phân loại và gắn tiêu đề.
- **Logo Dự án tùy chỉnh (SQLite v4):** Hỗ trợ tải/dán ảnh logo riêng cho từng dự án (tự động căn lề aspect-fit sắc nét), hiển thị đồng bộ trên Sidebar, Header và menu ngữ cảnh.
- **Hồ sơ & Cá nhân hóa Người dùng (`⌘,`):** Studio ảnh đại diện 4 chế độ (*Ảnh từ máy/Clipboard, Chữ viết tắt tự động, Emoji, SF Symbol*), trạng thái làm việc nhanh, tùy biến lời chào Tổng quan và tự động ký tên + avatar tác giả trên báo cáo PDF/Markdown.
- **Trình kiểm tra cập nhật tích hợp (`UpdateService`):** Tự động phát hiện bản phát hành mới từ GitHub Releases (SemVer) lẫn bản build `.app` cục bộ mới hơn trên ổ đĩa, kèm thông báo macOS Notification Center và khởi động lại 1-click.
- **macOS Menu Bar Quick Hub:** Truy cập nhanh đồng hồ bấm giờ trực tiếp, ghi nhanh công việc, hoàn thành việc khẩn cấp và khởi chạy bộ công cụ dự án từ thanh menu hệ thống.
- **Quản lý công việc nâng cao:** Trang **Việc của tôi (`⌘2`)**, **Checklist / Việc con (Subtasks)**, **Đồng hồ bấm giờ trực tiếp (Live Task Timer)**, **Mẫu dự án (Templates)** và **Nhân bản dự án** 1-click.

### Cải tiến (Changed & Performance)
- Tái cấu trúc `AppStore` với bộ chỉ mục O(1) (`projectsById`, `tasksByProject`, `metricsByProject`, `subtasksByTask`), bộ đệm icon nền `SharedIconCache` và `SharedProjectLogoCache` giúp cuộn danh sách và chuyển tab tức thì.
- Nâng cấp `ReportGenerator` hỗ trợ biểu đồ **Swift Charts**, xem trước PDF bất đồng bộ, tiến độ checklist, giờ thực tế/dự kiến, thông tin tác giả và tạo **Tóm tắt tuần nhanh**.
- Mở rộng bộ kiểm thử tự động `ProjectHubTestRunner` lên **14/14 test suites** bao phủ toàn bộ Core.

## [1.0.0] - 2026-12-31

### Tính năng nền tảng (Initial Release)
- Ra mắt ứng dụng Desktop Native macOS thuần **SwiftUI + AppKit + SQLite3**.
- Trung tâm điều khiển dự án (Command Center) với bảng Kanban/Danh sách, Mốc quan trọng (Milestones) và Ghi chú Markdown.
- **Finder Shortlinks** bền vững dựa trên macOS Bookmark Data và **App Launcher Dock** kèm nút **Mở bộ công cụ (`⌘⇧L`)**.
- Tích hợp **Microsoft OneDrive** (cục bộ & Graph API), **Google Calendar / Google Drive** (OAuth2 PKCE + Keychain) và **Apple Calendar (EventKit)**.
- Xuất báo cáo PDF vector, Markdown, CSV Excel và sao lưu/khôi phục SQLite 1-click.
