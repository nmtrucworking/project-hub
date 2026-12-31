import AppKit
import CryptoKit
import Darwin
import Foundation

public struct PKCEPair: Sendable {
    public let verifier: String
    public let challenge: String
    public let method: String = "S256"

    public static func generate() -> PKCEPair {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let verifier = Data(bytes).base64URLEncodedString()
        let digest = SHA256.hash(data: Data(verifier.utf8))
        let challenge = Data(digest).base64URLEncodedString()
        return PKCEPair(verifier: verifier, challenge: challenge)
    }
}

extension Data {
    public func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

public enum OAuthError: LocalizedError, Sendable {
    case missingClientId(String)
    case loopbackStartFailed(String)
    case stateMismatch
    case authorizationFailed(String)
    case tokenExchangeFailed(String)
    case notAuthenticated(String)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .missingClientId(let provider):
            return "Chưa nhập Client ID cho \(provider). Vui lòng cấu hình trong mục Tích hợp."
        case .loopbackStartFailed(let msg):
            return "Không thể khởi chạy cổng nhận phản hồi OAuth cục bộ: \(msg)"
        case .stateMismatch:
            return "Mã xác thực trạng thái (state) OAuth không khớp."
        case .authorizationFailed(let msg):
            return "Đăng nhập OAuth bị từ chối hoặc lỗi: \(msg)"
        case .tokenExchangeFailed(let msg):
            return "Không thể đổi mã lấy token truy cập: \(msg)"
        case .notAuthenticated(let provider):
            return "Chưa đăng nhập \(provider)."
        case .timedOut:
            return "Quá thời gian chờ đăng nhập trình duyệt (180 giây)."
        }
    }
}

public struct OAuthProviderConfig: Sendable {
    public let providerName: String
    public let authorizationEndpoint: URL
    public let tokenEndpoint: URL
    public let clientId: String
    public let clientSecret: String?
    public let scopes: [String]
    public let extraQueryItems: [URLQueryItem]

    public init(
        providerName: String,
        authorizationEndpoint: URL,
        tokenEndpoint: URL,
        clientId: String,
        clientSecret: String? = nil,
        scopes: [String],
        extraQueryItems: [URLQueryItem] = []
    ) {
        self.providerName = providerName
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.clientId = clientId
        self.clientSecret = clientSecret
        self.scopes = scopes
        self.extraQueryItems = extraQueryItems
    }
}

private struct TokenEndpointResponse: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int?
    let scope: String?
    let error: String?
    let error_description: String?
}

/// Native macOS OAuth 2.0 PKCE authenticator using an ephemeral `127.0.0.1` loopback HTTP listener.
/// Recommended by RFC 8252, Microsoft Identity Platform, and Google OAuth for Desktop Apps.
public enum OAuthPKCEService {
    public static func authorize(config: OAuthProviderConfig) async throws -> OAuthTokenBundle {
        let trimmedClient = config.clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedClient.isEmpty else {
            throw OAuthError.missingClientId(config.providerName)
        }

        let pkce = PKCEPair.generate()
        let state = UUID().uuidString.replacingOccurrences(of: "-", with: "")

        let listener = try LoopbackCallbackServer()
        defer { listener.close() }

        let redirectURI = "http://127.0.0.1:\(listener.port)/callback"

        var components = URLComponents(url: config.authorizationEndpoint, resolvingAgainstBaseURL: false)!
        var items: [URLQueryItem] = [
            URLQueryItem(name: "client_id", value: trimmedClient),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: config.scopes.joined(separator: " ")),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: pkce.method)
        ]
        items.append(contentsOf: config.extraQueryItems)
        components.queryItems = items

        guard let authURL = components.url else {
            throw OAuthError.authorizationFailed("Không tạo được URL đăng nhập")
        }

        _ = await MainActor.run {
            NSWorkspace.shared.open(authURL)
        }

        let callbackQuery = try await listener.waitForCallback(timeoutSeconds: 180)
        if let err = callbackQuery["error"] {
            let desc = callbackQuery["error_description"] ?? err
            throw OAuthError.authorizationFailed(desc)
        }
        guard callbackQuery["state"] == state else {
            throw OAuthError.stateMismatch
        }
        guard let code = callbackQuery["code"], !code.isEmpty else {
            throw OAuthError.authorizationFailed("Thiếu authorization code từ phản hồi")
        }

        return try await exchangeCodeForToken(
            config: config,
            code: code,
            redirectURI: redirectURI,
            codeVerifier: pkce.verifier
        )
    }

    public static func refreshToken(
        config: OAuthProviderConfig,
        existingToken: OAuthTokenBundle
    ) async throws -> OAuthTokenBundle {
        guard let refresh = existingToken.refreshToken, !refresh.isEmpty else {
            throw OAuthError.notAuthenticated(config.providerName)
        }

        var params: [String: String] = [
            "client_id": config.clientId.trimmingCharacters(in: .whitespacesAndNewlines),
            "grant_type": "refresh_token",
            "refresh_token": refresh
        ]
        if let secret = config.clientSecret, !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["client_secret"] = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var updated = try await performTokenPost(endpoint: config.tokenEndpoint, formParams: params)
        if updated.refreshToken == nil {
            updated.refreshToken = refresh
        }
        updated.accountEmail = existingToken.accountEmail
        updated.accountName = existingToken.accountName
        return updated
    }

    private static func exchangeCodeForToken(
        config: OAuthProviderConfig,
        code: String,
        redirectURI: String,
        codeVerifier: String
    ) async throws -> OAuthTokenBundle {
        var params: [String: String] = [
            "client_id": config.clientId.trimmingCharacters(in: .whitespacesAndNewlines),
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": redirectURI,
            "code_verifier": codeVerifier
        ]
        if let secret = config.clientSecret, !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            params["client_secret"] = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return try await performTokenPost(endpoint: config.tokenEndpoint, formParams: params)
    }

    private static func performTokenPost(endpoint: URL, formParams: [String: String]) async throws -> OAuthTokenBundle {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var components = URLComponents()
        components.queryItems = formParams.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

        if let decoded = try? JSONDecoder().decode(TokenEndpointResponse.self, from: data) {
            if let err = decoded.error {
                throw OAuthError.tokenExchangeFailed(decoded.error_description ?? err)
            }
            let expiresIn = TimeInterval(decoded.expires_in ?? 3600)
            return OAuthTokenBundle(
                accessToken: decoded.access_token,
                refreshToken: decoded.refresh_token,
                expiresAt: Date().addingTimeInterval(expiresIn),
                scope: decoded.scope
            )
        }

        let rawText = String(data: data, encoding: .utf8) ?? "HTTP \(statusCode)"
        throw OAuthError.tokenExchangeFailed(rawText)
    }
}

