import EventKit
import Foundation

public enum GoogleAPIError: LocalizedError, Sendable {
    case httpError(Int, String)
    case invalidURL

    public var errorDescription: String? {
        switch self {
        case .httpError(let code, let detail):
            return "Lỗi Google API (HTTP \(code)): \(detail)"
        case .invalidURL:
            return "Đường dẫn Google API không hợp lệ."
        }
    }
}

public final class GoogleService: Sendable {
    private static let tokenAccount = "google_workspace"
    private let tokenStore: TokenStore

    public init(tokenStore: TokenStore = KeychainTokenStore()) {
        self.tokenStore = tokenStore
    }

    public func currentToken() -> OAuthTokenBundle? {
        try? tokenStore.load(for: Self.tokenAccount)
    }

    public func isSignedIn() -> Bool {
        currentToken() != nil
    }

    public func signOut() throws {
        try tokenStore.delete(for: Self.tokenAccount)
    }

    private func oauthConfig(clientId: String, clientSecret: String) -> OAuthProviderConfig {
        OAuthProviderConfig(
            providerName: "Google (Calendar & Drive)",
            authorizationEndpoint: URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!,
            tokenEndpoint: URL(string: "https://oauth2.googleapis.com/token")!,
            clientId: clientId,
            clientSecret: clientSecret.isEmpty ? nil : clientSecret,
            scopes: [
                "openid",
                "email",
                "profile",
                "https://www.googleapis.com/auth/calendar.events",
                "https://www.googleapis.com/auth/calendar.readonly",
                "https://www.googleapis.com/auth/drive.readonly",
                "https://www.googleapis.com/auth/drive.file"
            ],
            extraQueryItems: [
                URLQueryItem(name: "access_type", value: "offline"),
                URLQueryItem(name: "prompt", value: "consent")
            ]
        )
    }

    public func signIn(clientId: String, clientSecret: String = "") async throws -> OAuthTokenBundle {
        let config = oauthConfig(clientId: clientId, clientSecret: clientSecret)
        var token = try await OAuthPKCEService.authorize(config: config)
        if let profile = try? await fetchUserInfo(accessToken: token.accessToken) {
            token.accountEmail = profile.email
            token.accountName = profile.name
        }
        try tokenStore.save(token, for: Self.tokenAccount)
        return token
    }

    private func validAccessToken(clientId: String, clientSecret: String) async throws -> String {
        guard let existing = try tokenStore.load(for: Self.tokenAccount) else {
            throw OAuthError.notAuthenticated("Google")
        }
        if !existing.isExpired {
            return existing.accessToken
        }
        let refreshed = try await OAuthPKCEService.refreshToken(
            config: oauthConfig(clientId: clientId, clientSecret: clientSecret),
            existingToken: existing
        )
        try tokenStore.save(refreshed, for: Self.tokenAccount)
        return refreshed.accessToken
    }

    private struct GoogleUserInfo: Decodable {
        let email: String?
        let name: String?
    }

    private func fetchUserInfo(accessToken: String) async throws -> GoogleUserInfo {
        var req = URLRequest(url: URL(string: "https://www.googleapis.com/oauth2/v3/userinfo")!)
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let (data, _) = try await URLSession.shared.data(for: req)
        return try JSONDecoder().decode(GoogleUserInfo.self, from: data)
    }

    // MARK: - Google Calendar REST API

