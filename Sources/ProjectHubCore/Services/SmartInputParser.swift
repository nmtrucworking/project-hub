import Foundation

// MARK: - Smart Quick-Task Parser (Linear / Things / Todoist-style shorthand)

public struct ParsedQuickTask: Equatable, Sendable {
    public let title: String
    public let priority: PriorityLevel?
    public let dueDate: Date?
    public let tags: [String]
    public let estimatedHours: Double?

    public init(
        title: String,
        priority: PriorityLevel? = nil,
        dueDate: Date? = nil,
        tags: [String] = [],
        estimatedHours: Double? = nil
    ) {
        self.title = title
        self.priority = priority
        self.dueDate = dueDate
        self.tags = tags
        self.estimatedHours = estimatedHours
    }

    public var tagsCSV: String {
        tags.joined(separator: ", ")
    }

    public var hasExtractedMetadata: Bool {
        priority != nil || dueDate != nil || !tags.isEmpty || estimatedHours != nil
    }
}

public enum QuickTaskParser {
    /// Parses natural inline shorthand from a quick-task string without requiring any special syntax.
    /// Supported tokens:
    /// - Priority: `!khan`, `!khẩn`, `!urgent`, `!!!` (urgent); `!cao`, `!high`, `!!` (high); `!tb`, `!med` (medium); `!thap`, `!thấp`, `!low` (low)
    /// - Due date: `@nay`, `@homnay`, `@today`, `@mai`, `@ngaymai`, `@tomorrow`, `@tuan`, `@week`, `@+3`, `@+3d`, `@15/02`
    /// - Tags: `#TagName`
    /// - Estimated effort: `~2h`, `~1.5h`, `~45m`
    public static func parse(_ raw: String, relativeTo now: Date = Date(), calendar: Calendar = .current) -> ParsedQuickTask {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedQuickTask(title: "")
        }

        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        var keptWords: [String] = []
        var priority: PriorityLevel?
        var dueDate: Date?
        var tags: [String] = []
        var seenTags = Set<String>()
        var estimatedHours: Double?

        for word in words {
            if let p = parsePriorityToken(word) {
                priority = p
                continue
            }
            if let d = parseDueDateToken(word, relativeTo: now, calendar: calendar) {
                dueDate = d
                continue
            }
            if let tag = parseTagToken(word) {
                let lower = tag.lowercased()
                if !seenTags.contains(lower) {
                    seenTags.insert(lower)
                    tags.append(tag)
                }
                continue
            }
            if let hours = parseEffortToken(word) {
                estimatedHours = hours
                continue
            }
            keptWords.append(word)
        }

