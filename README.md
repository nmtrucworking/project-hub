<div align="center">

<img src="docs/assets/app-icon.png" alt="ProjectHub Icon" width="108" height="108" />

# ProjectHub

**Command Center Quản trị Dự án Native macOS — Local-First, Tức thì & Không phân mảnh**

*A native macOS project management command center crafted with SwiftUI, AppKit, and SQLite3 — unifying tasks, durable Finder bookmarks, 1-click app toolsets, Swift Charts, PDF reports, and Cloud Calendar/OneDrive workflows.*

<p>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/UI-SwiftUI%20%2B%20AppKit-2F66D0?style=flat-square" alt="SwiftUI + AppKit" />
  <img src="https://img.shields.io/badge/Storage-SQLite3%20WAL-003B57?style=flat-square&logo=sqlite&logoColor=white" alt="SQLite3 WAL" />
  <img src="https://img.shields.io/badge/Version-1.2.0-5B5CE6?style=flat-square" alt="Version 1.2.0" />
  <img src="https://img.shields.io/badge/Tests-14%2F14%20passing-1F8A65?style=flat-square" alt="14/14 Tests Passing" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-C97A18?style=flat-square" alt="MIT License" /></a>
</p>

<p>
  <a href="#tính-năng-nổi-bật">Tính năng</a> &nbsp;·&nbsp;
  <a href="#khám-phá-giao-diện">Ảnh màn hình</a> &nbsp;·&nbsp;
  <a href="#kiến-trúc-hệ-thống">Kiến trúc</a> &nbsp;·&nbsp;
  <a href="#phím-tắt-hệ-thống">Phím tắt</a> &nbsp;·&nbsp;
  <a href="#build--cài-đặt">Build &amp; Cài đặt</a> &nbsp;·&nbsp;
  <a href="CHANGELOG.md">Changelog</a>
</p>

<br />

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.png" />
  <source media="(prefers-color-scheme: light)" srcset="docs/assets/hero-light.png" />
  <img alt="ProjectHub — Native macOS Project Command Center" src="docs/assets/hero-light.png" width="100%" />
</picture>

<sub>Tự động chuyển đổi ảnh xem trước theo chế độ Sáng / Tối của GitHub · Giao diện chuẩn Apple HIG hỗ trợ cả Light Mode &amp; Dark Mode</sub>

</div>

---

## Tại sao chọn ProjectHub?

Các công cụ quản lý dự án nền web (như Notion, Jira hay hàng chục tab trình duyệt) thường bị tách rời hoàn toàn khỏi tệp dự án trong Finder và các ứng dụng bạn dùng hàng ngày trên máy Mac. **ProjectHub** giải quyết triệt để sự phân mảnh đó bằng cách biến mỗi dự án thành một **Command Center thuần macOS**:

| Tiêu chí | Công cụ nền Web / Electron | **ProjectHub (Native macOS)** |
| :--- | :--- | :--- |
| **Tốc độ & Tài nguyên** | Tải trình duyệt nặng, phụ thuộc mạng | **SwiftUI + AppKit + SQLite3** — mở tức thì, mượt 120Hz |
| **Khả năng Offline** | Hạn chế hoặc không đồng bộ ổn định | **Local-First 100%** — toàn bộ dữ liệu nằm trên máy Mac |
| **Tệp & Ứng dụng macOS** | Chỉ gắn được link web, không mở được app/folder cục bộ | **Finder Bookmark bền vững** + **Mở bộ công cụ 1-click (`⌘⇧L`)** |
| **Báo cáo & Biểu đồ** | Cần plugin trả phí hoặc copy thủ công | **Swift Charts** tích hợp + xuất **PDF Vector / Markdown / CSV** |
| **Quyền riêng tư** | Dữ liệu lưu trên máy chủ bên thứ ba | **SQLite cục bộ + macOS Keychain + OAuth2 PKCE**, zero telemetry |

---

## Tính năng nổi bật

