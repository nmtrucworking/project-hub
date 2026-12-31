import Charts
import ProjectHubCore
import SwiftUI

private struct StatusChartDatum: Identifiable {
    let id: String
    let label: String
    let count: Int
    let color: Color
}

private struct HoursChartDatum: Identifiable {
    let id: String
    let projectLabel: String
    let series: String
    let hours: Double
}

struct ReportsView: View {
    @Bindable var store: AppStore
    @State private var selectedProjectId: UUID? = nil
    @State private var onlyActiveProjects: Bool = false
    @State private var extraNote: String = ""
    @State private var previewMode: Int = 0 // 0 = PDF, 1 = Swift Charts Analytics, 2 = Markdown
    @Environment(\.appTheme) private var theme

    private var currentBundle: ReportBundle {
        store.buildReportBundle(
            projectId: selectedProjectId,
            onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
            extraNote: extraNote
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Báo cáo & Biểu đồ")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                        Text("Phân tích Swift Charts, xem trước PDF & xuất tài liệu gửi quản lý.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("PHẠM VI")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Picker("Phạm vi", selection: $selectedProjectId) {
                            Text("Toàn bộ dự án (\(store.projects.count))").tag(UUID?.none)
                            ForEach(store.projects) { p in
                                Text(p.name).tag(UUID?.some(p.id))
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: .infinity)

                        if selectedProjectId == nil {
                            Toggle("Chỉ dự án đang hoạt động", isOn: $onlyActiveProjects)
                                .toggleStyle(.checkbox)
                                .font(.caption)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("CHẾ ĐỘ XEM")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Picker("Chế độ xem", selection: $previewMode) {
                            Text("PDF").tag(0)
                            Text("Biểu đồ").tag(1)
                            Text("Markdown").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("NHẬN XÉT ĐIỀU HÀNH")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        TextEditor(text: $extraNote)
                            .font(.system(size: 12.5))
                            .lineSpacing(3)
                            .frame(height: 120)
                            .padding(7)
                            .scrollContentBackground(.hidden)
                            .background(theme.elevatedBg, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.hairline))
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("XUẤT TỆP & CHIA SẺ")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Button {
                            store.exportPDFReport(
                                projectId: selectedProjectId,
                                onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
                                extraNote: extraNote
                            )
                        } label: {
                            Label("Lưu bản in PDF...", systemImage: "doc.richtext")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            Task {
                                await store.uploadPDFReportToOneDrive(
                                    projectId: selectedProjectId,
                                    onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
                                    extraNote: extraNote
                                )
                            }
                        } label: {
                            Label("Lưu PDF vào OneDrive", systemImage: "icloud.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        HStack(spacing: 8) {
                            Button {
                                store.exportMarkdownReport(
                                    projectId: selectedProjectId,
                                    onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
                                    extraNote: extraNote
                                )
                            } label: {
                                Text("Markdown (.md)")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)

                            Button {
                                store.exportCSVReport(
                                    projectId: selectedProjectId,
                                    onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
                                    extraNote: extraNote
                                )
                            } label: {
                                Text("CSV Excel")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }

                        VStack(spacing: 6) {
                            Button {
                                let summary = ReportGenerator.generateWeeklySummary(bundle: currentBundle)
                                MacOSBridge.copyToClipboard(summary)
                                store.showToast("Đã copy bản Tóm tắt tuần (sẵn sàng gửi Email/Chat)")
                            } label: {
                                Label("Copy Tóm tắt tuần nhanh", systemImage: "text.quote")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                let md = ReportGenerator.generateMarkdown(bundle: currentBundle)
                                MacOSBridge.copyToClipboard(md)
                                store.showToast("Đã copy nội dung Markdown vào Clipboard")
                            } label: {
                                Label("Copy toàn bộ Markdown", systemImage: "doc.on.doc")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(22)
            }
            .frame(width: 306)
            .background(theme.surfaceBg)

            Divider()

            if previewMode == 0 {
                AsyncPDFPreview(
                    store: store,
                    projectId: selectedProjectId,
                    onlyActiveProjects: selectedProjectId == nil && onlyActiveProjects,
                    extraNote: extraNote
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if previewMode == 1 {
                analyticsDashboardView(bundle: currentBundle)
            } else {
                let md = ReportGenerator.generateMarkdown(bundle: currentBundle)
                ScrollView {
                    Text(md)
                        .font(.system(size: 13, design: .monospaced))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: 760, alignment: .leading)
                        .padding(32)
                        .background(theme.elevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.hairline))
                        .padding(28)
                        .frame(maxWidth: .infinity)
                }
                .background(theme.canvasBg)
            }
        }
    }

    // MARK: - Swift Charts Analytics Studio

    private func analyticsDashboardView(bundle: ReportBundle) -> some View {
        let totalTasks = bundle.projects.reduce(0) { $0 + $1.totalTasks }
        let totalDone = bundle.projects.reduce(0) { $0 + $1.doneCount }
        let totalTodo = bundle.projects.reduce(0) { $0 + $1.todoCount }
        let totalInProgress = bundle.projects.reduce(0) { $0 + $1.inProgressCount }
        let totalReview = bundle.projects.reduce(0) { $0 + $1.reviewCount }
        let totalOverdue = bundle.projects.reduce(0) { $0 + $1.overdueCount }
        let totalEst = bundle.projects.reduce(0.0) { $0 + $1.totalEstimatedHours }
        let totalAct = bundle.projects.reduce(0.0) { $0 + $1.totalActualHours }
        let totalMs = bundle.projects.reduce(0) { $0 + $1.totalMilestones }
        let doneMs = bundle.projects.reduce(0) { $0 + $1.completedMilestones }
        let overallPct = totalTasks > 0 ? Int((Double(totalDone) / Double(totalTasks) * 100).rounded()) : 0

        let statusData: [StatusChartDatum] = [
            StatusChartDatum(id: "todo", label: "Cần làm", count: totalTodo, color: .secondary),
            StatusChartDatum(id: "inProgress", label: "Đang làm", count: totalInProgress, color: theme.accent),
            StatusChartDatum(id: "review", label: "Chờ duyệt", count: totalReview, color: UIStyle.indigo),
            StatusChartDatum(id: "done", label: "Hoàn thành", count: totalDone, color: UIStyle.success)
        ]

        var hoursData: [HoursChartDatum] = []
        for m in bundle.projects {
            let label = m.project.code.isEmpty ? String(m.project.name.prefix(14)) : m.project.code
            hoursData.append(HoursChartDatum(id: "\(m.project.id)-est", projectLabel: label, series: "Dự kiến", hours: m.totalEstimatedHours))
            hoursData.append(HoursChartDatum(id: "\(m.project.id)-act", projectLabel: label, series: "Thực tế", hours: m.totalActualHours))
        }

        let overdueTasks = bundle.projects.flatMap { m in
            (bundle.tasksByProject[m.project.id] ?? []).filter(\.isOverdue).map { (m.project, $0) }
        }

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // KPI Summary Strip
                HairlineSurface(cornerRadius: 10) {
                    HStack(spacing: 0) {
                        kpiTile(title: "Tiến độ tổng", value: "\(overallPct)%", meta: "\(totalDone)/\(totalTasks) đầu việc", accent: UIStyle.success)
                        Divider().frame(height: 36)
                        kpiTile(title: "Giờ thực tế / dự kiến", value: String(format: "%.1fh", totalAct), meta: String(format: "trên %.1fh dự kiến", totalEst), accent: theme.accent)
                        Divider().frame(height: 36)
                        kpiTile(title: "Mốc quan trọng", value: "\(doneMs)/\(totalMs)", meta: "mốc đã hoàn thành", accent: .primary)
                        Divider().frame(height: 36)
                        kpiTile(title: "Cần chú ý (Quá hạn)", value: "\(totalOverdue)", meta: totalOverdue == 0 ? "Không có trễ hạn" : "đầu việc quá hạn", accent: totalOverdue > 0 ? UIStyle.danger : UIStyle.success)
                    }
                }

                // 2-column Charts Grid
                HStack(alignment: .top, spacing: 20) {
                    CleanSection("Phân bổ trạng thái công việc") {
                        HairlineSurface(cornerRadius: 10, padding: 16) {
                            if totalTasks == 0 {
                                Text("Chưa có dữ liệu công việc.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 200)
                            } else {
                                Chart(statusData) { item in
                                    BarMark(
                                        x: .value("Trạng thái", item.label),
                                        y: .value("Số lượng", item.count)
                                    )
                                    .foregroundStyle(item.color)
                                    .cornerRadius(6)
                                    .annotation(position: .top) {
                                        Text("\(item.count)")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(height: 220)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    CleanSection("Giờ dự kiến vs Giờ thực tế") {
                        HairlineSurface(cornerRadius: 10, padding: 16) {
                            if hoursData.allSatisfy({ $0.hours == 0 }) {
                                Text("Chưa ghi nhận giờ dự kiến hoặc giờ thực tế.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, minHeight: 200)
                            } else {
                                Chart(hoursData) { item in
                                    BarMark(
                                        x: .value("Dự án", item.projectLabel),
                                        y: .value("Giờ", item.hours)
                                    )
                                    .foregroundStyle(by: .value("Loại", item.series))
                                    .position(by: .value("Loại", item.series))
                                    .cornerRadius(4)
                                }
                                .chartForegroundStyleScale([
                                    "Dự kiến": Color(hex: "#94A3B8"),
                                    "Thực tế": theme.accent
                                ])
                                .frame(height: 220)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                // Project Completion Breakdown
                CleanSection("Tiến độ theo từng dự án", count: bundle.projects.count) {
                    HairlineSurface(cornerRadius: 10, padding: 16) {
                        if bundle.projects.isEmpty {
                            Text("Không có dự án trong phạm vi đã chọn.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Chart(bundle.projects, id: \.project.id) { item in
                                BarMark(
                                    x: .value("Tiến độ %", item.completionPercentage),
                                    y: .value("Dự án", item.project.name)
                                )
                                .foregroundStyle(Color(hex: item.project.colorHex))
                                .cornerRadius(5)
                                .annotation(position: .trailing) {
                                    Text("\(item.completionPercentage)% (\(item.doneCount)/\(item.totalTasks))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .chartXScale(domain: 0...118)
                            .frame(height: max(120, CGFloat(bundle.projects.count * 38)))
                        }
                    }
                }

                // Overdue Risk List
                if !overdueTasks.isEmpty {
                    CleanSection("Danh sách công việc quá hạn cần xử lý", count: overdueTasks.count) {
                        HairlineSurface(cornerRadius: 10) {
                            VStack(spacing: 0) {
                                ForEach(Array(overdueTasks.enumerated()), id: \.element.1.id) { idx, pair in
                                    let (proj, task) = pair
                                    HStack(spacing: 10) {
                                        Circle()
                                            .fill(Color(hex: "#D13B3B"))
                                            .frame(width: 6.5, height: 6.5)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(task.title).font(.system(size: 13, weight: .medium))
                                            Text(proj.name).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text("Hạn: \(UIStyle.shortDate(task.dueDate))")
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(Color(hex: "#D13B3B"))
                                        Button("Mở dự án") {
                                            store.selectedSection = .project(proj.id)
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    if idx < overdueTasks.count - 1 {
                                        Divider().padding(.leading, 30)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(26)
            .frame(maxWidth: 1060, alignment: .leading)
        }
        .background(theme.canvasBg)
    }

    private func kpiTile(title: String, value: String, meta: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 21, weight: .semibold).monospacedDigit())
                .foregroundStyle(accent)
            Text(meta)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