        let cleanTitle = keptWords.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedQuickTask(
            title: cleanTitle.isEmpty ? trimmed : cleanTitle,
            priority: priority,
            dueDate: dueDate,
            tags: tags,
            estimatedHours: estimatedHours
        )
    }

    private static func normalizeASCII(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
            .lowercased()
    }

    private static func parsePriorityToken(_ word: String) -> PriorityLevel? {
        let norm = normalizeASCII(word)
        switch norm {
        case "!!!", "!khan", "!khancap", "!urgent", "!p1", "!1":
            return .urgent
        case "!!", "!cao", "!high", "!p2", "!2":
            return .high
        case "!tb", "!trungbinh", "!med", "!medium", "!p3", "!3":
            return .medium
        case "!thap", "!low", "!p4", "!4":
            return .low
        default:
            return nil
        }
    }

    private static func parseDueDateToken(_ word: String, relativeTo now: Date, calendar: Calendar) -> Date? {
        guard word.hasPrefix("@"), word.count > 1 else { return nil }
        let body = normalizeASCII(String(word.dropFirst()))
        let baseToday = calendar.date(bySettingHour: 17, minute: 0, second: 0, of: now) ?? now

        switch body {
        case "nay", "homnay", "today", "0", "+0", "+0d":
            return baseToday
        case "mai", "ngaymai", "tomorrow", "tmr", "+1", "+1d":
            return calendar.date(byAdding: .day, value: 1, to: baseToday)
        case "kia", "ngaykia", "+2", "+2d":
            return calendar.date(byAdding: .day, value: 2, to: baseToday)
        case "tuan", "tuansau", "week", "nextweek", "7d", "+7", "+7d":
            return calendar.date(byAdding: .day, value: 7, to: baseToday)
        default:
            break
        }

        // @+Nd or @+N
        if body.hasPrefix("+") {
            var numStr = String(body.dropFirst())
            if numStr.hasSuffix("d") {
                numStr.removeLast()
            } else if numStr.hasSuffix("w"), let weeks = Int(numStr.dropLast()), weeks > 0, weeks <= 52 {
                return calendar.date(byAdding: .day, value: weeks * 7, to: baseToday)
            }
            if let days = Int(numStr), days >= 0, days <= 365 {
                return calendar.date(byAdding: .day, value: days, to: baseToday)
            }
        }

        // @dd/MM or @dd-MM
        let sep: Character? = body.contains("/") ? "/" : (body.contains("-") ? "-" : nil)
        if let sep {
            let parts = body.split(separator: sep)
            if parts.count == 2,
               let day = Int(parts[0]), (1...31).contains(day),
               let month = Int(parts[1]), (1...12).contains(month) {
                var comps = calendar.dateComponents([.year], from: now)
                comps.month = month
                comps.day = day
                comps.hour = 17
                comps.minute = 0
                comps.second = 0
                if let candidate = calendar.date(from: comps) {
                    let startOfToday = calendar.startOfDay(for: now)
                    if candidate < startOfToday {
                        comps.year = (comps.year ?? 2026) + 1
                        return calendar.date(from: comps) ?? candidate
                    }
                    return candidate
                }
            }
        }

        return nil
    }

    private static func parseTagToken(_ word: String) -> String? {
        guard word.hasPrefix("#"), word.count > 1 else { return nil }
        let cleaned = String(word.dropFirst()).trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "-_")))
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func parseEffortToken(_ word: String) -> Double? {
        guard word.hasPrefix("~"), word.count > 2 else { return nil }
        let body = word.dropFirst().lowercased().replacingOccurrences(of: ",", with: ".")
        if body.hasSuffix("h"), let val = Double(body.dropLast()), val > 0, val <= 500 {
            return (val * 100).rounded() / 100
        }
        if body.hasSuffix("m"), let mins = Double(body.dropLast()), mins > 0, mins <= 6000 {
            return max(0.05, ((mins / 60.0) * 100).rounded() / 100)
        }
        return nil
    }
}

// MARK: - Smart URL Classifier (Zero-Form Web & Cloud Link Attachment)

public struct ClassifiedLink: Equatable, Sendable {
    public let provider: CloudProvider
    public let title: String
    public let urlString: String

    public init(provider: CloudProvider, title: String, urlString: String) {
        self.provider = provider
        self.title = title
        self.urlString = urlString
    }
}

public enum SmartURLClassifier {
    private static let knownBareHosts = [
        "figma.com", "github.com", "gitlab.com", "notion.so", "notion.site",
        "drive.google.com", "docs.google.com", "sheets.google.com", "slides.google.com",
        "calendar.google.com", "onedrive.live.com", "1drv.ms", "sharepoint.com",
        "linear.app", "jira.", "atlassian.net", "canva.com", "miro.com", "youtube.com", "youtu.be"
    ]

    public static func classify(_ raw: String) -> ClassifiedLink? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\n"), !trimmed.contains(" ") else { return nil }

