# Chính sách Bảo mật & Quyền riêng tư (Security Policy)

ProjectHub được thiết kế theo nguyên tắc **Local-First & Privacy-First**: dữ liệu dự án thuộc toàn quyền kiểm soát của bạn trên máy Mac.

## Kiến trúc bảo mật cốt lõi

- **Dữ liệu 100% cục bộ (SQLite3 WAL):** Toàn bộ dự án, công việc, ghi chú, ảnh đại diện và lịch sử nằm tại `~/Library/Application Support/ProjectHub/projecthub.sqlite`. Ứng dụng **không** thu thập telemetry, analytics hay gửi dữ liệu về máy chủ bên thứ ba.
- **Lưu trữ Token bằng macOS Keychain:** Access Token và Refresh Token của Microsoft OneDrive và Google (Calendar/Drive) được lưu trực tiếp trong **macOS Keychain** (`Security.framework`), không lưu dạng plaintext trên ổ đĩa.
- **OAuth 2.0 PKCE (S256) qua Loopback cục bộ:** Luồng đăng nhập đám mây sử dụng chuẩn **PKCE (`code_challenge_method=S256`)** với callback loopback `127.0.0.1` trực tiếp từ máy Mac tới Microsoft Graph / Google APIs, không đi qua máy chủ trung gian.
- **Khôi phục an toàn (SafetyBackup):** Trước mọi thao tác khôi phục cơ sở dữ liệu SQLite, ứng dụng tự động tạo bản sao lưu dự phòng để tránh mất mát dữ liệu ngoài ý muốn.

## Phiên bản được hỗ trợ

| Phiên bản | Hỗ trợ bảo mật |
| --------- | -------------- |
| `1.2.x`   | ✅ Được hỗ trợ |
| `< 1.2.0` | ❌ Vui lòng nâng cấp lên bản mới nhất |

## Báo cáo lỗ hổng bảo mật

Nếu bạn phát hiện vấn đề liên quan đến bảo mật (rò rỉ token Keychain, lỗi xử lý OAuth callback, lỗi thực thi lệnh AppleScript/Terminal qua App Launcher, hoặc lỗi phân tích tệp nhập):

1. **Không** mở Public Issue công khai chi tiết khai thác.
2. Sử dụng tính năng **GitHub Security Advisories** (**Security → Advisories → Report a vulnerability**) trên repository này hoặc liên hệ trực tiếp maintainer qua hồ sơ GitHub [`@nmtrucworking`](https://github.com/nmtrucworking).
3. Cung cấp các bước tái hiện, phiên bản macOS và phiên bản ProjectHub đang sử dụng. Chúng tôi sẽ phản hồi sớm nhất có thể để xác nhận và phát hành bản vá.