### 1. Project Command Center, Finder Shortlinks & App Launcher (`⌘⇧L`)
- **Finder Shortlinks bền vững:** Kéo-thả trực tiếp thư mục hoặc tệp từ Finder vào dự án. Lưu bằng **macOS Bookmark Data** nên kể cả khi bạn đổi tên hoặc di chuyển thư mục, shortlink vẫn mở chính xác. Hỗ trợ *Mở trực tiếp*, *Mở bằng ứng dụng chỉ định*, *Hiện trong Finder*, *Mở Terminal tại đây*, *Copy đường dẫn* và *Tạo nhanh thư mục dự án*.
- **App Launcher Dock & "Mở bộ công cụ" 1-click:** Gắn nút khởi chạy mọi ứng dụng macOS (Terminal, Xcode, Android Studio, Excel, Word, Blender, Chrome, Obsidian...) kèm icon thật lấy từ `NSWorkspace`, hỗ trợ mở kèm tệp/thư mục mục tiêu hoặc chạy lệnh Terminal. Bấm **`⌘⇧L`** để mở đồng loạt toàn bộ ứng dụng và thư mục đã đánh dấu tia sét (`⚡`).
- **Kéo-thả & Dán thông minh (`⌘⇧V`):** Kéo-thả hoặc dán trực tiếp từ Clipboard vào dự án — ProjectHub tự động phân loại: tệp `.app` → **App Launcher**, thư mục/tệp → **Finder Shortlink**, đường dẫn web (Figma, GitHub, Google Docs/Sheets, OneDrive, Notion) → **Cloud Link** kèm tiêu đề thông minh.
- **Logo Dự án tùy chỉnh & Mẫu dự án (Templates):** Tải hoặc dán ảnh logo riêng cho từng dự án (tự căn lề aspect-fit sắc nét trên Sidebar & Header), tạo dự án từ 5 mẫu dựng sẵn (*Phần mềm, Vận hành, Thiết kế, Nghiên cứu, Trống*) hoặc **Nhân bản dự án** 1-click.

### 2. Quản trị Công việc Thông minh — Kanban, Checklist, Shorthand & Bấm giờ
- **Góc làm việc "Việc của tôi" (`⌘2`):** Gom toàn bộ đầu việc từ mọi dự án với bộ lọc tức thì (*Đang mở, Quá hạn, Hôm nay & 7 ngày, Ưu tiên cao, Hoàn thành*) và sắp xếp theo hạn chót, ưu tiên, dự án hoặc giờ dự kiến.
- **Bảng Kanban kéo-thả & Danh sách:** 4 cột trạng thái (*Cần làm · Đang làm · Chờ duyệt · Hoàn thành*), hỗ trợ **Checklist / Việc con (Subtasks)**, lọc theo từ khóa/ưu tiên và giữ lại việc vừa tick tại chỗ để hoàn tác nhanh.
- **Nhập việc tốc ký (Smart Quick-Task Shorthand):** Gõ tự nhiên theo phong cách Linear / Todoist ngay trên thanh thêm nhanh, không cần mở hộp thoại:

| Cú pháp tốc ký | Ý nghĩa | Ví dụ |
| :--- | :--- | :--- |
| `!khẩn` · `!cao` · `!tb` · `!thấp` · `!!!` | Mức độ ưu tiên | `Fix lỗi thanh toán !khẩn` |
| `@nay` · `@mai` · `@+3d` · `@tuan` · `@25/06` | Ngày đến hạn | `Gửi báo cáo Q2 @mai` |
| `#TênThẻ` | Gắn thẻ phân loại (tự tô màu) | `Thiết kế onboarding #Design #UI` |
| `~2h` · `~1.5h` · `~45m` | Ước lượng thời gian | `Viết unit test ~1.5h` |

- **Đồng hồ bấm giờ trực tiếp (Live Task Timer):** Bấm giờ ngay trên từng đầu việc — hiển thị đồng bộ trên **Toolbar** lẫn **macOS Menu Bar**, hỗ trợ tạm dừng và tự động cộng dồn vào `actualHours` khi hoàn tất.