        let normalized: String
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            normalized = trimmed
        } else if knownBareHosts.contains(where: { trimmed.lowercased().hasPrefix($0) || trimmed.lowercased().contains(".\($0)") }) {
            normalized = "https://\(trimmed)"
        } else {
            return nil
        }

        guard let url = URL(string: normalized),
              let host = url.host?.lowercased(),
              host.contains(".") else {
            return nil
        }

        let provider = detectProvider(host: host)
        let title = inferTitle(url: url, host: host, provider: provider)
        return ClassifiedLink(provider: provider, title: title, urlString: normalized)
    }

    private static func detectProvider(host: String) -> CloudProvider {
        if host.contains("onedrive.live.com") || host.contains("1drv.ms") || host.contains("sharepoint.com") {
            return .oneDrive
        }
        if host.contains("drive.google.com")
            || host.contains("docs.google.com")
            || host.contains("sheets.google.com")
            || host.contains("slides.google.com") {
            return .googleDrive
        }
        if host.contains("notion.so") || host.contains("notion.site") {
            return .notion
        }
        return .web
    }

    private static func inferTitle(url: URL, host: String, provider: CloudProvider) -> String {
        let cleanHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let pathParts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }

        if cleanHost == "github.com", pathParts.count >= 2 {
            let repo = "\(pathParts[0])/\(pathParts[1])"
            if pathParts.count >= 4, (pathParts[2] == "pull" || pathParts[2] == "issues") {
                return "GitHub · \(repo) #\(pathParts[3])"
            }
            return "GitHub · \(repo)"
        }

        if cleanHost.contains("figma.com") {
            if let slug = pathParts.last(where: { $0.count > 2 && !$0.allSatisfy(\.isHexDigit) && $0 != "design" && $0 != "file" && $0 != "board" }) {
                return "Figma · \(humanizeSlug(slug))"
            }
            return "Figma"
        }

        if cleanHost == "docs.google.com" {
            switch pathParts.first {
            case "spreadsheets": return "Google Sheets"
            case "presentation": return "Google Slides"
            case "document": return "Google Docs"
            case "forms": return "Google Forms"
            default: return "Google Drive"
            }
        }

        if cleanHost.contains("notion.so") || cleanHost.contains("notion.site") {
            if let slug = pathParts.last {
                // Strip trailing 32-char Notion UUID from slug like "Project-Brief-0123456789abcdef..."
                let parts = slug.split(separator: "-")
                if parts.count > 1, let last = parts.last, last.count == 32, last.allSatisfy(\.isHexDigit) {
                    let clean = parts.dropLast().joined(separator: " ")
                    if !clean.isEmpty { return "Notion · \(clean)" }
                }
                let readable = humanizeSlug(slug)
                if !readable.isEmpty && readable.count < 48 { return "Notion · \(readable)" }
            }
            return "Notion"
        }

        if cleanHost.contains("canva.com") {
            return "Canva"
        }

        if provider == .oneDrive {
            if let last = pathParts.last, last.contains(".") {
                return last.removingPercentEncoding ?? last
            }
            return "OneDrive"
        }

        if provider == .googleDrive {
            return "Google Drive"
        }

        // Generic web title: Domain + readable final slug if meaningful
        let brand = cleanHost.split(separator: ".").first.map { String($0).capitalized } ?? cleanHost
        if let last = pathParts.last {
            let readable = humanizeSlug(last)
            if readable.count >= 2 && readable.count <= 40 && !readable.allSatisfy(\.isHexDigit) {
                return "\(brand) · \(readable)"
            }
        }
        return cleanHost
    }

    private static func humanizeSlug(_ raw: String) -> String {
        let decoded = raw.removingPercentEncoding ?? raw
        let cleaned = decoded
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned
    }
}

// MARK: - Smart Project Code Suggester

public enum SmartProjectCodeGenerator {
    public static func suggest(from name: String) -> String {
        let ascii = name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
        let words = ascii
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return "" }
        if words.count == 1 {
            return String(words[0].prefix(4)).uppercased()
        }
        let initials = words.prefix(4).compactMap(\.first).map(String.init).joined()
        return initials.uppercased()
    }
}