    public func fetchUpcomingCalendarEvents(
        clientId: String,
        clientSecret: String = "",
        daysAhead: Int = 30
    ) async throws -> [CalendarEventRecord] {
        let token = try await validAccessToken(clientId: clientId, clientSecret: clientSecret)
        let iso = ISO8601DateFormatter()
        let timeMin = iso.string(from: Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date())
        let timeMax = iso.string(from: Calendar.current.date(byAdding: .day, value: daysAhead, to: Date()) ?? Date())

        var components = URLComponents(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events")!
        components.queryItems = [
            URLQueryItem(name: "timeMin", value: timeMin),
            URLQueryItem(name: "timeMax", value: timeMax),
            URLQueryItem(name: "singleEvents", value: "true"),
            URLQueryItem(name: "orderBy", value: "startTime"),
            URLQueryItem(name: "maxResults", value: "100")
        ]
        guard let url = components.url else { throw GoogleAPIError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        return try Self.parseGoogleCalendarEvents(from: data)
    }

    public func createGoogleCalendarEvent(
        clientId: String,
        clientSecret: String = "",
        projectId: UUID?,
        title: String,
        notes: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false
    ) async throws -> CalendarEventRecord {
        let token = try await validAccessToken(clientId: clientId, clientSecret: clientSecret)
        guard let url = URL(string: "https://www.googleapis.com/calendar/v3/calendars/primary/events") else {
            throw GoogleAPIError.invalidURL
        }

        let iso = ISO8601DateFormatter()
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"

        let startPayload: [String: String] = isAllDay
            ? ["date": dayFmt.string(from: startDate)]
            : ["dateTime": iso.string(from: startDate)]
        let endPayload: [String: String] = isAllDay
            ? ["date": dayFmt.string(from: Calendar.current.date(byAdding: .day, value: 1, to: startDate) ?? endDate)]
            : ["dateTime": iso.string(from: max(endDate, startDate.addingTimeInterval(1800)))]

        let bodyDict: [String: Any] = [
            "summary": title,
            "description": notes,
            "start": startPayload,
            "end": endPayload
        ]

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: bodyDict)

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        let dto = try JSONDecoder().decode(GoogleCalendarEventDTO.self, from: data)
        return CalendarEventRecord(
            projectId: projectId,
            externalId: dto.id,
            source: .googleCalendar,
            title: dto.summary ?? title,
            notes: dto.description ?? notes,
            startDate: startDate,
            endDate: endDate,
            locationOrLink: dto.htmlLink ?? dto.location ?? "",
            isAllDay: isAllDay
        )
    }

    // MARK: - Google Drive REST API (Secondary / Occasional)

    public func listDriveFiles(
        clientId: String,
        clientSecret: String = "",
        query: String? = nil
    ) async throws -> [RemoteFileItem] {
        let token = try await validAccessToken(clientId: clientId, clientSecret: clientSecret)
        var components = URLComponents(string: "https://www.googleapis.com/drive/v3/files")!
        var qParts = ["trashed = false"]
        if let query, !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let escaped = query.replacingOccurrences(of: "'", with: "\\'")
            qParts.append("name contains '\(escaped)'")
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: qParts.joined(separator: " and ")),
            URLQueryItem(name: "pageSize", value: "50"),
            URLQueryItem(name: "orderBy", value: "modifiedTime desc"),
            URLQueryItem(name: "fields", value: "files(id,name,mimeType,webViewLink,size,modifiedTime)")
        ]
        guard let url = components.url else { throw GoogleAPIError.invalidURL }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        return try Self.parseGoogleDriveFiles(from: data)
    }

    @discardableResult
    public func uploadFileToDrive(
        clientId: String,
        clientSecret: String = "",
        fileName: String,
        mimeType: String,
        fileData: Data
    ) async throws -> RemoteFileItem {
        let token = try await validAccessToken(clientId: clientId, clientSecret: clientSecret)
        guard let url = URL(string: "https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart&fields=id,name,mimeType,webViewLink,size,modifiedTime") else {
            throw GoogleAPIError.invalidURL
        }

        let boundary = "ProjectHubBoundary-\(UUID().uuidString)"
        let metadataJSON = try JSONSerialization.data(withJSONObject: ["name": fileName])

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: application/json; charset=UTF-8\r\n\r\n".data(using: .utf8)!)
        body.append(metadataJSON)
        body.append("\r\n--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: req)
        try ensureHTTP2xx(response, data: data)
        let dto = try JSONDecoder().decode(GoogleDriveFileDTO.self, from: data)
        return RemoteFileItem(
            id: dto.id,
            provider: .googleDrive,
            name: dto.name,
            isFolder: dto.mimeType == "application/vnd.google-apps.folder",
            webURL: dto.webViewLink ?? "https://drive.google.com/file/d/\(dto.id)/view",
            sizeBytes: dto.size.flatMap(Int64.init),
            modifiedAt: Date(),
            mimeType: dto.mimeType
        )
    }

    private func ensureHTTP2xx(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw GoogleAPIError.httpError(http.statusCode, body)
        }
    }

    // MARK: - Pure Decoders (Unit-Testable)

    private struct GoogleCalendarListResponse: Decodable {
        let items: [GoogleCalendarEventDTO]?
    }

    private struct GoogleCalendarEventDTO: Decodable {
        struct EventDateTime: Decodable {
            let dateTime: String?
            let date: String?
        }
        let id: String
        let summary: String?
        let description: String?
        let location: String?
        let htmlLink: String?
        let start: EventDateTime?
        let end: EventDateTime?
    }

    private struct GoogleDriveListResponse: Decodable {
        let files: [GoogleDriveFileDTO]?
    }

    private struct GoogleDriveFileDTO: Decodable {
        let id: String
        let name: String
        let mimeType: String?
        let webViewLink: String?
        let size: String?
        let modifiedTime: String?
    }

    public static func parseGoogleCalendarEvents(from data: Data) throws -> [CalendarEventRecord] {
        let decoded = try JSONDecoder().decode(GoogleCalendarListResponse.self, from: data)
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso = ISO8601DateFormatter()
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"

        func parseDate(_ dt: GoogleCalendarEventDTO.EventDateTime?) -> (Date?, Bool) {
            if let str = dt?.dateTime {
                return (isoFrac.date(from: str) ?? iso.date(from: str), false)
            }
            if let str = dt?.date {
                return (dayFmt.date(from: str), true)
            }
            return (nil, false)
        }

        return (decoded.items ?? []).compactMap { dto in
            let (start, isAllDay) = parseDate(dto.start)
            guard let startDate = start else { return nil }
            let (endParsed, _) = parseDate(dto.end)
            let endDate = endParsed ?? startDate.addingTimeInterval(3600)

            return CalendarEventRecord(
                externalId: dto.id,
                source: .googleCalendar,
                title: dto.summary ?? "(Không tiêu đề)",
                notes: dto.description ?? "",
                startDate: startDate,
                endDate: endDate,
                locationOrLink: dto.htmlLink ?? dto.location ?? "",
                isAllDay: isAllDay
            )
        }
    }

    public static func parseGoogleDriveFiles(from data: Data) throws -> [RemoteFileItem] {
        let decoded = try JSONDecoder().decode(GoogleDriveListResponse.self, from: data)
        let isoFrac = ISO8601DateFormatter()
        isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let iso = ISO8601DateFormatter()

        return (decoded.files ?? []).map { dto in
            let mod = dto.modifiedTime.flatMap { isoFrac.date(from: $0) ?? iso.date(from: $0) }
            return RemoteFileItem(
                id: dto.id,
                provider: .googleDrive,
                name: dto.name,
                isFolder: dto.mimeType == "application/vnd.google-apps.folder",
                webURL: dto.webViewLink ?? "https://drive.google.com/file/d/\(dto.id)/view",
                sizeBytes: dto.size.flatMap(Int64.init),
                modifiedAt: mod,
                mimeType: dto.mimeType
            )
        }
    }
}

