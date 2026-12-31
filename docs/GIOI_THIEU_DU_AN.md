<p align="center">
  <img src="assets/app-icon.png" width="128" alt="ProjectHub icon" />
</p>

<h1 align="center">ProjectHub</h1>
<p align="center"><b>Ứng dụng quản trị dự án native cho macOS. Mỗi dự án là một "Command Center"</b></p>
<p align="center">SwiftUI · AppKit · SQLite3 · Swift Charts · PDFKit · EventKit · OAuth2 PKCE · Keychain</p>

---

## Mục lục

1. [Tổng quan](#1-tổng-quan)
2. [Vấn đề & Giải pháp](#2-vấn-đề--giải-pháp)
3. [Tính năng chi tiết](#3-tính-năng-chi-tiết)
4. [Kiến trúc hệ thống](#4-kiến-trúc-hệ-thống)
5. [Cấu trúc mã nguồn](#5-cấu-trúc-mã-nguồn)
6. [Mô hình dữ liệu & Cơ sở dữ liệu](#6-mô-hình-dữ-liệu--cơ-sở-dữ-liệu)
7. [Các dịch vụ lõi](#7-các-dịch-vụ-lõi)
8. [Giao diện & Design System](#8-giao-diện--design-system)
9. [Bảo mật & Quyền riêng tư](#9-bảo-mật--quyền-riêng-tư)
10. [Kiểm thử](#10-kiểm-thử)
11. [Build, đóng gói & cài đặt](#11-build-đóng-gói--cài-đặt)
12. [Phím tắt](#12-phím-tắt)
13. [Thông số kỹ thuật](#13-thông-số-kỹ-thuật)
14. [Hướng phát triển](#14-hướng-phát-triển)

---

## 1. Tổng quan

**ProjectHub** là ứng dụng desktop native cho macOS 14+ (Sonoma trở lên), viết hoàn toàn bằng **Swift**. Ứng dụng không dùng Electron, không dùng web view và không phụ thuộc thư viện bên thứ ba. Toàn bộ dữ liệu nằm trên máy (**local-first**) trong một file SQLite. Ứng dụng chạy offline hoàn toàn và chỉ kết nối mạng khi người dùng tự bật tích hợp đám mây (OneDrive, Google).

| Hạng mục | Giá trị |
|---|---|
| Tên ứng dụng | ProjectHub |
| Bundle ID | `com.projecthub.macos` |
| Phiên bản | 1.2.0 (build 2) |
| Nền tảng | macOS 14.0+ (Apple Silicon & Intel) |
| Ngôn ngữ giao diện | Tiếng Việt |
| Ngôn ngữ lập trình | Swift 6 (Swift Package Manager, swift-tools-version 6.0) |
| Quy mô mã nguồn | ~23.000 dòng Swift, 30+ file |
| Phụ thuộc ngoài | **Không có** (chỉ dùng framework hệ thống của Apple) |

---

## 2. Vấn đề & Giải pháp

### Vấn đề
Khi quản lý dự án bằng Notion hay các công cụ web, thông tin bị **phân mảnh**:
- Công việc nằm ở Notion, file nằm rải rác trong Finder và OneDrive, lịch họp nằm ở Google Calendar.
- Mỗi lần bắt đầu làm việc phải mở thủ công từng ứng dụng (Excel, Blender, Android Studio, Terminal…) và từng thư mục.
- Ứng dụng web khởi động chậm, phụ thuộc mạng, không tận dụng được hệ điều hành (Finder, Dock, Menu Bar, Keychain).

### Giải pháp
ProjectHub gom mọi thứ của một dự án về **một màn hình điều khiển duy nhất**:

```mermaid
flowchart LR
    P["Dự án (Command Center)"]
    P --> T["Công việc, Kanban, Checklist, Bấm giờ"]
    P --> F["Shortlink Finder (Bookmark bền vững)"]
    P --> A["Nút mở App macOS / Web / Lệnh Terminal"]
    P --> C["Tài liệu OneDrive / Google Drive"]
    P --> E["Lịch họp Google / Apple Calendar"]
    P --> M["Mốc Milestone"]
    P --> R["Báo cáo PDF / Markdown / CSV"]
```

---

## 3. Tính năng chi tiết

### 3.1. Điều hướng chính (Sidebar)
| Phím tắt | Mục | Mô tả |
|---|---|---|
| `⌘1` | **Tổng quan (Dashboard)** | Lời chào cá nhân hóa, số liệu toàn workspace, việc quá hạn, dự án đang chạy |
| `⌘2` | **Việc của tôi** | Gom toàn bộ công việc của mọi dự án, có bộ lọc thông minh |
| `⌘3` | **Lịch** | Lịch hợp nhất: nội bộ, Google Calendar và Apple Calendar |
| `⌘4` | **Báo cáo** | Biểu đồ Swift Charts, xem trước và xuất PDF/MD/CSV |
| `⌘5` | **Tích hợp** | Kết nối OneDrive, Google Drive và Calendar |
| `⌘6` / `⌘,` | **Hồ sơ & Cá nhân hóa** | Avatar, thông tin cá nhân, giao diện, workspace |
| — | **Danh sách dự án** | Mở trang Command Center của từng dự án |

### 3.2. Trang dự án (Command Center): 4 tab
| Tab | Nội dung |
|---|---|
| **Tổng quan** | Tiến độ, số liệu, milestone, sự kiện sắp tới, App Launcher Dock, ghi chú Markdown |
| **Công việc** | Kanban kéo-thả hoặc dạng Danh sách, lọc theo ưu tiên, sắp xếp, checklist con |
| **Finder & Cloud** | Shortlink thư mục/tệp Finder, liên kết OneDrive / Google Drive / Web |
| **Báo cáo** | Báo cáo riêng cho dự án |

### 3.3. Quản lý dự án
- **5 trạng thái:** Lên kế hoạch · Đang thực hiện · Tạm dừng · Hoàn thành · Lưu trữ.
- **Mẫu dự án (Templates):**
  - *Trống*: không tạo sẵn gì.
  - *Phát triển Phần mềm*: quy trình Spec → Build → QA → Release.
  - *Vận hành & Báo cáo*: checklist tổng hợp số liệu, làm slide, phê duyệt.
  - *Thiết kế & Nội dung*: quy trình Brief → Concept → Review → Bàn giao.
  - *Nghiên cứu & Kế hoạch*: khung khảo sát, phân tích, đề xuất.
- **Nhân bản dự án** 1-click, **mã dự án tự sinh** (`SmartProjectCodeGenerator`), **logo dự án** riêng, màu nhận diện.
- **Ghi chú Markdown** có xem trước và mẫu chèn nhanh (Biên bản họp, Báo cáo tuần, Brief).
- **Nhật ký hoạt động (Activity Log)** ghi lại mọi thay đổi.

### 3.4. Công việc (Tasks)
- **4 trạng thái:** Cần làm · Đang làm · Chờ duyệt · Hoàn thành.
- **4 mức ưu tiên:** Thấp · Trung bình · Cao · Khẩn cấp.
- Hạn chót, tag, người phụ trách, **giờ dự kiến** và **giờ thực tế** (`actualHours`).
- **Checklist / Việc con (Subtasks)**, có thanh tiến độ hiển thị ngay trên thẻ.
- **Live Task Timer:** bấm giờ trên từng việc. Đồng hồ hiển thị trên Toolbar và Menu Bar, khi dừng sẽ tự cộng vào giờ thực tế.
- **Nhập nhanh bằng ngôn ngữ tự nhiên** (`QuickTaskParser`), ví dụ:

  ```
  Gửi báo cáo quý cho sếp !khẩn @mai #BaoCao ~2h
  ```
  | Cú pháp | Ý nghĩa | Ví dụ |
  |---|---|---|
  | `!` | Mức ưu tiên | `!khẩn` `!urgent` `!!!` · `!cao` `!!` · `!tb` · `!thấp` |
  | `@` | Hạn chót | `@nay` `@mai` `@tuan` `@+3` `@15/02` |
  | `#` | Tag | `#BaoCao` |
  | `~` | Ước lượng thời gian | `~2h` `~1.5h` `~45m` |

- **Việc của tôi:** bộ lọc *Đang mở, Quá hạn, Hôm nay & 7 ngày, Ưu tiên cao, Hoàn thành* và nhiều kiểu sắp xếp.

### 3.5. Finder Shortlinks
- Kéo-thả thư mục hoặc tệp từ Finder vào dự án.
- Dùng **macOS Bookmark Data**, nên khi tệp bị đổi tên hay di chuyển, shortlink vẫn mở được.
- Thao tác: *Mở trực tiếp*, *Mở bằng ứng dụng chỉ định*, *Hiện trong Finder*, *Mở Terminal tại đây*, *Copy đường dẫn*, *Lọc theo nhóm*, *Tạo nhanh thư mục dự án*.
- Phân loại: Thư mục Finder · Tệp Finder · OneDrive Local.

### 3.6. App Launcher Dock & "Mở bộ công cụ"
- Có 3 loại launcher: **Ứng dụng macOS** (hiện icon thật của app), **Liên kết Web**, **Lệnh Terminal**.
- Launcher có thể mở kèm một thư mục hoặc tệp cụ thể.
- Đánh dấu ⚡ cho các mục cần mở cùng lúc, rồi bấm **Mở bộ công cụ (`⌘⇧L`)** để khởi chạy tất cả bằng 1 click.

### 3.7. Tài liệu đám mây (Cloud Links)
- Nhà cung cấp: OneDrive · Google Drive · Web · Notion (để chuyển dữ liệu cũ sang).
- **SmartURLClassifier** tự nhận diện URL dán vào (`onedrive.live.com`, `1drv.ms`, `sharepoint.com`, `drive.google.com`…) và gán đúng loại.

### 3.8. Lịch & Milestone
- Lịch nội bộ, **Google Calendar** (OAuth) và **Apple Calendar** (EventKit, không cần API key).
- Gắn sự kiện lịch vào dự án, đẩy deadline công việc và milestone lên Google hoặc Apple Calendar.
- Thanh tạo nhanh milestone và sự kiện ngay trong trang dự án.

### 3.9. Báo cáo & Phân tích
- **Swift Charts:** phân bổ trạng thái, giờ dự kiến so với thực tế, tiến độ dự án, cảnh báo quá hạn.
- **Xem trước PDF** ngay trong app (PDFKit).
- Định dạng xuất:
  - **PDF vector**: đủ cột giờ và tiến độ checklist, tùy chọn chữ ký và ảnh đại diện người lập (`⌘⇧E`).
  - **Markdown (.md)**.
  - **CSV**: mở được bằng Excel.
  - **Tóm tắt tuần nhanh**: copy vào clipboard.
  - **Tải PDF thẳng lên OneDrive**.

### 3.10. macOS Menu Bar Quick Hub
Truy cập từ thanh menu dù đang ở ứng dụng nào:
- Xem và dừng đồng hồ bấm giờ.
- Ghi nhanh công việc mới.
- Đánh dấu hoàn thành việc khẩn cấp.
- Kích hoạt *Mở bộ công cụ* cho từng dự án.

### 3.11. Command Palette (`⌘K`)
Tìm và nhảy nhanh tới dự án, chuyển màn hình, mở bộ công cụ, mở thư mục Finder hoặc bật ứng dụng.

### 3.12. Hồ sơ & Cá nhân hóa
- **Avatar Studio** có 4 chế độ:
  1. Ảnh: tải từ máy, kéo-thả hoặc dán từ Clipboard. Ảnh được tự cắt vuông và nén nhẹ.
  2. Chữ viết tắt tự động.
  3. Emoji.
  4. Biểu tượng SF Symbol kèm bảng màu nền.
- Thông tin cá nhân: tên, chức danh, nhóm/công ty, email (đồng bộ 1-click từ tài khoản Google hoặc OneDrive), châm ngôn tập trung.
- **Trạng thái nhanh:** đổi bằng chuột phải ở Sidebar.
- **Giao diện:** Sáng / Tối / Theo hệ thống, màu nhấn (Accent), theme màu workspace, độ rực màu (vibrancy).
- **Workspace:** tên workspace, kiểu lời chào (theo buổi, tùy chỉnh bằng `{name}`, hoặc tối giản), màn hình mở đầu, mẫu dự án mặc định, tự điền người phụ trách.

### 3.13. Sao lưu & Khôi phục
- **Tự động sao lưu mỗi 12 giờ**, tự dọn và chỉ giữ các bản gần nhất.
- Sao lưu nhanh thủ công bằng `⌘⇧B`, có thể chọn thư mục sao lưu tùy chỉnh.
- Khôi phục 1-click. App **tự tạo bản SafetyBackup** trước khi khôi phục.
- **Xuất / Nhập JSON Snapshot** để chuyển dữ liệu sang máy khác (kèm avatar và logo).

### 3.14. Kiểm tra cập nhật
`UpdateService` so sánh phiên bản theo SemVer với GitHub Releases. Nó cũng phát hiện khi có bản build mới trong `/Applications` hoặc thư mục `build/` (đọc trực tiếp `Info.plist` trên đĩa) để nhắc người dùng khởi động lại.

---

## 4. Kiến trúc hệ thống

Ứng dụng chia thành **3 target** trong Swift Package:

```mermaid
flowchart TB
    subgraph UI["ProjectHub (executable: SwiftUI + AppKit)"]
        App["ProjectHubApp: WindowGroup + MenuBarExtra"]
        Store["AppStore: @Observable state, 115+ actions"]
        Views["Views: Dashboard, Tasks, Calendar, Reports, Profile..."]
        Theme["Theme: DesignSystem, InlineControls"]
        Cache["SystemCache: icon & shortcut cache"]
    end
    subgraph Core["ProjectHubCore (library: logic, không phụ thuộc UI)"]
        Models["Models"]
        DB["SQLiteDatabase + migrations"]
        Seeder["SampleDataSeeder"]
        Services["Services: OAuth, Keychain, Google, OneDrive, MacOSBridge, Report, Update, SmartInput"]
    end
    Tests["ProjectHubTestRunner (executable)"]
    App --> Store --> DB
    Views --> Store
    Store --> Services
    Tests --> Core
    DB --> SQLite[("projecthub.sqlite")]
    Services --> Keychain[("macOS Keychain")]
    Services --> Cloud["Microsoft Graph / Google APIs"]
```

### Nguyên tắc thiết kế
- **Tách lớp rõ ràng:** `ProjectHubCore` chứa toàn bộ logic nghiệp vụ, không import SwiftUI, nên kiểm thử được độc lập.
- **Single source of truth:** `AppStore` là nơi duy nhất giữ trạng thái và điều phối mọi thao tác ghi xuống SQLite.
- **Local-first:** mọi thao tác đọc/ghi chạy trên SQLite cục bộ. Cloud chỉ là phần mở rộng tùy chọn.
- **Swift Concurrency:** các kiểu dữ liệu đều tuân thủ `Sendable`. Các tác vụ mạng chạy bất đồng bộ (`async/await`).
- **Hiệu năng:** cache icon ứng dụng và logo (`SharedIconCache`, `SharedProjectLogoCache`, `SystemCache`). Ghi chú được cập nhật từng phần (surgical update) và truy vấn việc quá hạn được tối ưu.

---

## 5. Cấu trúc mã nguồn

```
ProjectHub/
├── Package.swift                    # Khai báo SPM: 3 target, liên kết framework hệ thống
├── README.md                        # Giới thiệu ngắn
├── docs/
│   ├── GIOI_THIEU_DU_AN.md          # (file này)
│   └── assets/app-icon.png
├── scripts/
│   └── build-app.sh                 # Build release → đóng gói .app → sinh icon → codesign
└── Sources/
    ├── ProjectHubCore/              # ===== LÕI NGHIỆP VỤ =====
    │   ├── Models/Models.swift              (1645 dòng) Toàn bộ model & enum
    │   ├── Database/
    │   │   ├── SQLiteDatabase.swift         (1454) Wrapper SQLite3 C API, migrations, CRUD, backup
    │   │   └── SampleDataSeeder.swift       (272)  Dữ liệu mẫu cho lần chạy đầu
    │   └── Services/
    │       ├── OAuthPKCEService.swift       (348)  OAuth2 PKCE + loopback server 127.0.0.1
    │       ├── KeychainService.swift        (128)  Lưu token vào macOS Keychain
    │       ├── GoogleService.swift          (432)  Google Calendar/Drive + AppleCalendarService (EventKit)
    │       ├── OneDriveService.swift        (258)  Microsoft Graph API + OneDrive local
    │       ├── MacOSBridge.swift            (626)  Bookmark, mở app/file, Terminal, liệt kê app đã cài
    │       ├── ReportGenerator.swift        (552)  Xuất PDF vector, Markdown, CSV
    │       ├── SmartInputParser.swift       (349)  Phân tích nhập nhanh, phân loại URL, sinh mã dự án
    │       └── UpdateService.swift          (442)  Kiểm tra cập nhật (SemVer, GitHub, bundle cục bộ)
    │
    ├── ProjectHub/                  # ===== ỨNG DỤNG SWIFTUI =====
    │   ├── ProjectHubApp.swift              (177)  Entry point, cửa sổ, menu lệnh, Menu Bar
    │   ├── ScreenshotCapture.swift          (555)  Tự động chụp màn hình phục vụ tài liệu
    │   ├── State/
    │   │   ├── AppStore.swift               (2254) Trạng thái toàn cục & nghiệp vụ UI
    │   │   └── SystemCache.swift            (148)  Cache thông tin shortcut/icon
    │   ├── Theme/
    │   │   ├── DesignSystem.swift           (2107) Bảng màu, component dùng chung
    │   │   └── InlineControls.swift         (851)  Menu, chọn ưu tiên/ngày, Quick Input
    │   └── Views/
    │       ├── MainSplitView.swift          (1011) Sidebar + Command Palette
    │       ├── DashboardView.swift          (684)  Tổng quan
    │       ├── ProjectHubView.swift         (2120) Trang Command Center của dự án
    │       ├── ProjectSheets.swift          (2036) Các sheet tạo/sửa dự án, việc, shortcut...
    │       ├── AllTasksView.swift           (604)  Việc của tôi
    │       ├── CalendarHubView.swift        (775)  Lịch
    │       ├── ReportsView.swift            (415)  Báo cáo
    │       ├── IntegrationsView.swift       (580)  Tích hợp Cloud
    │       ├── UserProfileView.swift        (1248) Hồ sơ & cá nhân hóa
    │       ├── MenuBarHubView.swift         (320)  Menu Bar Quick Hub
    │       └── UpdateViews.swift            (220)  Giao diện thông báo cập nhật
    │
    └── ProjectHubTestRunner/
        └── TestRunner.swift                 (699)  Bộ kiểm thử tự viết (không cần XCTest)
```

---

## 6. Mô hình dữ liệu & Cơ sở dữ liệu

**Vị trí:** `~/Library/Application Support/ProjectHub/projecthub.sqlite`

Ứng dụng dùng trực tiếp **SQLite3 C API**, không qua ORM. Khóa ngoại có `ON DELETE CASCADE`, và schema được quản lý bằng **migration có đánh số phiên bản** (bảng `schema_migrations`, hiện tới v4).

```mermaid
erDiagram
    projects ||--o{ tasks : "có"
    projects ||--o{ milestones : "có"
    projects ||--o{ finder_shortcuts : "có"
    projects ||--o{ app_launchers : "có"
    projects ||--o{ cloud_links : "có"
    projects |o--o{ calendar_events : "gắn (SET NULL)"
    projects |o--o{ activity_logs : "ghi (SET NULL)"
    tasks ||--o{ task_subtasks : "có"

    projects {
        TEXT id PK
        TEXT name
        TEXT code
        TEXT status
        TEXT priority
        TEXT color_hex
        TEXT notes
        REAL due_date
        BLOB logo_data
    }
    tasks {
        TEXT id PK
        TEXT project_id FK
        TEXT title
        TEXT status
        TEXT priority
        TEXT tags
        REAL due_date
        REAL estimated_hours
        REAL actual_hours
    }
    task_subtasks {
        TEXT id PK
        TEXT task_id FK
        TEXT title
        INT is_completed
    }
    milestones {
        TEXT id PK
        TEXT project_id FK
        TEXT title
        REAL due_date
        INT is_completed
    }
    finder_shortcuts {
        TEXT id PK
        TEXT project_id FK
        TEXT label
        TEXT path
        BLOB bookmark_data
        INT auto_launch
    }
    app_launchers {
        TEXT id PK
        TEXT project_id FK
        TEXT kind
        TEXT app_path
        TEXT target_path
        INT auto_launch
    }
    cloud_links {
        TEXT id PK
        TEXT project_id FK
        TEXT provider
        TEXT title
        TEXT web_url
    }
    calendar_events {
        TEXT id PK
        TEXT project_id FK
        TEXT source
        TEXT external_id
        REAL start_date
        REAL end_date
    }
    activity_logs {
        TEXT id PK
        TEXT project_id FK
        TEXT action
        TEXT detail
    }
    app_settings {
        TEXT key PK
        TEXT value
    }
    user_profile {
        INT id PK
        TEXT profile_json
        BLOB avatar_data
    }
```

> [!NOTE]
> Sơ đồ chỉ liệt kê các cột tiêu biểu. Định nghĩa đầy đủ nằm trong [SQLiteDatabase.swift](../Sources/ProjectHubCore/Database/SQLiteDatabase.swift).

### Các enum nghiệp vụ chính
| Enum | Giá trị |
|---|---|
| `ProjectStatus` | planning, active, paused, completed, archived |
| `TaskStatus` | todo, inProgress, review, done |
| `PriorityLevel` | low, medium, high, urgent |
| `ShortcutKind` | folder, file, oneDriveLocal |
| `LauncherKind` | macApp, webURL, shellCommand |
| `CloudProvider` | oneDrive, googleDrive, web, notion |
| `CalendarSource` | local, googleCalendar, appleCalendar |
| `ProjectTemplate` | blank, software, operations, design, research |
| `UserAvatarKind` / `AppAppearanceMode` / `AppColorTheme` / `GreetingStyle` | Nhóm cá nhân hóa |

---

## 7. Các dịch vụ lõi

| Service | Vai trò |
|---|---|
| **SQLiteDatabase** | Mở/đóng DB, migrations, CRUD cho mọi bảng, backup/restore, JSON snapshot |
| **OAuthPKCEService** | Sinh cặp PKCE (verifier/challenge S256), mở trình duyệt, nhận mã qua **LoopbackCallbackServer** trên `127.0.0.1`, đổi token và làm mới token |
| **KeychainTokenStore** | Lưu `OAuthTokenBundle` an toàn trong macOS Keychain. Có `InMemoryTokenStore` dùng cho test |
| **GoogleService** | Google Calendar (đọc và tạo sự kiện), Google Drive (duyệt file), lấy email người dùng |
| **AppleCalendarService** | Đồng bộ với Apple Calendar qua EventKit |
| **OneDriveService** | Phát hiện thư mục `OneDrive-Personal` cục bộ, Microsoft Graph API (duyệt và upload file) |
| **MacOSBridge** | Tạo và phân giải Bookmark Data, mở file/app qua `NSWorkspace`, mở Terminal tại thư mục, chạy lệnh, liệt kê ứng dụng đã cài |
| **ReportGenerator** | Dựng PDF vector bằng Core Graphics/PDFKit, sinh Markdown và CSV |
| **QuickTaskParser** | Phân tích cú pháp `!ưu tiên @ngày #tag ~giờ`, hỗ trợ tiếng Việt có và không dấu |
| **SmartURLClassifier** | Nhận diện nhà cung cấp và loại liên kết từ URL |
| **SmartProjectCodeGenerator** | Sinh mã dự án ngắn gọn từ tên dự án |
| **UpdateService** | So sánh SemVer, đọc GitHub Releases, phát hiện bản build cục bộ mới |
| **SampleDataSeeder** | Tạo dữ liệu mẫu để người dùng mới trải nghiệm ngay |

### Luồng đăng nhập OAuth2 PKCE

```mermaid
sequenceDiagram
    participant U as Người dùng
    participant App as ProjectHub
    participant LB as Loopback 127.0.0.1
    participant IdP as Google / Microsoft
    participant KC as macOS Keychain
    U->>App: Bấm "Kết nối"
    App->>App: Sinh code_verifier + code_challenge (S256)
    App->>LB: Mở cổng lắng nghe
    App->>IdP: Mở trình duyệt (authorize + challenge)
    U->>IdP: Đăng nhập & đồng ý
    IdP->>LB: Redirect kèm authorization code
    LB->>App: Trả code
    App->>IdP: Đổi code + verifier lấy token
    IdP-->>App: access_token + refresh_token
    App->>KC: Lưu token an toàn
```

---

## 8. Giao diện & Design System

- Giao diện theo phong cách **native macOS**: `NavigationSplitView`, Toolbar, Sheet, `MenuBarExtra`, hiệu ứng chuyển động `AppleMotion`.
- **AppThemePalette:** bảng màu theo theme workspace, hỗ trợ Light/Dark, có tùy chọn độ rực màu.
- Component dùng chung: `TagPill`, `QuietBadge`, `PriorityIndicator`, `CircularProgressRing`, `LinearSlimProgress`, `SubtaskProgressPill`, `KeyCap`, `HairlineSurface`, `CleanSection`, `UserAvatarView`, `ProjectLogoView`, `ProjectIdentityChip`, `LiveTimerToolbarPill`, `MarkdownNotesPreview`, `AsyncPDFPreview`, `MacModalHeader/Footer`.
- Điều khiển inline: `StyledMenu`, `InlinePriorityMenu`, `InlineDueDateButton`, `SmartQuickTaskInput`, `InlineQuickMilestoneBar`, `InlineQuickEventBar`.
- **Icon ứng dụng** được vẽ bằng code ngay lúc build: nền gradient xanh, lưới 4 ô tượng trưng cho "hub hợp nhất", một ô vàng làm điểm nhấn.

---

## 9. Bảo mật & Quyền riêng tư

- **Dữ liệu ở trên máy:** không có máy chủ trung gian và không gửi dữ liệu thống kê (telemetry).
- **Token OAuth** chỉ lưu trong **macOS Keychain**, không ghi ra file hay vào SQLite.
- **PKCE** giúp app không cần nhúng client secret. Callback chỉ lắng nghe trên `127.0.0.1`.
- `.gitignore` loại trừ `*.sqlite`, `.env*` và thư mục build.
- Quyền hệ thống được khai báo rõ trong `Info.plist`:
  - `NSCalendarsFullAccessUsageDescription`: đồng bộ Apple Calendar.
  - `NSAppleEventsUsageDescription`: mở Terminal và chạy lệnh theo dự án.

---

## 10. Kiểm thử

Dự án tự viết **test runner** riêng (target `ProjectHubTestRunner`), nên chạy được mà không cần Xcode hay XCTest:

```bash
swift run ProjectHubTestRunner
```

| # | Bài kiểm thử | Phạm vi |
|---|---|---|
| 1 | `testSQLiteCRUDAndCascade` | CRUD và xóa dây chuyền |
| 2 | `testSQLiteBackupAndRestore` | Sao lưu và khôi phục |
| 3 | `testSubtasksAndSurgicalNotesUpdate` | Việc con, cập nhật ghi chú từng phần |
| 4 | `testDuplicateProject` | Nhân bản dự án |
| 5 | `testTimerTemplatesAndSettingsCompat` | Bấm giờ, mẫu dự án, tương thích cài đặt |
| 6 | `testUserPersonalizationAndAvatar` | Hồ sơ và avatar |
| 7 | `testProjectLogoAndFastOverdue` | Logo dự án, truy vấn quá hạn |
| 8 | `testFinderBookmarkSurvival` | Bookmark vẫn mở được sau khi đổi tên hay di chuyển |
| 9 | `testReportGeneration` | Sinh PDF, Markdown, CSV |
| 10 | `testOAuthPKCEAndCloudDecoders` | PKCE và giải mã phản hồi API cloud |
| 11 | `testUpdateServiceSemVerGitHubAndLocalBundle` | Logic kiểm tra cập nhật |
| 12 | `testSmartInputParserAndURLClassifier` | Nhập nhanh và phân loại URL |
| 13 | `testColorSystemAndWorkspaceThemes` | Hệ màu và theme |
| 14 | `testSampleDataSeeder` | Dữ liệu mẫu |

---

## 11. Build, đóng gói & cài đặt

### Yêu cầu
- macOS 14 Sonoma trở lên.
- Xcode 16+ hoặc Swift toolchain 6.0+ (Command Line Tools).

### Các lệnh
```bash
# 1. Chạy kiểm thử
swift run ProjectHubTestRunner

# 2. Chạy nhanh bản debug
swift run ProjectHub

# 3. Build release và đóng gói thành ProjectHub.app
chmod +x scripts/build-app.sh
./scripts/build-app.sh

# 4. Mở ứng dụng
open build/ProjectHub.app

# 5. Cài đặt lâu dài
cp -R build/ProjectHub.app /Applications/
```

### Script `build-app.sh` làm gì?
1. `swift build -c release`
2. Tạo cấu trúc `ProjectHub.app/Contents/{MacOS,Resources}` và chép binary vào.
3. Vẽ icon bằng AppKit ở 10 kích thước, rồi chuyển sang `.icns` bằng `iconutil`.
4. Sinh `Info.plist` (bundle ID, phiên bản, quyền truy cập) và ký ad-hoc bằng `codesign`.

---

## 12. Phím tắt

| Phím | Chức năng |
|---|---|
| `⌘K` | Command Palette |
| `⌘1` → `⌘6` | Tổng quan · Việc của tôi · Lịch · Báo cáo · Tích hợp · Hồ sơ |
| `⌘,` | Hồ sơ & Cá nhân hóa |
| `⌘N` | Tạo dự án mới (có Templates) |
| `⌘⇧T` | Tạo nhanh công việc vào bất kỳ dự án nào |
| `⌘⇧L` | Mở bộ công cụ của dự án đang chọn |
| `⌘⇧B` | Sao lưu nhanh SQLite |
| `⌘⇧E` | Xuất báo cáo PDF tổng hợp |

---

## 13. Thông số kỹ thuật

| Thành phần | Công nghệ |
|---|---|
| UI | SwiftUI (Observation), AppKit (NSWorkspace, NSImage, MenuBarExtra) |
| Lưu trữ | SQLite3 (C API), JSON snapshot |
| Biểu đồ | Swift Charts |
| PDF | PDFKit + Core Graphics |
| Lịch | EventKit, Google Calendar API |
| Cloud | Microsoft Graph API, Google Drive API |
| Xác thực | OAuth 2.0 Authorization Code + PKCE, loopback redirect |
| Bảo mật | Security.framework (Keychain) |
| Thông báo | UserNotifications |
| Kiểu tệp | UniformTypeIdentifiers |
| Build | Swift Package Manager + shell script |

---

## 14. Hướng phát triển

- Ký số bằng Developer ID và notarize để phân phối rộng hơn.
- Tự động tải và cài bản cập nhật (Sparkle hoặc GitHub Releases).
- Đồng bộ nhiều máy qua iCloud/CloudKit, giữ nguyên nguyên tắc local-first.
- Widget cho macOS và tích hợp Shortcuts / App Intents.
- Đa ngôn ngữ (thêm tiếng Anh).
- Chuyển test runner sang Swift Testing khi môi trường cho phép.

---

<p align="center"><i>ProjectHub: Một dự án, một màn hình, mọi công cụ.</i></p>
