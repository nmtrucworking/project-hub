import AppKit
import Foundation
import PDFKit

public struct ReportAuthor: Sendable, Equatable {
    public let displayName: String
    public let roleTitle: String
    public let organization: String
    public let email: String
    public let avatarImageData: Data?
    public let accentColorHex: String

    public init(
        displayName: String,
        roleTitle: String = "",
        organization: String = "",
        email: String = "",
        avatarImageData: Data? = nil,
        accentColorHex: String = "#2F66D0"
    ) {
        self.displayName = displayName
        self.roleTitle = roleTitle
        self.organization = organization
        self.email = email
        self.avatarImageData = avatarImageData
        self.accentColorHex = accentColorHex
    }

    public var summaryLine: String {
        let parts = [
            displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            roleTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            organization.trimmingCharacters(in: .whitespacesAndNewlines)
        ].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }
}

public struct ReportBundle: Sendable {
    public let title: String
    public let generatedAt: Date
    public let projects: [ProjectMetrics]
    public let tasksByProject: [UUID: [TaskItem]]
    public let subtasksByTask: [UUID: [TaskSubtask]]
    public let milestonesByProject: [UUID: [Milestone]]
    public let shortcutsByProject: [UUID: [FinderShortcut]]
    public let cloudLinksByProject: [UUID: [CloudLink]]
    public let extraSummaryNote: String
    public let author: ReportAuthor?

    public init(
        title: String,
        generatedAt: Date = Date(),
        projects: [ProjectMetrics],
        tasksByProject: [UUID: [TaskItem]],
        subtasksByTask: [UUID: [TaskSubtask]] = [:],
        milestonesByProject: [UUID: [Milestone]],
        shortcutsByProject: [UUID: [FinderShortcut]],
        cloudLinksByProject: [UUID: [CloudLink]],
        extraSummaryNote: String = "",
        author: ReportAuthor? = nil
    ) {
        self.title = title
        self.generatedAt = generatedAt
        self.projects = projects
        self.tasksByProject = tasksByProject
        self.subtasksByTask = subtasksByTask
        self.milestonesByProject = milestonesByProject
        self.shortcutsByProject = shortcutsByProject
        self.cloudLinksByProject = cloudLinksByProject
        self.extraSummaryNote = extraSummaryNote
        self.author = author
    }
}