// MARK: - Optional Native Apple Calendar (EventKit) Bridge (Zero API Key!)

public enum AppleCalendarService {
    public static func fetchUpcomingEvents(daysAhead: Int = 30) async throws -> [CalendarEventRecord] {
        let store = EKEventStore()
        let granted: Bool
        if #available(macOS 14.0, *) {
            granted = try await store.requestFullAccessToEvents()
        } else {
            granted = false
        }
        guard granted else {
            throw OAuthError.authorizationFailed("macOS chưa cấp quyền truy cập Apple Calendar cho ProjectHub.")
        }

        let start = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let end = Calendar.current.date(byAdding: .day, value: daysAhead, to: Date()) ?? Date()
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let ekEvents = store.events(matching: predicate)

        return ekEvents.map { ev in
            CalendarEventRecord(
                externalId: ev.eventIdentifier,
                source: .appleCalendar,
                title: ev.title ?? "(Không tiêu đề)",
                notes: ev.notes ?? "",
                startDate: ev.startDate,
                endDate: ev.endDate,
                locationOrLink: ev.location ?? ev.url?.absoluteString ?? "",
                isAllDay: ev.isAllDay
            )
        }
    }

    public static func createEvent(
        projectId: UUID?,
        title: String,
        notes: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool = false
    ) async throws -> CalendarEventRecord {
        let store = EKEventStore()
        let granted: Bool
        if #available(macOS 14.0, *) {
            granted = try await store.requestFullAccessToEvents()
        } else {
            granted = false
        }
        guard granted else {
            throw OAuthError.authorizationFailed("macOS chưa cấp quyền ghi Apple Calendar.")
        }

        let event = EKEvent(eventStore: store)
        event.calendar = store.defaultCalendarForNewEvents
        event.title = title
        event.notes = notes
        event.startDate = startDate
        event.endDate = max(endDate, startDate.addingTimeInterval(1800))
        event.isAllDay = isAllDay
        try store.save(event, span: .thisEvent)

        return CalendarEventRecord(
            projectId: projectId,
            externalId: event.eventIdentifier,
            source: .appleCalendar,
            title: title,
            notes: notes,
            startDate: startDate,
            endDate: event.endDate,
            locationOrLink: "",
            isAllDay: isAllDay
        )
    }
}
