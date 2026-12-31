import ProjectHubCore
import SwiftUI

struct ReportsView: View {
    @Bindable var store: AppStore
    @State private var selectedProjectId: UUID? = nil
    @State private var extraNote: String = ""
    @State private var previewMode: Int = 0 // 0 = PDF, 1 = Markdown

    private var reportBundle: ReportBundle {
        store.buildReportBundle(projectId: selectedProjectId, extraNote: extraNote)
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left Publishing Inspector Rail
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Báo cáo")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                        Text("Xem trước trực tiếp & xuất tài liệu gửi quản lý hoặc khách hàng.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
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
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("CHẾ ĐỘ XEM TRƯỚC")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Picker("Chế độ xem", selection: $previewMode) {
                            Text("Bản in PDF").tag(0)
                            Text("Markdown").tag(1)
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
                            .frame(height: 130)
                            .padding(7)
                            .scrollContentBackground(.hidden)
                            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(UIStyle.hairline))
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("XUẤT TỆP")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        Button {
                            store.exportPDFReport(projectId: selectedProjectId, extraNote: extraNote)
                        } label: {
                            Label("Lưu bản in PDF...", systemImage: "doc.richtext")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            Task { await store.uploadPDFReportToOneDrive(projectId: selectedProjectId, extraNote: extraNote) }
                        } label: {
                            Label("Lưu PDF vào OneDrive", systemImage: "icloud.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        HStack(spacing: 8) {
                            Button {
                                store.exportMarkdownReport(projectId: selectedProjectId, extraNote: extraNote)
                            } label: {
                                Text("Markdown (.md)")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)

                            Button {
                                store.exportCSVReport(projectId: selectedProjectId, extraNote: extraNote)
                            } label: {
                                Text("CSV Excel")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }

                        Button {
                            let md = ReportGenerator.generateMarkdown(bundle: reportBundle)
                            MacOSBridge.copyToClipboard(md)
                            store.showToast("Đã copy nội dung Markdown vào Clipboard")
                        } label: {
                            Label("Copy Markdown", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    }
                }
                .padding(22)
            }
            .frame(width: 300)
            .background(UIStyle.surfaceBg)

            Divider()

            // Right Full-Height Document Canvas
            if previewMode == 0 {
                PDFPreviewRepresentable(data: ReportGenerator.generatePDF(bundle: reportBundle))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let md = ReportGenerator.generateMarkdown(bundle: reportBundle)
                ScrollView {
                    Text(md)
                        .font(.system(size: 13, design: .monospaced))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                        .frame(maxWidth: 760, alignment: .leading)
                        .padding(32)
                        .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(UIStyle.hairline))
                        .padding(28)
                        .frame(maxWidth: .infinity)
                }
                .background(Color(nsColor: .underPageBackgroundColor))
            }
        }
    }
}