public enum ReportGenerator {
    private static func formatDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM/yyyy"
        return df.string(from: date)
    }

    private static func formatDateTime(_ date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "vi_VN")
        df.dateFormat = "dd/MM/yyyy HH:mm"
        return df.string(from: date)
    }

    private static func progressBar(_ rate: Double, width: Int = 16) -> String {
        let clamped = max(0, min(1, rate))
        let filled = Int((clamped * Double(width)).rounded())
        return String(repeating: "█", count: filled) + String(repeating: "░", count: max(0, width - filled))
    }

    // MARK: - Markdown Report

    public static func generateMarkdown(bundle: ReportBundle) -> String {
        var lines: [String] = []
        lines.append("# \(bundle.title)")
        lines.append("")
        if let author = bundle.author, !author.summaryLine.isEmpty {
            let emailSuffix = author.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : " (\(author.email.trimmingCharacters(in: .whitespacesAndNewlines)))"
            lines.append("- **Người lập báo cáo:** \(author.summaryLine)\(emailSuffix)")
        }
        lines.append("- **Ngày xuất báo cáo:** \(formatDateTime(bundle.generatedAt))")
        lines.append("- **Số dự án:** \(bundle.projects.count)")

        let totalTasks = bundle.projects.reduce(0) { $0 + $1.totalTasks }
        let totalDone = bundle.projects.reduce(0) { $0 + $1.doneCount }
        let totalOverdue = bundle.projects.reduce(0) { $0 + $1.overdueCount }
        let totalEst = bundle.projects.reduce(0.0) { $0 + $1.totalEstimatedHours }
        let totalAct = bundle.projects.reduce(0.0) { $0 + $1.totalActualHours }
        let overallRate = totalTasks > 0 ? Double(totalDone) / Double(totalTasks) : 0

        lines.append("- **Tổng tiến độ:** \(Int((overallRate * 100).rounded()))% (\(totalDone)/\(totalTasks) đầu việc hoàn thành)")
        lines.append("- **Quá hạn:** \(totalOverdue) việc | **Giờ thực tế / dự kiến:** \(String(format: "%.1f", totalAct))h / \(String(format: "%.1f", totalEst))h")
        lines.append("")

        if !bundle.extraSummaryNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("## Nhận xét & Điểm nhấn")
            lines.append(bundle.extraSummaryNote)
            lines.append("")
        }

        lines.append("## Bảng Tổng hợp Dự án")
        lines.append("")
        lines.append("| Mã | Dự án | Trạng thái | Tiến độ | Hoàn thành | Quá hạn | Hạn chót |")
        lines.append("| --- | --- | --- | --- | :---: | :---: | :---: |")
        for m in bundle.projects {
            let code = m.project.code.isEmpty ? "—" : m.project.code
            lines.append("| \(code) | **\(m.project.name)** | \(m.project.status.displayName) | `\(progressBar(m.completionRate, width: 10))` \(m.completionPercentage)% | \(m.doneCount)/\(m.totalTasks) | \(m.overdueCount) | \(formatDate(m.project.dueDate)) |")
        }
        lines.append("")

        for m in bundle.projects {
            lines.append("---")
            lines.append("## \(m.project.code.isEmpty ? "" : "[\(m.project.code)] ")\(m.project.name)")
            if !m.project.summary.isEmpty {
                lines.append("> \(m.project.summary)")
                lines.append("")
            }
            lines.append("- **Trạng thái:** \(m.project.status.displayName) | **Ưu tiên:** \(m.project.priority.displayName) | **Khách hàng / Phụ trách:** \(m.project.clientOrOwner.isEmpty ? "—" : m.project.clientOrOwner)")
            lines.append("- **Tiến độ:** `\(progressBar(m.completionRate))` **\(m.completionPercentage)%** (Cần làm: \(m.todoCount) • Đang làm: \(m.inProgressCount) • Chờ duyệt: \(m.reviewCount) • Xong: \(m.doneCount))")
            lines.append("- **Tài nguyên gắn kết:** \(m.shortcutCount) Finder shortlink • \(m.launcherCount) App launcher • \(m.cloudLinkCount) tài liệu Cloud")
            lines.append("")

            let milestones = bundle.milestonesByProject[m.project.id] ?? []
            if !milestones.isEmpty {
                lines.append("### Mốc quan trọng (Milestones)")
                for ms in milestones {
                    let check = ms.isCompleted ? "[x]" : "[ ]"
                    lines.append("- \(check) **\(ms.title)** — Hạn: \(formatDate(ms.dueDate))\(ms.details.isEmpty ? "" : " (\(ms.details))")")
                }
                lines.append("")
            }

            let tasks = bundle.tasksByProject[m.project.id] ?? []
            if !tasks.isEmpty {
                lines.append("### Chi tiết Công việc")
                lines.append("")
                lines.append("| Công việc | Trạng thái | Ưu tiên | Hạn | Giờ (TT/DK) |")
                lines.append("| --- | --- | :---: | :---: | :---: |")
                for task in tasks {
                    let overdueTag = task.isOverdue ? " ⚠️" : ""
                    let subs = bundle.subtasksByTask[task.id] ?? []
                    let subTag = subs.isEmpty ? "" : " (`\(subs.filter(\.isCompleted).count)/\(subs.count)`)"
                    lines.append("| \(task.title)\(subTag)\(overdueTag) | \(task.status.displayName) | \(task.priority.displayName) | \(formatDate(task.dueDate)) | \(String(format: "%.1f/%.1f", task.actualHours, task.estimatedHours)) |")
                }
                lines.append("")

                let tasksWithSubs = tasks.filter { !(bundle.subtasksByTask[$0.id] ?? []).isEmpty }
                if !tasksWithSubs.isEmpty {
                    lines.append("#### Checklist chi tiết")
                    for task in tasksWithSubs {
                        lines.append("- **\(task.title)**")
                        for sub in bundle.subtasksByTask[task.id] ?? [] {
                            lines.append("  - [\(sub.isCompleted ? "x" : " ")] \(sub.title)")
                        }
                    }
                    lines.append("")
                }
            }

            let shortcuts = bundle.shortcutsByProject[m.project.id] ?? []
            let cloudLinks = bundle.cloudLinksByProject[m.project.id] ?? []
            if !shortcuts.isEmpty || !cloudLinks.isEmpty {
                lines.append("### Tài nguyên & Shortlink")
                for s in shortcuts {
                    lines.append("- 📁 **\(s.label)** (`\(s.path)`)")
                }
                for c in cloudLinks {
                    lines.append("- ☁️ [\(c.provider.displayName)] **\(c.title)** — \(c.webURL)")
                }
                lines.append("")
            }
        }

        lines.append("---")
        lines.append("_Báo cáo được tạo tự động bởi ProjectHub (macOS Native)._")
        return lines.joined(separator: "\n")
    }

    // MARK: - Concise Weekly Standup Summary (Copy-ready for Email / Chat)

    public static func generateWeeklySummary(bundle: ReportBundle) -> String {
        let totalTasks = bundle.projects.reduce(0) { $0 + $1.totalTasks }
        let totalDone = bundle.projects.reduce(0) { $0 + $1.doneCount }
        let totalOverdue = bundle.projects.reduce(0) { $0 + $1.overdueCount }
        let totalAct = bundle.projects.reduce(0.0) { $0 + $1.totalActualHours }
        let totalEst = bundle.projects.reduce(0.0) { $0 + $1.totalEstimatedHours }
        let overallPct = totalTasks > 0 ? Int((Double(totalDone) / Double(totalTasks) * 100).rounded()) : 0

        var lines: [String] = []
        lines.append("CẬP NHẬT TIẾN ĐỘ — \(formatDate(bundle.generatedAt))")
        if let author = bundle.author, !author.summaryLine.isEmpty {
            lines.append("Người báo cáo: \(author.summaryLine)")
        }
        lines.append("Tổng quan: \(bundle.projects.count) dự án · Tiến độ \(overallPct)% (\(totalDone)/\(totalTasks) việc) · Giờ: \(String(format: "%.1f/%.1fh", totalAct, totalEst)) · Quá hạn: \(totalOverdue)")
        if !bundle.extraSummaryNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("")
            lines.append("Điểm nhấn: \(bundle.extraSummaryNote.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        lines.append("")

        for m in bundle.projects {
            let prefix = m.project.code.isEmpty ? "" : "[\(m.project.code)] "
            lines.append("• \(prefix)\(m.project.name) — \(m.completionPercentage)% (\(m.project.status.displayName))")
            let tasks = bundle.tasksByProject[m.project.id] ?? []
            let inProg = tasks.filter { $0.status == .inProgress || $0.status == .review }
            let overdue = tasks.filter(\.isOverdue)
            if !inProg.isEmpty {
                lines.append("  Đang xử lý: " + inProg.prefix(3).map(\.title).joined(separator: "; "))
            }
            if !overdue.isEmpty {
                lines.append("  Cần chú ý (quá hạn): " + overdue.prefix(3).map(\.title).joined(separator: "; "))
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - CSV Report (UTF-8 BOM for Vietnamese Excel)

    public static func generateCSV(bundle: ReportBundle) -> Data {
        func csvEscape(_ value: String) -> String {
            let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }

        var rows: [String] = []
        rows.append([
            "Mã dự án", "Tên dự án", "Trạng thái dự án", "Công việc",
            "Trạng thái việc", "Ưu tiên", "Thẻ", "Hạn chót", "Quá hạn",
            "Giờ dự kiến", "Giờ thực tế", "Ghi chú"
        ].map(csvEscape).joined(separator: ","))

        for m in bundle.projects {
            let tasks = bundle.tasksByProject[m.project.id] ?? []
            if tasks.isEmpty {
                rows.append([
                    m.project.code,
                    m.project.name,
                    m.project.status.displayName,
                    "(Chưa có công việc)",
                    "",
                    m.project.priority.displayName,
                    "",
                    formatDate(m.project.dueDate),
                    "Không",
                    "0",
                    "0",
                    m.project.summary
                ].map(csvEscape).joined(separator: ","))
            } else {
                for t in tasks {
                    rows.append([
                        m.project.code,
                        m.project.name,
                        m.project.status.displayName,
                        t.title,
                        t.status.displayName,
                        t.priority.displayName,
                        t.tags,
                        formatDate(t.dueDate),
                        t.isOverdue ? "Có" : "Không",
                        String(format: "%.1f", t.estimatedHours),
                        String(format: "%.1f", t.actualHours),
                        t.details
                    ].map(csvEscape).joined(separator: ","))
                }
            }
        }

        let content = "\u{FEFF}" + rows.joined(separator: "\r\n")
        return Data(content.utf8)
    }

    // MARK: - Native Vector PDF Report (CoreGraphics + AppKit)

    public static func generatePDF(bundle: ReportBundle) -> Data {
        let pageWidth: CGFloat = 595.2   // A4 width in pt
        let pageHeight: CGFloat = 841.8  // A4 height in pt
        let margin: CGFloat = 42
        let contentWidth = pageWidth - margin * 2

        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let cgContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return Data()
        }

        let nsContext = NSGraphicsContext(cgContext: cgContext, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext

        var pageNumber = 0
        var cursorY: CGFloat = margin

        func beginNewPage() {
            if pageNumber > 0 {
                drawFooter(pageNumber: pageNumber)
                cgContext.endPDFPage()
            }
            pageNumber += 1
            let box = mediaBox
            cgContext.beginPDFPage(nil)
            // Flip coordinate system for top-down layout
            cgContext.translateBy(x: 0, y: box.height)
            cgContext.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cgContext, flipped: true)
            cursorY = margin
        }

        func drawFooter(pageNumber: Int) {
            let footerAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 8.5),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
            let authorTag = bundle.author.flatMap { $0.summaryLine.isEmpty ? nil : " · \($0.summaryLine)" } ?? ""
            let left = "ProjectHub\(authorTag) • Xuất lúc \(formatDateTime(bundle.generatedAt))"
            let right = "Trang \(pageNumber)"
            (left as NSString).draw(at: CGPoint(x: margin, y: pageHeight - 28), withAttributes: footerAttrs)
            let rightSize = (right as NSString).size(withAttributes: footerAttrs)
            (right as NSString).draw(at: CGPoint(x: pageWidth - margin - rightSize.width, y: pageHeight - 28), withAttributes: footerAttrs)
        }

        func ensureSpace(_ height: CGFloat) {
            if cursorY + height > pageHeight - 46 {
                beginNewPage()
            }
        }

        @discardableResult
        func drawText(_ text: String, x: CGFloat, y: CGFloat, width: CGFloat, font: NSFont, color: NSColor = .labelColor) -> CGFloat {
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            let rect = (text as NSString).boundingRect(
                with: NSSize(width: width, height: 1000),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: attrs
            )
            (text as NSString).draw(in: CGRect(x: x, y: y, width: width, height: ceil(rect.height) + 2), withAttributes: attrs)
            return ceil(rect.height) + 2
        }

        beginNewPage()

        // Editorial Header (clean slate typography + understated left accent bar)
        let accentBar = CGRect(x: margin, y: cursorY + 2, width: 4, height: 48)
        nsColor(fromHex: bundle.author?.accentColorHex ?? "#2F66D0").setFill()
        NSBezierPath(roundedRect: accentBar, xRadius: 2, yRadius: 2).fill()

        let hasAuthorAvatar = bundle.author?.avatarImageData.flatMap { NSImage(data: $0) } != nil
        let headerTextWidth = contentWidth - 14 - (hasAuthorAvatar ? 48 : 0)

        drawText(bundle.title, x: margin + 14, y: cursorY, width: headerTextWidth, font: .boldSystemFont(ofSize: 20), color: .black)

        var subtitleParts = ["Báo cáo Tiến độ", "Xuất lúc \(formatDateTime(bundle.generatedAt))"]
        if let author = bundle.author, !author.summaryLine.isEmpty {
            subtitleParts.insert("Người lập: \(author.summaryLine)", at: 0)
        }
        drawText(
            subtitleParts.joined(separator: "  ·  "),
            x: margin + 14,
            y: cursorY + 28,
            width: headerTextWidth,
            font: .systemFont(ofSize: 9.8),
            color: .darkGray
        )

        if let avatarData = bundle.author?.avatarImageData, let avatarImg = NSImage(data: avatarData) {
            let avSize: CGFloat = 38
            let avRect = CGRect(x: pageWidth - margin - avSize, y: cursorY + 6, width: avSize, height: avSize)
            cgContext.saveGState()
            NSBezierPath(ovalIn: avRect).addClip()
            avatarImg.draw(in: avRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
            cgContext.restoreGState()
            NSColor(calibratedWhite: 0.82, alpha: 1).setStroke()
            let border = NSBezierPath(ovalIn: avRect)
            border.lineWidth = 0.75
            border.stroke()
        }
        cursorY += 60

        // Hairline divider
        cgContext.setStrokeColor(NSColor(calibratedWhite: 0.86, alpha: 1).cgColor)
        cgContext.setLineWidth(0.75)
        cgContext.move(to: CGPoint(x: margin, y: cursorY))
        cgContext.addLine(to: CGPoint(x: pageWidth - margin, y: cursorY))
        cgContext.strokePath()
        cursorY += 14

        // Quiet Executive Metric Strip
        let totalTasks = bundle.projects.reduce(0) { $0 + $1.totalTasks }
        let totalDone = bundle.projects.reduce(0) { $0 + $1.doneCount }
        let totalOverdue = bundle.projects.reduce(0) { $0 + $1.overdueCount }
        let totalActual = bundle.projects.reduce(0.0) { $0 + $1.totalActualHours }
        let overallPct = totalTasks > 0 ? Int((Double(totalDone) / Double(totalTasks) * 100).rounded()) : 0

        let kpis: [(String, String, NSColor)] = [
            ("SỐ DỰ ÁN", "\(bundle.projects.count)", .black),
            ("TIẾN ĐỘ CHUNG", "\(overallPct)%", NSColor(calibratedRed: 0.12, green: 0.54, blue: 0.40, alpha: 1)),
            ("ĐẦU VIỆC XONG", "\(totalDone) / \(totalTasks)", .black),
            ("QUÁ HẠN  ·  GIỜ", "\(totalOverdue)  ·  \(String(format: "%.1fh", totalActual))", totalOverdue > 0 ? .systemRed : .darkGray)
        ]

        let colW = contentWidth / 4
        for (idx, kpi) in kpis.enumerated() {
            let x = margin + CGFloat(idx) * colW
            if idx > 0 {
                cgContext.setStrokeColor(NSColor(calibratedWhite: 0.88, alpha: 1).cgColor)
                cgContext.setLineWidth(0.75)
                cgContext.move(to: CGPoint(x: x - 6, y: cursorY + 4))
                cgContext.addLine(to: CGPoint(x: x - 6, y: cursorY + 40))
                cgContext.strokePath()
            }
            drawText(kpi.0, x: x, y: cursorY + 2, width: colW - 10, font: .boldSystemFont(ofSize: 7.8), color: .gray)
            drawText(kpi.1, x: x, y: cursorY + 17, width: colW - 10, font: .boldSystemFont(ofSize: 16), color: kpi.2)
        }
        cursorY += 54

        if !bundle.extraSummaryNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ensureSpace(50)
            let h = drawText("Nhận xét tổng quan", x: margin, y: cursorY, width: contentWidth, font: .boldSystemFont(ofSize: 12), color: .black)
            cursorY += h + 3
            let noteH = drawText(bundle.extraSummaryNote, x: margin, y: cursorY, width: contentWidth, font: .systemFont(ofSize: 10), color: .darkGray)
            cursorY += noteH + 12
        }

        // Per-Project Sections
        for m in bundle.projects {
            ensureSpace(110)

            // Project Header Strip
            let stripRect = CGRect(x: margin, y: cursorY, width: contentWidth, height: 28)
            NSColor(calibratedRed: 0.94, green: 0.96, blue: 1.0, alpha: 1).setFill()
            NSBezierPath(roundedRect: stripRect, xRadius: 6, yRadius: 6).fill()

            let titleText = (m.project.code.isEmpty ? "" : "[\(m.project.code)] ") + m.project.name
            drawText(titleText, x: margin + 10, y: cursorY + 6, width: contentWidth - 130, font: .boldSystemFont(ofSize: 12), color: .black)
            drawText("\(m.project.status.displayName) • \(m.completionPercentage)%", x: margin + contentWidth - 120, y: cursorY + 7, width: 112, font: .boldSystemFont(ofSize: 10), color: NSColor(calibratedRed: 0.13, green: 0.34, blue: 0.84, alpha: 1))
            cursorY += 34

            // Visual Progress Bar
            let barBg = CGRect(x: margin, y: cursorY, width: contentWidth, height: 7)
            NSColor(calibratedWhite: 0.9, alpha: 1).setFill()
            NSBezierPath(roundedRect: barBg, xRadius: 3.5, yRadius: 3.5).fill()

            let fillW = max(6, contentWidth * CGFloat(max(0, min(1, m.completionRate))))
            let barFill = CGRect(x: margin, y: cursorY, width: fillW, height: 7)
            NSColor(calibratedRed: 0.13, green: 0.45, blue: 0.89, alpha: 1).setFill()
            NSBezierPath(roundedRect: barFill, xRadius: 3.5, yRadius: 3.5).fill()
            cursorY += 14

            let metaLine = "Hạn chót: \(formatDate(m.project.dueDate))  |  Việc: \(m.doneCount)/\(m.totalTasks) xong (\(m.inProgressCount) đang làm, \(m.overdueCount) quá hạn)  |  Tài nguyên: \(m.shortcutCount) Finder, \(m.cloudLinkCount) Cloud"
            cursorY += drawText(metaLine, x: margin, y: cursorY, width: contentWidth, font: .systemFont(ofSize: 9.2), color: .darkGray) + 6

            // Milestones
            let milestones = bundle.milestonesByProject[m.project.id] ?? []
            if !milestones.isEmpty {
                ensureSpace(26)
                cursorY += drawText("Mốc quan trọng:", x: margin, y: cursorY, width: contentWidth, font: .boldSystemFont(ofSize: 10), color: .black) + 2
                for ms in milestones {
                    ensureSpace(18)
                    let bullet = ms.isCompleted ? "✓" : "○"
                    cursorY += drawText("  \(bullet) \(ms.title)  (Hạn: \(formatDate(ms.dueDate)))", x: margin, y: cursorY, width: contentWidth, font: .systemFont(ofSize: 9.5), color: ms.isCompleted ? .darkGray : .black) + 2
                }
                cursorY += 4
            }

            // Tasks table
            let tasks = bundle.tasksByProject[m.project.id] ?? []
            if !tasks.isEmpty {
                ensureSpace(34)
                let headerBg = CGRect(x: margin, y: cursorY, width: contentWidth, height: 18)
                NSColor(calibratedWhite: 0.93, alpha: 1).setFill()
                NSBezierPath(rect: headerBg).fill()

                drawText("Công việc", x: margin + 6, y: cursorY + 3, width: 222, font: .boldSystemFont(ofSize: 8.6), color: .black)
                drawText("Trạng thái", x: margin + 232, y: cursorY + 3, width: 72, font: .boldSystemFont(ofSize: 8.6), color: .black)
                drawText("Ưu tiên", x: margin + 308, y: cursorY + 3, width: 52, font: .boldSystemFont(ofSize: 8.6), color: .black)
                drawText("Hạn chót", x: margin + 364, y: cursorY + 3, width: 66, font: .boldSystemFont(ofSize: 8.6), color: .black)
                drawText("Giờ (TT/DK)", x: margin + 434, y: cursorY + 3, width: 72, font: .boldSystemFont(ofSize: 8.6), color: .black)
                cursorY += 21

                for task in tasks {
                    ensureSpace(20)
                    let subs = bundle.subtasksByTask[task.id] ?? []
                    let subSuffix = subs.isEmpty ? "" : " [\(subs.filter(\.isCompleted).count)/\(subs.count)]"
                    let title = task.title + subSuffix + (task.isOverdue ? " [QUÁ HẠN]" : "")
                    let rowH = drawText(title, x: margin + 6, y: cursorY, width: 222, font: .systemFont(ofSize: 8.9), color: task.isOverdue ? .systemRed : .black)
                    drawText(task.status.displayName, x: margin + 232, y: cursorY, width: 72, font: .systemFont(ofSize: 8.8), color: .darkGray)
                    drawText(task.priority.displayName, x: margin + 308, y: cursorY, width: 52, font: .systemFont(ofSize: 8.8), color: .darkGray)
                    drawText(formatDate(task.dueDate), x: margin + 364, y: cursorY, width: 66, font: .systemFont(ofSize: 8.8), color: .darkGray)
                    drawText(String(format: "%.1f/%.1fh", task.actualHours, task.estimatedHours), x: margin + 434, y: cursorY, width: 72, font: .systemFont(ofSize: 8.6), color: .darkGray)
                    cursorY += max(rowH, 14) + 3

                    // Subtle row divider
                    cgContext.setStrokeColor(NSColor(calibratedWhite: 0.9, alpha: 1).cgColor)
                    cgContext.setLineWidth(0.5)
                    cgContext.move(to: CGPoint(x: margin, y: cursorY - 1))
                    cgContext.addLine(to: CGPoint(x: pageWidth - margin, y: cursorY - 1))
                    cgContext.strokePath()
                }
            }
            cursorY += 14
        }

        drawFooter(pageNumber: pageNumber)
        cgContext.endPDFPage()
        cgContext.closePDF()
        NSGraphicsContext.restoreGraphicsState()

        return pdfData as Data
    }

    private static func nsColor(fromHex hex: String) -> NSColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        guard cleaned.count == 6 else {
            return NSColor(calibratedRed: 0.18, green: 0.40, blue: 0.82, alpha: 1.0)
        }
        let r = CGFloat((int >> 16) & 0xFF) / 255.0
        let g = CGFloat((int >> 8) & 0xFF) / 255.0
        let b = CGFloat(int & 0xFF) / 255.0
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
    }
}