### 3. Báo cáo Điều hành, Biểu đồ Swift Charts & Xuất PDF Vector
- **Phân tích trực quan bằng Swift Charts:** Biểu đồ phân bổ trạng thái công việc, so sánh giờ dự kiến vs thực tế theo từng dự án, thanh tiến độ tổng hợp và danh sách cảnh báo quá hạn.
- **Xem trước bản in PDF tức thì & Đa định dạng xuất:** Xuất **PDF Vector** chuẩn in ấn (kèm biểu đồ tiến độ, checklist, giờ làm, nhận xét điều hành và chữ ký + ảnh đại diện người lập), **Markdown (`.md`)**, **CSV Excel (UTF-8 BOM)**, copy **Tóm tắt tuần nhanh** gửi Email/Slack hoặc đẩy thẳng PDF lên **OneDrive**.

### 4. Hồ sơ Cá nhân & Hệ thống 8 Chủ đề Không gian làm việc (`⌘,`)
- **8 Chủ đề bề mặt thích ứng Light & Dark:** *macOS Chuẩn, Phủ sắc Accent, Giấy ấm (Warm Paper), Bắc Âu (Nordic), Rừng sương (Botanical), Đêm ngân hà (Midnight), Thạch anh (Rose Quartz)* và *Tự pha màu nền (Custom Surface)* tự động tính toán độ tương phản chuẩn **WCAG 2.1**.
- **Chọn màu tự do (Unrestricted Color Studio):** Hỗ trợ theo màu Accent macOS, bảng màu tuyển chọn, **bánh xe màu & ống hút màu màn hình macOS**, nhập mã `#Hex`, lưu màu dùng gần đây, 3 cấp độ phủ sắc độ (*Nhẹ nhàng / Cân bằng / Sinh động*) và tô màu tự động ổn định cho thẻ phân loại.
- **Avatar Studio 4 chế độ:** Tải ảnh / kéo-thả / dán Clipboard (tự cắt vuông 256×256 gọn nhẹ và lưu cùng SQLite & JSON Snapshot), **Chữ viết tắt tự động**, **Emoji**, hoặc **SF Symbol**, kèm trạng thái tập trung nhanh (`🚀 Đang Deep Work`).

### 5. macOS Menu Bar Quick Hub, Lịch hợp nhất & Tích hợp Cloud
- **Menu Bar Quick Hub:** Truy cập tức thì từ thanh menu macOS khi đang làm việc ở bất kỳ ứng dụng nào — điều khiển đồng hồ bấm giờ, ghi nhanh công việc, đánh dấu hoàn thành việc khẩn và kích hoạt **Mở bộ công cụ** theo từng dự án.
- **Lịch & Deadline (`⌘3`):** Đồng bộ hai chiều với **Google Calendar (OAuth2 PKCE)** và **Apple Calendar (EventKit)** không cần API key; đẩy deadline công việc & cột mốc (Milestone) trực tiếp lên lịch.
- **Microsoft OneDrive & Google Drive:** Nhận diện tự động thư mục `OneDrive-Personal` cục bộ không cần cấu hình, đồng thời hỗ trợ Microsoft Graph API & Google Drive API qua **OAuth2 PKCE + macOS Keychain**.
- **Sao lưu Local-First & Kiểm tra Cập nhật tích hợp:** Tự động sao lưu SQLite mỗi 12 giờ kèm dọn bản cũ thông minh, khôi phục 1-click có **SafetyBackup**, xuất/nhập **JSON Snapshot**, và tự động kiểm tra bản phát hành mới trên **GitHub Releases** hoặc bản build `.app` mới trên ổ đĩa với khởi động lại 1-click.

---

## Khám phá Giao diện

### Command Center Dự án — App Launcher, Finder Shortlinks & Ghi chú Markdown
<p align="center">
  <img src="docs/assets/screenshot-project-cockpit.png" alt="ProjectHub — Project Command Center Cockpit" width="100%" />
