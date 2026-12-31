import Foundation

public enum OneDriveError: LocalizedError, Sendable {
    case httpError(Int, String)
    case localRootNotFound
    case invalidURL

    public var errorDescription: String? {
        switch self {
        case .httpError(let code, let detail):
            return "Lỗi Microsoft Graph API (HTTP \(code)): \(detail)"
        case .localRootNotFound:
            return "Không tìm thấy thư mục OneDrive đồng bộ cục bộ trên máy Mac."
        case .invalidURL:
            return "Đường dẫn API OneDrive không hợp lệ."
        }
    }
}

public final class OneDriveService: Sendable {
    private static let tokenAccount = "microsoft_onedrive"
    private let tokenStore: TokenStore

    public init(tokenStore: TokenStore = KeychainTokenStore()) {
        self.tokenStore = tokenStore
    }

    // MARK: - Local Synced OneDrive (Zero-Config)

    public func localRoots() -> [URL] {
        MacOSBridge.discoverLocalOneDriveRoots()
    }

    public func listLocalItems(in directory: URL) -> [RemoteFileItem] {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return urls.map { url in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey])
            let isDir = values?.isDirectory ?? false
            return RemoteFileItem(
                id: url.path,
                provider: .oneDrive,
                name: url.lastPathComponent,
                isFolder: isDir,
                webURL: url.absoluteString,
                localPath: url.path,
                sizeBytes: values?.fileSize.map(Int64.init),
                modifiedAt: values?.contentModificationDate,
                mimeType: isDir ? "folder" : url.pathExtension
            )
        }.sorted { lhs, rhs in
            if lhs.isFolder != rhs.isFolder { return lhs.isFolder && !rhs.isFolder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    // MARK: - Microsoft Graph OAuth2 PKCE

    public func currentToken() -> OAuthTokenBundle? {
        try? tokenStore.load(for: Self.tokenAccount)
    }

    public func isCloudSignedIn() -> Bool {
        currentToken() != nil
    }

    public func signOut() throws {
        try tokenStore.delete(for: Self.tokenAccount)
    }

    private func oauthConfig(clientId: String, tenantId: String) -> OAuthProviderConfig {
        let tenant = tenantId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "common" : tenantId
        return OAuthProviderConfig(
            providerName: "Microsoft OneDrive",
            authorizationEndpoint: URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/authorize")!,
            tokenEndpoint: URL(string: "https://login.microsoftonline.com/\(tenant)/oauth2/v2.0/token")!,
            clientId: clientId,
            scopes: ["User.Read", "Files.ReadWrite", "offline_access"],
            extraQueryItems: [URLQueryItem(name: "prompt", value: "select_account")]
        )
    }

    public func signIn(clientId: String, tenantId: String = "common") async throws -> OAuthTokenBundle {
        let config = oauthConfig(clientId: clientId, tenantId: tenantId)
        var token = try await OAuthPKCEService.authorize(config: config)
        if let profile = try? await fetchUserProfile(accessToken: token.accessToken) {
            token.accountName = profile.displayName
            token.accountEmail = profile.mail ?? profile.userPrincipalName
        }
        try tokenStore.save(token, for: Self.tokenAccount)
        return token
    }

    private func validAccessToken(clientId: String, tenantId: String) async throws -> String {
        guard let existing = try tokenStore.load(for: Self.tokenAccount) else {
            throw OAuthError.notAuthenticated("Microsoft OneDrive")
        }
        if !existing.isExpired {
            return existing.accessToken
        }
        let refreshed = try await OAuthPKCEService.refreshToken(
            config: oauthConfig(clientId: clientId, tenantId: tenantId),
            existingToken: existing
        )
        try tokenStore.save(refreshed, for: Self.tokenAccount)
        return refreshed.accessToken
    }

    // MARK: - Graph API Requests

    private struct GraphProfile: Decodable {
        let displayName: String?
        let mail: String?
        let userPrincipalName: String?
    }

    private func fetchUserProfile(accessToken: String) async throws -> GraphProfile {
        var req = URLRequest(url: URL(string: "https://graph.microsoft.com/v1.0/me")!)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(GraphProfile.self, from: data)
    }

    public func listCloudItems(
        clientId: String,
        tenantId: String = "common",
        folderId: String? = nil
    ) async throws -> [RemoteFileItem] {
        let token = try await validAccessToken(clientId: clientId, tenantId: tenantId)
        let endpoint: String
        if let folderId, !folderId.isEmpty {
            endpoint = "https://graph.microsoft.com/v1.0/me/drive/items/\(folderId)/children?$top=100"
        } else {
            endpoint = "https://graph.microsoft.com/v1.0/me/drive/root/children?$top=100"
        }
        guard let url = URL(string: endpoint) else { throw OneDriveError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        return try Self.parseGraphDriveItems(from: data)
    }

    public func searchCloudItems(
        clientId: String,
        tenantId: String = "common",
        query: String
    ) async throws -> [RemoteFileItem] {
        let token = try await validAccessToken(clientId: clientId, tenantId: tenantId)
        let escaped = query.replacingOccurrences(of: "'", with: "''")
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/drive/root/search(q='\(escaped)')?$top=50") else {
            throw OneDriveError.invalidURL
        }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        return try Self.parseGraphDriveItems(from: data)
    }

    @discardableResult
    public func uploadFileToCloud(
        clientId: String,
        tenantId: String = "common",
        folderPath: String = "ProjectHub",
        fileName: String,
        data: Data
    ) async throws -> RemoteFileItem {
        let token = try await validAccessToken(clientId: clientId, tenantId: tenantId)
        let cleanFolder = folderPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let encodedPath = "\(cleanFolder)/\(fileName)"
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileName
        guard let url = URL(string: "https://graph.microsoft.com/v1.0/me/drive/root:/\(encodedPath):/content") else {
            throw OneDriveError.invalidURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = data

        let (respData, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: respData)
        return try Self.parseSingleGraphDriveItem(from: respData)
    }

    private func ensureHTTP2xx(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw OneDriveError.httpError(http.statusCode, body)
        }
    }

    // MARK: - Pure Decoders (Unit-Testable)

    private struct GraphDriveListResponse: Decodable {
        let value: [GraphDriveItemDTO]
    }

    private struct GraphDriveItemDTO: Decodable {
        struct FolderFacet: Decodable { let childCount: Int? }
        struct FileFacet: Decodable { let mimeType: String? }

        let id: String
        let name: String
        let webUrl: String?
        let size: Int64?
        let lastModifiedDateTime: String?
        let folder: FolderFacet?
        let file: FileFacet?
    }

    public static func parseGraphDriveItems(from data: Data) throws -> [RemoteFileItem] {
        let decoded = try JSONDecoder().decode(GraphDriveListResponse.self, from: data)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fallbackISO = ISO8601DateFormatter()

        return decoded.value.map { dto in
            let modDate = dto.lastModifiedDateTime.flatMap { iso.date(from: $0) ?? fallbackISO.date(from: $0) }
            return RemoteFileItem(
                id: dto.id,
                provider: .oneDrive,
                name: dto.name,
                isFolder: dto.folder != nil,
                webURL: dto.webUrl ?? "",
                sizeBytes: dto.size,
                modifiedAt: modDate,
                mimeType: dto.file?.mimeType
            )
        }
    }

    public static func parseSingleGraphDriveItem(from data: Data) throws -> RemoteFileItem {
        let dto = try JSONDecoder().decode(GraphDriveItemDTO.self, from: data)
        return RemoteFileItem(
            id: dto.id,
            provider: .oneDrive,
            name: dto.name,
            isFolder: dto.folder != nil,
            webURL: dto.webUrl ?? "",
            sizeBytes: dto.size,
            modifiedAt: Date(),
            mimeType: dto.file?.mimeType
        )
    }
}
