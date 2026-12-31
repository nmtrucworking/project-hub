# ProjectHub — Ứng dụng Desktop Quản trị Dự án Native macOS

**ProjectHub** được xây dựng thuần bằng **SwiftUI + AppKit + SQLite3** nhằm giải quyết sự phân mảnh của Notion: mỗi dự án là một **Command Center** tập trung toàn bộ công việc, shortlink Finder, nút mở ứng dụng macOS, tài liệu OneDrive / Google Drive, lịch họp Google Calendar và báo cáo PDF/Markdown/CSV.

## Tính năng nổi bật
- **Local-First SQLite (`~/Library/Application Support/ProjectHub/projecthub.sqlite`)**: Mở tức thì, hoạt động offline 100%, hỗ trợ hot-backup 1 click thẳng vào `~/Library/CloudStorage/OneDrive-Personal/ProjectHub-Backups/`.
- **Finder Shortlinks bền vững**: Kéo-thả trực tiếp thư mục hoặc file từ Finder vào dự án. Sử dụng macOS Bookmark Data nên đổi tên hoặc di chuyển file vẫn mở được. Hỗ trợ *Mở trực tiếp*, *Hiện trong Finder*, *Mở Terminal tại đây*, *Copy đường dẫn*.
- **App Launcher Dock & "Mở bộ công cụ" 1-click**: Gắn nút mở các ứng dụng macOS (Excel, Word, Blender, Android Studio, Chrome, Terminal...) kèm icon thật của ứng dụng, có thể mở kèm thư mục/file cụ thể hoặc chạy lệnh Terminal. Bấm **Mở bộ công cụ** để khởi chạy đồng loạt các ứng dụng và folder đã đánh dấu tia sét.
- **Quản lý Công việc tập trung**: Chuyển nhanh giữa bảng **Kanban** kéo-thả và **Danh sách**, theo dõi giờ dự kiến/thực tế, mốc Milestone và ghi chú nhanh Markdown.
- **Báo cáo tức thì**: Biểu đồ **Swift Charts**, xem trước bản in **PDF** ngay trong app, xuất **PDF vector**, **Markdown (.md)** và **CSV (UTF-8 BOM mở chuẩn tiếng Việt trong Excel)**, hoặc tải thẳng PDF lên OneDrive.
- **Tích hợp Cloud OAuth2 PKCE + macOS Keychain**:
  - **Microsoft OneDrive (Ưu tiên)**: Dùng ngay OneDrive cục bộ (`OneDrive-Personal`) không cần API key, đồng thời hỗ trợ đầy đủ Microsoft Graph API để duyệt file đám mây và tải backup/báo cáo.
  - **Google Calendar & Google Drive**: Đăng nhập OAuth2 PKCE an toàn qua `127.0.0.1`, đồng bộ lịch họp, đẩy deadline lên Google Calendar và duyệt/backup lên Google Drive. Hỗ trợ thêm **Apple Calendar (EventKit)** không cần API key.
- **Phím tắt hữu ích**:
  - `⌘K`: Mở Command Palette (nhảy nhanh dự án, mở thẳng folder Finder hoặc bật App)
  - `⌘N`: Tạo dự án mới
  - `⌘⇧B`: Sao lưu nhanh SQLite vào OneDrive
  - `⌘⇧E`: Xuất báo cáo PDF tổng hợp

## Build & Chạy ứng dụng

```bash
# Chạy unit tests
swift run ProjectHubTestRunner

# Build release và đóng gói thành ProjectHub.app
chmod +x scripts/build-app.sh
./scripts/build-app.sh

# Mở ứng dụng
open build/ProjectHub.app
```

Để cài đặt lâu dài như ứng dụng macOS thông thường:
```bash
cp -R build/ProjectHub.app /Applications/
```