// MARK: - Ephemeral 127.0.0.1 HTTP Listener

final class LoopbackCallbackServer: @unchecked Sendable {
    private var serverFD: Int32 = -1
    let port: UInt16

    init() throws {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw OAuthError.loopbackStartFailed("socket() failed")
        }

        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(0) // Ephemeral port
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let bindResult = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            Darwin.close(fd)
            throw OAuthError.loopbackStartFailed("bind() failed (\(errno))")
        }

        guard Darwin.listen(fd, 4) == 0 else {
            Darwin.close(fd)
            throw OAuthError.loopbackStartFailed("listen() failed (\(errno))")
        }

        var boundAddr = sockaddr_in()
        var boundLen = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &boundAddr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &boundLen)
            }
        }
        guard nameResult == 0 else {
            Darwin.close(fd)
            throw OAuthError.loopbackStartFailed("getsockname() failed")
        }

        self.serverFD = fd
        self.port = UInt16(bigEndian: boundAddr.sin_port)
    }

    func waitForCallback(timeoutSeconds: Int) async throws -> [String: String] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: OAuthError.loopbackStartFailed("Server released"))
                    return
                }

                var pfd = pollfd(fd: self.serverFD, events: Int16(POLLIN), revents: 0)
                let pollRC = Darwin.poll(&pfd, 1, Int32(timeoutSeconds * 1000))
                guard pollRC > 0 else {
                    continuation.resume(throwing: pollRC == 0 ? OAuthError.timedOut : OAuthError.loopbackStartFailed("poll error"))
                    return
                }

                let clientFD = Darwin.accept(self.serverFD, nil, nil)
                guard clientFD >= 0 else {
                    continuation.resume(throwing: OAuthError.loopbackStartFailed("accept failed"))
                    return
                }
                defer { Darwin.close(clientFD) }

                var buffer = [UInt8](repeating: 0, count: 8192)
                let bytesRead = Darwin.recv(clientFD, &buffer, buffer.count, 0)
                let requestString = bytesRead > 0 ? String(decoding: buffer[0..<bytesRead], as: UTF8.self) : ""

                let html = """
                <!doctype html>
                <html lang="vi"><head><meta charset="utf-8"><title>ProjectHub OAuth</title>
                <style>body{font-family:-apple-system,BlinkMacSystemFont,sans-serif;display:flex;justify-content:center;align-items:center;height:100vh;margin:0;background:#f5f7fb;color:#111827}
                .card{background:#fff;padding:32px 40px;border-radius:16px;box-shadow:0 12px 32px rgba(0,0,0,.08);text-align:center;max-width:420px}
                h2{color:#1d4ed8;margin-top:0}</style></head>
                <body><div class="card"><h2>Kết nối thành công!</h2>
                <p>ProjectHub đã nhận mã xác thực. Bạn có thể đóng tab này và quay lại ứng dụng.</p></div></body></html>
                """
                let httpResponse = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n\(html)"
                _ = httpResponse.withCString { ptr in
                    Darwin.send(clientFD, ptr, strlen(ptr), 0)
                }

                let firstLine = requestString.components(separatedBy: "\r\n").first ?? ""
                let parts = firstLine.split(separator: " ")
                guard parts.count >= 2 else {
                    continuation.resume(throwing: OAuthError.authorizationFailed("Phản hồi HTTP không hợp lệ"))
                    return
                }
                let pathAndQuery = String(parts[1])
                let components = URLComponents(string: "http://127.0.0.1\(pathAndQuery)")
                var queryDict: [String: String] = [:]
                for item in components?.queryItems ?? [] {
                    queryDict[item.name] = item.value ?? ""
                }
                continuation.resume(returning: queryDict)
            }
        }
    }

    func close() {
        if serverFD >= 0 {
            Darwin.close(serverFD)
            serverFD = -1
        }
    }

    deinit {
        close()
    }
}