</p>

### Bảng Kanban kéo-thả (Dark Mode · Nordic Theme) & Thẻ màu tự động
<p align="center">
  <img src="docs/assets/screenshot-kanban-tasks.png" alt="ProjectHub — Dark Mode Kanban Board" width="100%" />
</p>

### Báo cáo Điều hành, Phân tích Swift Charts & Xuất PDF / OneDrive
<p align="center">
  <img src="docs/assets/screenshot-reports-charts.png" alt="ProjectHub — Swift Charts Analytics & Reports" width="100%" />
</p>

### Hồ sơ & Studio 8 Chủ đề Không gian làm việc thích ứng
<p align="center">
  <img src="docs/assets/screenshot-themes-profile.png" alt="ProjectHub — Workspace Theme Studio & Personalization" width="100%" />
</p>

### Lịch hợp nhất (Google / Apple Calendar) & macOS Menu Bar Quick Hub
<p align="center">
  <img src="docs/assets/screenshot-menubar-calendar.png" alt="ProjectHub — Calendar Hub & macOS Menu Bar Quick Hub" width="100%" />
</p>

---

## Kiến trúc Hệ thống

ProjectHub tách bạch hoàn toàn lớp giao diện **SwiftUI + AppKit** khỏi lõi nghiệp vụ **`ProjectHubCore`** để đảm bảo tốc độ phản hồi tức thì và khả năng kiểm thử tự động toàn diện:

```mermaid
flowchart LR
    subgraph UI["ProjectHub.app (SwiftUI + AppKit)"]
        Main["MainSplitView & Command Palette"]
        Views["Dashboard · Cockpit · Kanban · Calendar · Reports · Theme Studio"]
        Menu["MenuBarExtra Quick Hub"]
    end

    subgraph State["State & Zero-Lag Cache"]
        Store["AppStore (@Observable · O(1) Indices)"]
        Cache["SharedIconCache · SharedProjectLogoCache · SystemCache"]
    end

    subgraph Core["ProjectHubCore (Testable Swift Library)"]
        DB["SQLiteDatabase (WAL · Hot Backup · JSON Snapshot)"]
        Bridge["MacOSBridge (Bookmarks · NSWorkspace · AppleScript)"]
        Parser["SmartInputParser (QuickTask · URL Classifier · CodeGen)"]
        Reports["ReportGenerator (PDFKit Vector · Markdown · CSV)"]
        Cloud["OAuthPKCEService · KeychainService · OneDrive · Google"]
        Update["UpdateService (GitHub Releases SemVer · Local Bundle)"]
    end

    subgraph System["macOS & Cloud Ecosystem"]
        Local["SQLite3 · macOS Keychain · Finder · EventKit"]
        Remote["Microsoft Graph · Google APIs · GitHub Releases"]
    end

    Main --> Store
    Views --> Store
    Menu --> Store
    Store --> Cache
    Store --> DB
    Store --> Bridge
    Store --> Parser
    Store --> Reports
    Store --> Cloud
    Store --> Update
    DB --> Local
    Bridge --> Local
    Cloud --> Local
    Cloud --> Remote
    Update --> Remote
```

---

## Phím tắt Hệ thống

| Phím tắt | Chức năng |
| :---: | :--- |
| <kbd>⌘</kbd> <kbd>K</kbd> | Mở **Command Palette** (nhảy nhanh dự án, điều hướng, mở bộ công cụ, mở Finder, chạy App) |
| <kbd>⌘</kbd> <kbd>1</kbd> – <kbd>⌘</kbd> <kbd>6</kbd> | Chuyển nhanh: *Tổng quan · Việc của tôi · Lịch · Báo cáo · Tích hợp · Hồ sơ* |
| <kbd>⌘</kbd> <kbd>,</kbd> | Mở nhanh **Hồ sơ & Cá nhân hóa** |
| <kbd>⌘</kbd> <kbd>N</kbd> | Tạo dự án mới (hỗ trợ Templates & tự gợi ý mã dự án) |
| <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>T</kbd> | Tạo nhanh công việc vào bất kỳ dự án nào (hỗ trợ cú pháp tốc ký) |
| <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>L</kbd> | **Mở bộ công cụ** của dự án đang chọn (khởi chạy đồng loạt App & Finder) |
| <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>V</kbd> | **Dán thông minh** tệp, ứng dụng `.app` hoặc URL từ Clipboard vào dự án |
| <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>B</kbd> | Sao lưu nóng SQLite tức thì (kèm dọn bản cũ tự động) |
| <kbd>⌘</kbd> <kbd>⇧</kbd> <kbd>E</kbd> | Xuất báo cáo PDF tổng hợp |

---

## Build & Cài đặt

### Yêu cầu hệ thống
- **macOS 14.0 (Sonoma)** trở lên (Apple Silicon hoặc Intel)
- **Swift 6.0+** (Xcode 16+ hoặc Xcode Command Line Tools)

### Chạy kiểm thử, đóng gói `.app` & cài đặt

```bash
# 1. Clone repository
git clone https://github.com/nmtrucworking/project-hub.git
cd project-hub

# 2. Chạy toàn bộ 14 bộ kiểm thử tự động (ProjectHubCore)
swift run ProjectHubTestRunner

# 3. Build bản Release và đóng gói thành ProjectHub.app (kèm icon .icns & ad-hoc codesign)
chmod +x scripts/build-app.sh
./scripts/build-app.sh

# 4. Mở ứng dụng ngay
open build/ProjectHub.app
```

Để cài đặt sử dụng lâu dài như ứng dụng macOS chuẩn:

```bash
cp -R build/ProjectHub.app /Applications/
```

<details>
<summary><strong>Cấu hình tùy chọn cho OneDrive Cloud API &amp; Google Calendar / Drive (OAuth2 PKCE)</strong></summary>

<br />

ProjectHub hoạt động **đầy đủ ngay khi mở lần đầu** mà không cần API key (dùng SQLite cục bộ, Finder, App Launcher, OneDrive cục bộ và Apple Calendar qua EventKit). Nếu muốn bật thêm duyệt file đám mây Microsoft Graph hoặc đồng bộ hai chiều Google Calendar/Drive:

1. Mở mục **Tích hợp & Sao lưu (`⌘5`)** trong ứng dụng.
2. **Microsoft OneDrive Cloud:** Tạo App Registration trong Azure Portal với Redirect URI `http://127.0.0.1` (Mobile and desktop applications), nhập `Client ID` và đăng nhập qua OAuth2 PKCE.
3. **Google Calendar & Drive:** Tạo Desktop OAuth Client trong Google Cloud Console (bật Google Calendar API & Google Drive API), nhập `Client ID` (và `Client Secret` nếu cần) rồi kết nối an toàn qua loopback `127.0.0.1`.
4. Toàn bộ Access/Refresh Token được lưu mã hóa trong **macOS Keychain**.

</details>

---

## Dữ liệu, Bảo mật & Đóng góp

- **Cơ sở dữ liệu cục bộ:** `~/Library/Application Support/ProjectHub/projecthub.sqlite` (chế độ SQLite WAL)
- **Bảo mật & Quyền riêng tư:** Xem chi tiết tại [SECURITY.md](SECURITY.md)
- **Đóng góp mã nguồn:** Xem quy trình phát triển và quy chuẩn PR tại [CONTRIBUTING.md](CONTRIBUTING.md)
- **Lịch sử phiên bản:** Xem chi tiết các bản phát hành tại [CHANGELOG.md](CHANGELOG.md)

---

<div align="center">

Phát hành theo giấy phép **[MIT License](LICENSE)** · Xây dựng với tâm huyết cho trải nghiệm macOS bản địa bởi **[@nmtrucworking](https://github.com/nmtrucworking)**.

</div>
