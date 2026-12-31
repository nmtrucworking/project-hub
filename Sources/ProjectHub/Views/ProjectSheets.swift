import AppKit
import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Project Editor Sheet

struct ProjectEditorSheet: View {
    @Bindable var store: AppStore
    let project: Project?
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var code = ""
    @State private var summary = ""
    @State private var clientOrOwner = ""
    @State private var status: ProjectStatus = .active
    @State private var priority: PriorityLevel = .medium
    @State private var colorHex = "#2F66D0"
    @State private var iconName = "square.grid.2x2.fill"
    @State private var logoImageData: Data? = nil
    @State private var isLogoDropTargeted = false
    @State private var hasDueDate = false
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 14, to: Date()) ?? Date()
    @State private var selectedTemplate: ProjectTemplate = .blank
    @State private var attachedFolderURL: URL? = nil
    @State private var showAdvancedOptions = false
    @FocusState private var nameFocused: Bool

    private var accentColor: Color { Color(hex: colorHex) }
    private var logoCacheKey: String {
        project?.id.uuidString ?? "project-editor-draft"
    }
    private var displayCodeBadge: String? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let suggested = SmartProjectCodeGenerator.suggest(from: name)
        return suggested.isEmpty ? nil : suggested
    }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: project == nil ? "Tạo Dự án Mới" : "Chỉnh sửa Dự án",
                subtitle: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (project == nil ? "Chỉ cần gõ tên và nhấn Enter — mọi thứ khác có thể chỉnh sau" : "Thiết lập logo, màu nhận diện và thông tin dự án")
                    : name.trimmingCharacters(in: .whitespacesAndNewlines),
                codeBadge: displayCodeBadge,
                onClose: { dismiss() }
            ) {
                ProjectLogoView(
                    cacheKey: logoCacheKey,
                    logoImageData: logoImageData,
                    iconName: iconName,
                    colorHex: colorHex,
                    size: 36
                )
            }

            Form {
                Section(project == nil ? "Tạo nhanh" : "Thông tin chung") {
                    TextField("Tên dự án *", text: $name, prompt: Text("VD: Triển khai Hệ thống ERP — nhấn Enter để tạo ngay"))
                        .focused($nameFocused)
                        .onSubmit { saveProject() }

                    if project == nil {
                        LabeledContent("Thư mục gốc (tùy chọn)") {
                            HStack(spacing: 8) {
                                if let folder = attachedFolderURL {
                                    Text(UIStyle.prettyPath(folder.path))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Button {
                                        attachedFolderURL = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button("Chọn thư mục Finder...") {
                                        if let picked = MacOSBridge.pickFilesOrFolders(allowFiles: false, allowDirectories: true, allowsMultiple: false, prompt: "Gắn thư mục dự án").first {
                                            attachedFolderURL = picked
                                            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                                name = picked.lastPathComponent
                                            }
                                        }
                                    }
                                    .controlSize(.small)
                                }
                            }
                        }
                    }

                    LabeledContent("Màu nhận diện") {
                        FreeColorPickerRow(
                            selectedHex: $colorHex,
                            quickSwatches: UIStyle.projectColors,
                            recentColors: store.userProfile.recentColorsHex,
                            onCommitColor: { hex in
                                colorHex = hex
                            },
                            onRecordRecent: { hex in
                                store.recordRecentColor(hex)
                            }
                        )
                    }

                    Toggle("Có hạn chót (Deadline)", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Ngày đến hạn", selection: $dueDate, displayedComponents: .date)
                    }
                }

                if project == nil {
                    Section("Mẫu khởi tạo nhanh (Template)") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ProjectTemplate.allCases) { tpl in
                                    let active = selectedTemplate == tpl
                                    let tplColor = Color(hex: tpl.defaultColorHex)
                                    Button {
                                        selectedTemplate = tpl
                                        colorHex = tpl.defaultColorHex
                                        iconName = tpl.defaultIcon
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 5) {
                                                Image(systemName: tpl.defaultIcon)
                                                    .font(.caption)
                                                    .foregroundStyle(tplColor)
                                                Text(tpl.displayName)
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(.primary)
                                                    .lineLimit(1)
                                            }
                                            Text(tpl.subtitle)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                                .multilineTextAlignment(.leading)
                                        }
                                        .padding(9)
                                        .frame(width: 164, alignment: .leading)
                                        .background(
                                            active ? tplColor.opacity(0.12) : UIStyle.subtleFill,
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(active ? tplColor : UIStyle.hairline, lineWidth: active ? 1.5 : 0.75)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section {
                    DisclosureGroup(
                        project == nil ? "Tùy chỉnh thêm (Mã dự án, mô tả, logo, ưu tiên...)" : "Chi tiết, Logo & Nhận diện",
                        isExpanded: $showAdvancedOptions
                    ) {
                        TextField("Mã dự án", text: $code, prompt: Text(displayCodeBadge.map { "Tự gợi ý: \($0)" } ?? "VD: PRJ-01"))
                        TextField("Khách hàng / Phụ trách", text: $clientOrOwner, prompt: Text("VD: Nội bộ, Phòng Kỹ thuật..."))

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Mô tả ngắn")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            ZStack(alignment: .topLeading) {
                                if summary.isEmpty {
                                    Text("Mục tiêu, phạm vi hoặc ghi chú tóm tắt cho dự án...")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 7)
                                        .allowsHitTesting(false)
                                }
                                TextEditor(text: $summary)
                                    .font(.system(size: 12.5))
                                    .scrollContentBackground(.hidden)
                                    .padding(2)
                            }
                            .frame(minHeight: 56, maxHeight: 100)
                            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline, lineWidth: 0.75))
                        }

                        Picker("Trạng thái", selection: $status) {
                            ForEach(ProjectStatus.allCases) { st in
                                Label(st.displayName, systemImage: st.systemImage).tag(st)
                            }
                        }
                        Picker("Ưu tiên", selection: $priority) {
                            ForEach(PriorityLevel.allCases) { pr in
                                Text(pr.displayName).tag(pr)
                            }
                        }
                        .pickerStyle(.segmented)

                        HStack(spacing: 14) {
                            ZStack {
                                ProjectLogoView(
                                    cacheKey: logoCacheKey,
                                    logoImageData: logoImageData,
                                    iconName: iconName,
                                    colorHex: colorHex,
                                    size: 46
                                )
                                if isLogoDropTargeted {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .strokeBorder(accentColor, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                                        .frame(width: 50, height: 50)
                                }
                            }
                            .onDrop(of: [.fileURL, .image], isTargeted: $isLogoDropTargeted) { providers in
                                handleLogoDrop(providers)
                            }
                            .help("Kéo-thả ảnh logo vào đây")

                            VStack(alignment: .leading, spacing: 4) {
                                Text(logoImageData == nil ? "Logo dự án (Ảnh hoặc Biểu tượng)" : "Đang dùng ảnh logo tùy chỉnh")
                                    .font(.system(size: 12.5, weight: .medium))
                                HStack(spacing: 6) {
                                    Button("Chọn ảnh...") {
                                        if let url = MacOSBridge.pickAvatarImage(prompt: "Chọn logo dự án"),
                                           let processed = MacOSBridge.processLogoImage(from: url, maxDimension: 256) {
                                            logoImageData = processed
                                        }
                                    }
                                    .controlSize(.small)

                                    Button("Dán ảnh") {
                                        if let img = MacOSBridge.avatarImageFromPasteboard(),
                                           let processed = MacOSBridge.processLogoImage(nsImage: img, maxDimension: 256) {
                                            logoImageData = processed
                                        } else {
                                            store.showToast("Clipboard hiện không có ảnh để dán.", isError: true)
                                        }
                                    }
                                    .controlSize(.small)

                                    if logoImageData != nil {
                                        Button("Dùng biểu tượng", role: .destructive) {
                                            logoImageData = nil
                                        }
                                        .controlSize(.small)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("Biểu tượng mặc định")
                                .font(.system(size: 12.5))
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 7)], spacing: 7) {
                                ForEach(UIStyle.projectIcons, id: \.self) { sym in
                                    let active = iconName == sym
                                    Button {
                                        iconName = sym
                                    } label: {
                                        Image(systemName: sym)
                                            .font(.system(size: 14, weight: .medium))
                                            .frame(width: 34, height: 32)
                                            .background(
                                                active ? accentColor.opacity(0.18) : UIStyle.subtleFill,
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(active ? accentColor : UIStyle.hairline, lineWidth: active ? 1.4 : 0.75)
                                            )
                                            .foregroundStyle(active ? accentColor : .secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .opacity(logoImageData == nil ? 1.0 : 0.55)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: project == nil ? "Tạo Dự án" : "Lưu thay đổi",
                primaryDisabled: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: accentColor,
                onCancel: { dismiss() },
                onPrimary: saveProject
            )
        }
        .adaptiveModalFrame(
            minWidth: 480,
            idealWidth: 580,
            maxWidth: 860,
            minHeight: project == nil ? 390 : 480,
            idealHeight: project == nil ? 450 : 620,
            maxHeight: 880
        )
        .onAppear {
            if let p = project {
                name = p.name
                code = p.code
                summary = p.summary
                clientOrOwner = p.clientOrOwner
                status = p.status
                priority = p.priority
                colorHex = p.colorHex
                iconName = p.iconName
                logoImageData = p.logoImageData
                hasDueDate = p.dueDate != nil
                dueDate = p.dueDate ?? Date()
                showAdvancedOptions = true
            } else {
                let tpl = store.userProfile.defaultProjectTemplate
                selectedTemplate = tpl
                colorHex = tpl == .blank ? store.resolvedAccentHex : tpl.defaultColorHex
                iconName = tpl.defaultIcon
                hasDueDate = false
                showAdvancedOptions = false
                if store.userProfile.defaultOwnerForNewProjects {
                    let owner = store.userProfile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !owner.isEmpty {
                        clientOrOwner = owner
                    }
                }
                nameFocused = true
            }
        }
    }

    private func saveProject() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if var item = project {
            item.name = trimmed
            item.code = code.trimmingCharacters(in: .whitespacesAndNewlines)
            item.summary = summary
            item.clientOrOwner = clientOrOwner
            item.status = status
            item.priority = priority
            item.colorHex = colorHex
            item.iconName = iconName
            item.logoImageData = logoImageData
            item.dueDate = hasDueDate ? dueDate : nil
            store.saveProject(item, selectAfterSave: false)
        } else {
            store.createProject(
                from: selectedTemplate,
                name: trimmed,
                code: code.trimmingCharacters(in: .whitespacesAndNewlines),
                summary: summary,
                clientOrOwner: clientOrOwner,
                status: status,
                priority: priority,
                colorHex: colorHex,
                iconName: iconName,
                logoImageData: logoImageData,
                dueDate: hasDueDate ? dueDate : nil,
                initialFolderURL: attachedFolderURL
            )
        }
        dismiss()
    }

    private func handleLogoDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else {
                        url = item as? URL
                    }
                    if let url, let processed = MacOSBridge.processLogoImage(from: url, maxDimension: 256) {
                        Task { @MainActor in logoImageData = processed }
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    if let data, let processed = MacOSBridge.processLogoImage(from: data, maxDimension: 256) {
                        Task { @MainActor in logoImageData = processed }
                    }
                }
                return true
            }
        }
        return false
    }
}

// MARK: - Task Editor Sheet

struct TaskEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let task: TaskItem?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProjectId: UUID
    @State private var title = ""
    @State private var details = ""
    @State private var status: TaskStatus = .todo
    @State private var priority: PriorityLevel = .medium
    @State private var tags = ""
    @State private var hasDueDate = true
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    @State private var estimatedHours: Double = 2.0
    @State private var actualHours: Double = 0.0
    @State private var newSubtaskTitle = ""
    @State private var draftSubtasks: [String] = []
    @FocusState private var titleFocused: Bool

    init(store: AppStore, projectId: UUID, task: TaskItem?) {
        self.store = store
        self.projectId = projectId
        self.task = task
        _selectedProjectId = State(initialValue: task?.projectId ?? projectId)
    }

    private var currentProject: Project? {
        store.project(for: selectedProjectId)
    }

    private var projectAccent: Color {
        currentProject.map { Color(hex: $0.colorHex) } ?? store.accentColor
    }

    private var existingSubtasks: [TaskSubtask] {
        guard let task else { return [] }
        return store.subtasks(for: task.id)
    }

    private var parsedTags: [String] {
        tags.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: task == nil ? "Thêm Công việc" : "Chỉnh sửa Công việc",
                subtitle: currentProject?.name ?? "Dự án",
                codeBadge: currentProject.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let currentProject {
                    ProjectLogoView(project: currentProject, size: 34)
                } else {
                    Image(systemName: "checklist")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 34, height: 34)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            } trailing: {
                if let task {
                    let isTimed = store.activeTimer?.taskId == task.id
                    Button {
                        if isTimed { store.stopAndLogTimer() } else { store.startTimer(for: task) }
                    } label: {
                        Label(
                            isTimed ? "Dừng & lưu giờ" : "Bấm giờ",
                            systemImage: isTimed ? "stop.circle.fill" : "play.circle"
                        )
                    }
                    .buttonStyle(.bordered)
                    .tint(isTimed ? UIStyle.danger : projectAccent)
                    .controlSize(.small)
                }
            }

            Form {
                Section("Thông tin công việc") {
                    if store.projects.count > 1 {
                        Picker("Thuộc dự án", selection: $selectedProjectId) {
                            ForEach(store.projects) { p in
                                Text(p.code.isEmpty ? p.name : "[\(p.code)] \(p.name)")
                                    .tag(p.id)
                            }
                        }
                    }

                    TextField("Tiêu đề công việc *", text: $title, prompt: Text("Nhập tên công việc cần thực hiện..."))
                        .focused($titleFocused)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Mô tả chi tiết")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        ZStack(alignment: .topLeading) {
                            if details.isEmpty {
                                Text("Ghi chú bối cảnh, tiêu chí hoàn thành hoặc đường dẫn liên quan...")
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 7)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $details)
                                .font(.system(size: 12.5))
                                .scrollContentBackground(.hidden)
                                .padding(2)
                        }
                        .frame(minHeight: 78, maxHeight: 140)
                        .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline, lineWidth: 0.75))
                    }
                }

                Section("Trạng thái & Phân loại") {
                    Picker("Trạng thái", selection: $status) {
                        ForEach(TaskStatus.allCases) { st in
                            Text(st.displayName).tag(st)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Ưu tiên", selection: $priority) {
                        ForEach(PriorityLevel.allCases) { pr in
                            Text(pr.displayName).tag(pr)
                        }
                    }
                    .pickerStyle(.segmented)

                    TextField("Thẻ", text: $tags, prompt: Text("Ngăn cách bằng dấu phẩy, VD: Design, API, QA"))

                    if !parsedTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(parsedTags, id: \.self) { tag in
                                    TagPill(text: tag, fontSize: 11)
                                }
                            }
                        }
                    }
                }

                Section("Lịch trình & Thời gian") {
                    Toggle("Có hạn chót", isOn: $hasDueDate)

                    if hasDueDate {
                        DatePicker("Hạn hoàn thành", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])

                        LabeledContent("Chọn nhanh hạn") {
                            HStack(spacing: 6) {
                                quickDueButton("Hôm nay", daysOffset: 0)
                                quickDueButton("Ngày mai", daysOffset: 1)
                                quickDueButton("+3 ngày", daysOffset: 3)
                                quickDueButton("+7 ngày", daysOffset: 7)
                            }
                        }
                    }

                    LabeledContent("Giờ dự kiến") {
                        HStack(spacing: 6) {
                            TextField("", value: $estimatedHours, format: .number.precision(.fractionLength(0...2)))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                            Stepper("", value: $estimatedHours, in: 0...500, step: 0.5)
                                .labelsHidden()
                            Text("giờ")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    LabeledContent("Giờ thực tế") {
                        HStack(spacing: 6) {
                            TextField("", value: $actualHours, format: .number.precision(.fractionLength(0...2)))
                                .textFieldStyle(.roundedBorder)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 72)
                            Stepper("", value: $actualHours, in: 0...500, step: 0.5)
                                .labelsHidden()
                            Text("giờ")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    HStack(spacing: 8) {
                        TextField("Thêm mục con (Checklist), nhấn Enter...", text: $newSubtaskTitle)
                            .onSubmit { addSubtaskItem() }
                        Button("Thêm") { addSubtaskItem() }
                            .controlSize(.small)
                            .disabled(newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if task != nil {
                        if existingSubtasks.isEmpty {
                            Text("Chưa có mục checklist nào.")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        } else {
                            ForEach(existingSubtasks) { sub in
                                HStack(spacing: 9) {
                                    Button {
                                        store.toggleSubtask(sub)
                                    } label: {
                                        Image(systemName: sub.isCompleted ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 14))
                                            .foregroundStyle(sub.isCompleted ? UIStyle.success : .secondary)
                                    }
                                    .buttonStyle(.plain)

                                    Text(sub.title)
                                        .font(.system(size: 13))
                                        .strikethrough(sub.isCompleted)
                                        .foregroundStyle(sub.isCompleted ? .secondary : .primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    Button {
                                        store.deleteSubtask(sub)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 1)
                            }
                        }
                    } else if !draftSubtasks.isEmpty {
                        ForEach(Array(draftSubtasks.enumerated()), id: \.offset) { idx, subTitle in
                            HStack(spacing: 9) {
                                Image(systemName: "circle")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                                Text(subTitle)
                                    .font(.system(size: 13))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button {
                                    draftSubtasks.remove(at: idx)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 1)
                        }
                    }
                } header: {
                    HStack(spacing: 6) {
                        Text("Checklist / Việc con")
                        if task != nil && !existingSubtasks.isEmpty {
                            Text("\(existingSubtasks.filter(\.isCompleted).count)/\(existingSubtasks.count)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(existingSubtasks.allSatisfy(\.isCompleted) ? UIStyle.success : .secondary)
                        } else if task == nil && !draftSubtasks.isEmpty {
                            Text("\(draftSubtasks.count)")
                                .font(.caption2.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: task == nil ? "Tạo công việc" : "Lưu thay đổi",
                primaryDisabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: { saveTask(keepOpen: false) }
            ) {
                if let task {
                    Button("Xóa việc", role: .destructive) {
                        store.deleteTask(task)
                        dismiss()
                    }
                } else {
                    Button("Tạo & thêm tiếp") {
                        saveTask(keepOpen: true)
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 500,
            idealWidth: 620,
            maxWidth: 900,
            minHeight: 480,
            idealHeight: 650,
            maxHeight: 880
        )
        .onAppear {
            if let t = task {
                selectedProjectId = t.projectId
                title = t.title
                details = t.details
                status = t.status
                priority = t.priority
                tags = t.tags
                hasDueDate = t.dueDate != nil
                dueDate = t.dueDate ?? Date()
                estimatedHours = t.estimatedHours
                actualHours = t.actualHours
            } else {
                selectedProjectId = projectId
                titleFocused = true
            }
        }
    }

    private func quickDueButton(_ label: String, daysOffset: Int) -> some View {
        Button(label) {
            let cal = Calendar.current
            let base = cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date()
            dueDate = cal.date(byAdding: .day, value: daysOffset, to: base) ?? base
        }
        .buttonStyle(.bordered)
        .controlSize(.mini)
    }

    private func saveTask(keepOpen: Bool = false) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = task ?? TaskItem(projectId: selectedProjectId, title: trimmed)
        item.projectId = selectedProjectId
        item.title = trimmed
        item.details = details
        item.status = status
        item.priority = priority
        item.tags = tags
        item.dueDate = hasDueDate ? dueDate : nil
        item.estimatedHours = max(0, estimatedHours)
        item.actualHours = max(0, actualHours)
        store.saveTask(item)
        if task == nil {
            for (idx, subTitle) in draftSubtasks.enumerated() {
                store.saveSubtask(TaskSubtask(taskId: item.id, title: subTitle, sortOrder: idx))
            }
        }
        if keepOpen && task == nil {
            title = ""
            details = ""
            draftSubtasks = []
            newSubtaskTitle = ""
            store.showToast("Đã tạo \"\(trimmed)\" — tiếp tục thêm việc mới")
            titleFocused = true
        } else {
            dismiss()
        }
    }

    private func addSubtaskItem() {
        let trimmed = newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let task {
            store.saveSubtask(TaskSubtask(
                taskId: task.id,
                title: trimmed,
                sortOrder: existingSubtasks.count
            ))
        } else {
            draftSubtasks.append(trimmed)
        }
        newSubtaskTitle = ""
    }
}

// MARK: - Milestone Editor Sheet (Create & Edit)

struct MilestoneEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    var milestone: Milestone? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var details = ""
    @State private var dueDate = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var isCompleted = false
    @FocusState private var titleFocused: Bool

    private var project: Project? { store.project(for: projectId) }
    private var projectAccent: Color { project.map { Color(hex: $0.colorHex) } ?? store.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: milestone == nil ? "Thêm Mốc quan trọng" : "Chỉnh sửa Mốc quan trọng",
                subtitle: project?.name,
                codeBadge: project.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let project {
                    ProjectLogoView(project: project, size: 32)
                } else {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(UIStyle.warning)
                        .frame(width: 32, height: 32)
                        .background(UIStyle.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Form {
                Section("Thông tin mốc") {
                    TextField("Tên mốc *", text: $title, prompt: Text("VD: Bàn giao bản chạy thử MVP"))
                        .focused($titleFocused)
                        .onSubmit { saveMilestone() }
                    TextField("Mô tả / Tiêu chí hoàn thành", text: $details, prompt: Text("Điều kiện nghiệm thu hoặc đầu ra cần có"))
                    DatePicker("Ngày mục tiêu", selection: $dueDate, displayedComponents: .date)
                    if milestone != nil {
                        Toggle("Đã hoàn thành mốc này", isOn: $isCompleted)
                    }
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: milestone == nil ? "Thêm mốc" : "Lưu thay đổi",
                primaryDisabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: saveMilestone
            ) {
                if let milestone {
                    Button("Xóa mốc", role: .destructive) {
                        store.deleteMilestone(milestone)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 430,
            idealWidth: 500,
            maxWidth: 720,
            minHeight: 290,
            idealHeight: 350,
            maxHeight: 520
        )
        .onAppear {
            if let m = milestone {
                title = m.title
                details = m.details
                dueDate = m.dueDate
                isCompleted = m.isCompleted
            } else {
                titleFocused = true
            }
        }
    }

    private func saveMilestone() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = milestone ?? Milestone(projectId: projectId, title: trimmed, details: details, dueDate: dueDate)
        item.title = trimmed
        item.details = details
        item.dueDate = dueDate
        item.isCompleted = isCompleted
        store.saveMilestone(item)
        dismiss()
    }
}

// MARK: - Finder Shortcut Editor Sheet (Label, Category, Open-With App, Auto-Launch)

struct FinderShortcutEditorSheet: View {
    @Bindable var store: AppStore
    let shortcut: FinderShortcut
    @Environment(\.dismiss) private var dismiss

    @State private var label = ""
    @State private var category = "Tài liệu"
    @State private var path = ""
    @State private var bookmarkData: Data?
    @State private var kind: ShortcutKind = .folder
    @State private var openWithAppPath = ""
    @State private var autoLaunch = false

    private let categoryPresets = ["Tài liệu", "OneDrive", "Mã nguồn", "Thiết kế", "Báo cáo", "Tài chính"]
    private var project: Project? { store.project(for: shortcut.projectId) }
    private var projectAccent: Color { project.map { Color(hex: $0.colorHex) } ?? store.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: "Chỉnh sửa Shortlink Finder",
                subtitle: project?.name,
                codeBadge: project.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let project {
                    ProjectLogoView(project: project, size: 32)
                } else {
                    NativeFileIcon(path: path, size: 30)
                }
            }

            Form {
                Section("Hiển thị & Phân loại") {
                    TextField("Tên hiển thị *", text: $label)
                    TextField("Phân loại (Nhóm)", text: $category)
                    LabeledContent("Nhóm gợi ý") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(categoryPresets, id: \.self) { preset in
                                    Button(preset) { category = preset }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                }
                            }
                        }
                    }
                }

                Section("Đường dẫn & Ứng dụng mở") {
                    LabeledContent("Đường dẫn") {
                        HStack(spacing: 8) {
                            TextField("Đường dẫn tệp/thư mục", text: $path)
                                .labelsHidden()
                            Button("Chọn lại...") {
                                if let url = MacOSBridge.pickFilesOrFolders(allowsMultiple: false, prompt: "Chọn vị trí mới").first {
                                    path = url.path
                                    bookmarkData = MacOSBridge.createBookmark(for: url)
                                    kind = MacOSBridge.detectShortcutKind(for: url)
                                }
                            }
                            .controlSize(.small)
                        }
                    }

                    LabeledContent("Ứng dụng mở") {
                        HStack(spacing: 6) {
                            TextField("Mặc định macOS", text: $openWithAppPath)
                                .labelsHidden()
                            Button("Chọn App...") {
                                if let url = MacOSBridge.pickApplication() {
                                    openWithAppPath = url.path
                                }
                            }
                            .controlSize(.small)
                            if !openWithAppPath.isEmpty {
                                Button("Mặc định") { openWithAppPath = "" }
                                    .controlSize(.small)
                            }
                        }
                    }

                    if !openWithAppPath.isEmpty {
                        HStack(spacing: 7) {
                            NativeFileIcon(path: openWithAppPath, size: 18)
                            Text("Sẽ mở bằng \(URL(fileURLWithPath: openWithAppPath).deletingPathExtension().lastPathComponent)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Khởi chạy nhanh") {
                    Toggle("Tự mở cùng nút \"Mở bộ công cụ\" (Tia sét)", isOn: $autoLaunch)
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: "Lưu thay đổi",
                primaryDisabled: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: {
                    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    var updated = shortcut
                    updated.label = trimmed
                    updated.category = category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Tài liệu" : category
                    updated.path = path
                    updated.bookmarkData = bookmarkData
                    updated.kind = kind
                    updated.openWithAppPath = openWithAppPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : openWithAppPath
                    updated.autoLaunch = autoLaunch
                    store.saveFinderShortcut(updated)
                    store.showToast("Đã cập nhật shortlink \(updated.label)")
                    dismiss()
                }
            ) {
                Button("Gỡ shortlink", role: .destructive) {
                    store.deleteFinderShortcut(shortcut)
                    dismiss()
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 500,
            idealWidth: 580,
            maxWidth: 820,
            minHeight: 380,
            idealHeight: 465,
            maxHeight: 680
        )
        .onAppear {
            label = shortcut.label
            category = shortcut.category
            path = shortcut.path
            bookmarkData = shortcut.bookmarkData
            kind = shortcut.kind
            openWithAppPath = shortcut.openWithAppPath ?? ""
            autoLaunch = shortcut.autoLaunch
        }
    }
}

// MARK: - Quick Task Capture Sheet (⌘⇧T)

struct QuickTaskCaptureSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var details = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var priority: PriorityLevel = .medium
    @State private var duePreset: Int = 1 // 0 none, 1 today, 2 tomorrow, 3 +7d
    @FocusState private var titleFocused: Bool

    private var selectedProject: Project? {
        selectedProjectId.flatMap { store.project(for: $0) }
    }

    private var projectAccent: Color {
        selectedProject.map { Color(hex: $0.colorHex) } ?? store.accentColor
    }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: "Tạo nhanh Công việc",
                subtitle: selectedProject?.name ?? "Chọn dự án để thêm việc mới",
                codeBadge: selectedProject.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let selectedProject {
                    ProjectLogoView(project: selectedProject, size: 34)
                } else {
                    Image(systemName: "checklist.unchecked")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 34, height: 34)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            } trailing: {
                KeyCap(text: "⌘⇧T")
            }

            Form {
                if store.projects.isEmpty {
                    Section {
                        Text("Hãy tạo ít nhất một dự án trước khi thêm công việc.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("Nội dung công việc") {
                        TextField("Tên công việc *", text: $title, prompt: Text("Nhập tên việc (@mai !cao #tag ~2h), nhấn Enter để tạo ngay..."))
                            .focused($titleFocused)
                            .onSubmit { submit() }

                        let parsed = QuickTaskParser.parse(title)
                        if !title.isEmpty && parsed.hasExtractedMetadata {
                            HStack(spacing: 6) {
                                Text("Tự nhận:")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                if let p = parsed.priority {
                                    Text(p.displayName)
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(UIStyle.color(for: p))
                                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                                        .background(UIStyle.color(for: p).opacity(0.12), in: Capsule())
                                }
                                if let d = parsed.dueDate {
                                    Text("Hạn \(UIStyle.compactDate(d))")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(projectAccent)
                                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                                        .background(projectAccent.opacity(0.12), in: Capsule())
                                }
                                ForEach(parsed.tags, id: \.self) { tag in
                                    Text("#\(tag)")
                                        .font(.caption2.weight(.medium))
                                        .foregroundStyle(UIStyle.indigo)
                                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                                        .background(UIStyle.indigo.opacity(0.12), in: Capsule())
                                }
                            }
                        }

                        Picker("Thuộc dự án", selection: $selectedProjectId) {
                            ForEach(store.projects) { p in
                                Text(p.code.isEmpty ? p.name : "[\(p.code)] \(p.name)")
                                    .tag(UUID?.some(p.id))
                            }
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Ghi chú ngắn (tùy chọn)")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                            ZStack(alignment: .topLeading) {
                                if details.isEmpty {
                                    Text("Mô tả nhanh yêu cầu hoặc liên kết...")
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.tertiary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 6)
                                        .allowsHitTesting(false)
                                }
                                TextEditor(text: $details)
                                    .font(.system(size: 12.5))
                                    .scrollContentBackground(.hidden)
                                    .padding(2)
                            }
                            .frame(minHeight: 54, maxHeight: 96)
                            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline, lineWidth: 0.75))
                        }
                    }

                    Section("Ưu tiên & Hạn chót") {
                        Picker("Ưu tiên", selection: $priority) {
                            ForEach(PriorityLevel.allCases) { pr in
                                Text(pr.displayName).tag(pr)
                            }
                        }
                        .pickerStyle(.segmented)

                        Picker("Hạn chót", selection: $duePreset) {
                            Text("Hôm nay").tag(1)
                            Text("Ngày mai").tag(2)
                            Text("+7 ngày").tag(3)
                            Text("Không hạn").tag(0)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: "Tạo việc",
                primaryDisabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedProjectId == nil,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: submit
            )
        }
        .adaptiveModalFrame(
            minWidth: 460,
            idealWidth: 540,
            maxWidth: 760,
            minHeight: 370,
            idealHeight: 450,
            maxHeight: 650
        )
        .onAppear {
            if case .project(let pid) = store.selectedSection {
                selectedProjectId = pid
            } else {
                selectedProjectId = store.projects.first?.id
            }
            titleFocused = true
        }
    }

    private func submit() {
        let parsed = QuickTaskParser.parse(title)
        guard !parsed.title.isEmpty, let pid = selectedProjectId else { return }
        let cal = Calendar.current
        let presetDue: Date?
        switch duePreset {
        case 1: presetDue = cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date())
        case 2: presetDue = cal.date(byAdding: .day, value: 1, to: cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date())
        case 3: presetDue = cal.date(byAdding: .day, value: 7, to: cal.date(bySettingHour: 17, minute: 0, second: 0, of: Date()) ?? Date())
        default: presetDue = nil
        }
        store.saveTask(TaskItem(
            projectId: pid,
            title: parsed.title,
            details: details,
            status: .todo,
            priority: parsed.priority ?? priority,
            tags: parsed.tagsCSV,
            dueDate: parsed.dueDate ?? presetDue,
            estimatedHours: parsed.estimatedHours ?? 1.0
        ))
        store.showToast("Đã thêm công việc \"\(parsed.title)\"")
        dismiss()
    }
}

// MARK: - Create Project Folder & Attach Sheet

struct CreateProjectFolderSheet: View {
    @Bindable var store: AppStore
    let project: Project
    @Environment(\.dismiss) private var dismiss

    @State private var folderName = ""
    @State private var parentDir: URL?

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: "Tạo thư mục dự án & Gắn Shortlink",
                subtitle: project.name,
                codeBadge: project.code.isEmpty ? nil : project.code,
                onClose: { dismiss() }
            ) {
                ProjectLogoView(project: project, size: 32)
            }

            Form {
                Section("Thư mục mới") {
                    TextField("Tên thư mục *", text: $folderName)
                    LabeledContent("Thư mục cha") {
                        HStack(spacing: 8) {
                            Text(parentDir.map { UIStyle.prettyPath($0.path) } ?? "Chưa chọn thư mục gốc")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Button("Chọn nơi lưu...") {
                                if let picked = MacOSBridge.pickFilesOrFolders(allowFiles: false, allowDirectories: true, allowsMultiple: false, initialDirectory: parentDir, prompt: "Chọn thư mục cha").first {
                                    parentDir = picked
                                }
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: "Tạo & Gắn ngay",
                primaryDisabled: folderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parentDir == nil,
                primaryTint: Color(hex: project.colorHex),
                onCancel: { dismiss() },
                onPrimary: {
                    guard let dir = parentDir else { return }
                    store.createProjectFolderAndAttach(named: folderName, in: dir, projectId: project.id)
                    dismiss()
                }
            )
        }
        .adaptiveModalFrame(
            minWidth: 450,
            idealWidth: 520,
            maxWidth: 740,
            minHeight: 240,
            idealHeight: 280,
            maxHeight: 420
        )
        .onAppear {
            let prefix = project.code.isEmpty ? "" : "\(project.code) - "
            folderName = "\(prefix)\(project.name)"
            parentDir = store.localOneDriveRoots.first ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        }
    }
}

// MARK: - App Launcher Editor Sheet

struct AppLauncherEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let launcher: AppLauncher?
    @Environment(\.dismiss) private var dismiss

    @State private var kind: LauncherKind = .macApp
    @State private var label = ""
    @State private var appPath = ""
    @State private var targetPath = ""
    @State private var arguments = ""
    @State private var autoLaunch = true
    @State private var appSearch = ""
    @State private var selectedAppPaths: Set<String> = []
    @State private var runningApps: [InstalledAppInfo] = []
    @State private var showAdvancedSingleApp = false

    private var project: Project? { store.project(for: projectId) }
    private var projectAccent: Color { project.map { Color(hex: $0.colorHex) } ?? store.accentColor }
    private var isMultiAddMode: Bool { launcher == nil && kind == .macApp }

    private var alreadyPinnedAppPaths: Set<String> {
        Set(store.launchers(for: projectId).filter { $0.kind == .macApp }.map(\.appPath))
    }

    private var filteredInstalledApps: [InstalledAppInfo] {
        let q = appSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return Array(store.installedApps.prefix(40)) }
        return Array(store.installedApps.filter { $0.name.localizedCaseInsensitiveContains(q) }.prefix(40))
    }

    private var canSubmit: Bool {
        if isMultiAddMode {
            if !selectedAppPaths.isEmpty { return true }
            return !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !appPath.isEmpty
        }
        return !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var primaryButtonTitle: String {
        if isMultiAddMode {
            let count = selectedAppPaths.count
            if count > 1 { return "Ghim \(count) ứng dụng" }
            if count == 1 { return "Ghim ứng dụng" }
        }
        return "Lưu nút"
    }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: launcher == nil ? "Ghim Ứng dụng & Công cụ" : "Sửa Nút mở Ứng dụng",
                subtitle: isMultiAddMode
                    ? "Chọn một hoặc nhiều ứng dụng macOS cùng lúc — không cần mở lại nhiều lần"
                    : project?.name,
                codeBadge: project.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let project {
                    ProjectLogoView(project: project, size: 32)
                } else {
                    Image(systemName: "app.badge.checkmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 32, height: 32)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Form {
                Section("Loại hành động") {
                    Picker("Loại hành động", selection: $kind) {
                        ForEach(LauncherKind.allCases) { k in
                            Text(k.displayName).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    if !isMultiAddMode {
                        TextField("Tên nút hiển thị *", text: $label, prompt: Text("VD: Excel Báo cáo, Figma, Terminal..."))
                    }
                }

                if kind == .macApp {
                    if isMultiAddMode && !runningApps.isEmpty {
                        Section("Đang mở trên Mac (bấm để chọn nhanh)") {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 7) {
                                    ForEach(runningApps) { app in
                                        let pinned = alreadyPinnedAppPaths.contains(app.path)
                                        let selected = selectedAppPaths.contains(app.path)
                                        Button {
                                            toggleMultiApp(app)
                                        } label: {
                                            HStack(spacing: 6) {
                                                NativeFileIcon(path: app.path, size: 18)
                                                Text(app.name)
                                                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                                                    .foregroundStyle(pinned ? .secondary : .primary)
                                                if pinned {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.caption2)
                                                        .foregroundStyle(UIStyle.success)
                                                } else if selected {
                                                    Image(systemName: "checkmark.circle.fill")
                                                        .font(.caption2)
                                                        .foregroundStyle(projectAccent)
                                                }
                                            }
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 5)
                                            .background(
                                                selected ? projectAccent.opacity(0.14) : UIStyle.subtleFill,
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(selected ? projectAccent : UIStyle.hairline, lineWidth: selected ? 1.3 : 0.75)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(pinned)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }

                    Section(isMultiAddMode ? "Tất cả ứng dụng đã cài (\(selectedAppPaths.count) đang chọn)" : "Ứng dụng macOS") {
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                TextField("Tìm nhanh ứng dụng đã cài trên Mac...", text: $appSearch)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 12.5))
                                if !appSearch.isEmpty {
                                    Button { appSearch = "" } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Button("Chọn từ Finder...") {
                                    if let url = MacOSBridge.pickApplication() {
                                        if isMultiAddMode {
                                            selectedAppPaths.insert(url.path)
                                            appPath = url.path
                                            label = url.deletingPathExtension().lastPathComponent
                                        } else {
                                            appPath = url.path
                                            if label.isEmpty {
                                                label = url.deletingPathExtension().lastPathComponent
                                            }
                                        }
                                    }
                                }
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline))

                            ScrollView {
                                LazyVStack(alignment: .leading, spacing: 2) {
                                    ForEach(filteredInstalledApps) { app in
                                        let pinned = isMultiAddMode && alreadyPinnedAppPaths.contains(app.path)
                                        let selected = isMultiAddMode
                                            ? selectedAppPaths.contains(app.path)
                                            : (appPath == app.path)
                                        Button {
                                            if isMultiAddMode {
                                                toggleMultiApp(app)
                                            } else {
                                                appPath = app.path
                                                if label.isEmpty || store.installedApps.contains(where: { $0.name == label }) {
                                                    label = app.name
                                                }
                                            }
                                        } label: {
                                            HStack(spacing: 8) {
                                                if isMultiAddMode {
                                                    Image(systemName: pinned ? "checkmark.circle.fill" : (selected ? "checkmark.square.fill" : "square"))
                                                        .font(.system(size: 13))
                                                        .foregroundStyle(pinned ? UIStyle.success : (selected ? projectAccent : .secondary))
                                                }
                                                NativeFileIcon(path: app.path, size: 20)
                                                Text(app.name)
                                                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                                                    .foregroundStyle(pinned ? .secondary : .primary)
                                                Spacer()
                                                if pinned {
                                                    Text("Đã ghim")
                                                        .font(.caption2.weight(.medium))
                                                        .foregroundStyle(UIStyle.success)
                                                } else {
                                                    Text(app.category)
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 4)
                                            .background(selected ? projectAccent.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(pinned)
                                    }
                                }
                                .padding(4)
                            }
                            .frame(minHeight: 150, maxHeight: 230)
                            .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline))
                        }

                        if !isMultiAddMode || selectedAppPaths.count <= 1 {
                            DisclosureGroup("Tùy chọn nâng cao (mở kèm tệp/thư mục, đổi tên riêng)", isExpanded: $showAdvancedSingleApp) {
                                if isMultiAddMode {
                                    TextField("Tên nút tùy chỉnh", text: $label, prompt: Text("Mặc định lấy tên ứng dụng"))
                                }
                                LabeledContent("Đường dẫn .app") {
                                    TextField("/Applications/...", text: $appPath)
                                        .labelsHidden()
                                }
                                LabeledContent("Mở kèm file/folder") {
                                    HStack(spacing: 8) {
                                        TextField("Tùy chọn", text: $targetPath)
                                            .labelsHidden()
                                        Button("Chọn...") {
                                            if let url = MacOSBridge.pickFilesOrFolders(allowsMultiple: false, prompt: "Chọn tệp/thư mục mở kèm").first {
                                                targetPath = url.path
                                            }
                                        }
                                        .controlSize(.small)
                                    }
                                }
                            }
                        }
                    }
                } else if kind == .webURL {
                    Section("Liên kết Web") {
                        TextField("URL trang web", text: $appPath, prompt: Text("VD: https://onedrive.live.com/..."))
                    }
                } else {
                    Section("Lệnh Terminal") {
                        TextField("Lệnh chạy", text: $arguments, prompt: Text("VD: npm run dev hoặc open ."))
                        LabeledContent("Thư mục chạy lệnh") {
                            HStack(spacing: 8) {
                                TextField("Tùy chọn", text: $targetPath)
                                    .labelsHidden()
                                Button("Chọn thư mục...") {
                                    if let url = MacOSBridge.pickFilesOrFolders(allowFiles: false, allowDirectories: true, allowsMultiple: false).first {
                                        targetPath = url.path
                                    }
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                }

                Section("Khởi chạy nhanh") {
                    Toggle("Tự động khởi chạy khi bấm nút \"Mở bộ công cụ\" (Tia sét)", isOn: $autoLaunch)
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: primaryButtonTitle,
                primaryDisabled: !canSubmit,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: saveLaunchers
            ) {
                if let launcher {
                    Button("Xóa nút", role: .destructive) {
                        store.deleteAppLauncher(launcher)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 500,
            idealWidth: 610,
            maxWidth: 860,
            minHeight: 430,
            idealHeight: 580,
            maxHeight: 820
        )
        .onAppear {
            runningApps = MacOSBridge.runningRegularApplications()
            if let l = launcher {
                kind = l.kind
                label = l.label
                appPath = l.appPath
                targetPath = l.targetPath ?? ""
                arguments = l.arguments
                autoLaunch = l.autoLaunch
                showAdvancedSingleApp = !(l.targetPath?.isEmpty ?? true)
            }
        }
    }

    private func toggleMultiApp(_ app: InstalledAppInfo) {
        if selectedAppPaths.contains(app.path) {
            selectedAppPaths.remove(app.path)
            if selectedAppPaths.count == 1, let remaining = selectedAppPaths.first {
                appPath = remaining
                label = URL(fileURLWithPath: remaining).deletingPathExtension().lastPathComponent
            } else if selectedAppPaths.isEmpty {
                appPath = ""
                label = ""
            }
        } else {
            selectedAppPaths.insert(app.path)
            if selectedAppPaths.count == 1 {
                appPath = app.path
                label = app.name
            }
        }
    }

    private func saveLaunchers() {
        if isMultiAddMode {
            // Multiple apps selected -> batch pin in 1 click!
            if selectedAppPaths.count > 1 || (selectedAppPaths.count == 1 && targetPath.isEmpty && label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                let lookup = Dictionary(uniqueKeysWithValues: (store.installedApps + runningApps).map { ($0.path, $0) })
                let infos: [InstalledAppInfo] = selectedAppPaths.sorted().map { path in
                    lookup[path] ?? InstalledAppInfo(
                        name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent,
                        path: path,
                        category: "Ứng dụng"
                    )
                }
                _ = store.addAppLaunchers(infos, to: projectId, autoLaunch: autoLaunch)
                dismiss()
                return
            }
            if selectedAppPaths.count == 1, let singlePath = selectedAppPaths.first {
                let resolvedName = label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? URL(fileURLWithPath: singlePath).deletingPathExtension().lastPathComponent
                    : label.trimmingCharacters(in: .whitespacesAndNewlines)
                let item = AppLauncher(
                    projectId: projectId,
                    label: resolvedName,
                    appPath: singlePath,
                    targetPath: targetPath.isEmpty ? nil : targetPath,
                    arguments: arguments,
                    kind: .macApp,
                    autoLaunch: autoLaunch
                )
                store.saveAppLauncher(item)
                store.showToast("Đã ghim \(resolvedName)")
                dismiss()
                return
            }
        }

        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty else { return }
        var item = launcher ?? AppLauncher(projectId: projectId, label: trimmedLabel, appPath: appPath)
        item.kind = kind
        item.label = trimmedLabel
        item.appPath = appPath
        item.targetPath = targetPath.isEmpty ? nil : targetPath
        item.arguments = arguments
        item.autoLaunch = autoLaunch
        store.saveAppLauncher(item)
        dismiss()
    }
}

// MARK: - Cloud Link Editor Sheet (Create & Edit)

struct CloudLinkEditorSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    var link: CloudLink? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var provider: CloudProvider = .oneDrive
    @State private var title = ""
    @State private var webURL = ""
    @State private var notes = ""
    @State private var didUserEditTitle = false
    @FocusState private var urlFocused: Bool

    private var project: Project? { store.project(for: projectId) }
    private var projectAccent: Color { project.map { Color(hex: $0.colorHex) } ?? store.accentColor }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: link == nil ? "Gắn tài liệu Cloud / Đường dẫn ngoài" : "Chỉnh sửa liên kết Cloud",
                subtitle: link == nil ? "Dán URL — tự động nhận diện nguồn & gợi ý tên hiển thị" : project?.name,
                codeBadge: project.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let project {
                    ProjectLogoView(project: project, size: 32)
                } else {
                    Image(systemName: provider.systemImage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 32, height: 32)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Form {
                Section("Thông tin liên kết") {
                    TextField("Đường dẫn URL *", text: $webURL, prompt: Text("Dán https://... — tự nhận diện OneDrive, Google Drive, Figma, Notion..."))
                        .focused($urlFocused)
                        .onChange(of: webURL) { _, newValue in
                            if let classified = SmartURLClassifier.classify(newValue) {
                                provider = classified.provider
                                if !didUserEditTitle || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    title = classified.title
                                }
                            }
                        }
                        .onSubmit { saveLink() }

                    TextField("Tên hiển thị *", text: $title, prompt: Text("Tự động điền từ URL hoặc gõ tên riêng"))
                        .onChange(of: title) { _, newVal in
                            if let classified = SmartURLClassifier.classify(webURL), newVal != classified.title {
                                didUserEditTitle = true
                            }
                        }
                        .onSubmit { saveLink() }

                    Picker("Nguồn", selection: $provider) {
                        ForEach(CloudProvider.allCases) { p in
                            Label(p.displayName, systemImage: p.systemImage).tag(p)
                        }
                    }

                    TextField("Ghi chú", text: $notes, prompt: Text("Tùy chọn"))
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: link == nil ? "Lưu liên kết" : "Lưu thay đổi",
                primaryDisabled: webURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: saveLink
            ) {
                if let link {
                    Button("Xóa", role: .destructive) {
                        store.deleteCloudLink(link)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 440,
            idealWidth: 510,
            maxWidth: 740,
            minHeight: 300,
            idealHeight: 365,
            maxHeight: 540
        )
        .onAppear {
            if let l = link {
                provider = l.provider
                title = l.title
                webURL = l.webURL
                notes = l.notes
                didUserEditTitle = true
            } else {
                // Auto-fill from clipboard if it already holds a valid URL!
                if let raw = MacOSBridge.clipboardString(), let classified = SmartURLClassifier.classify(raw) {
                    webURL = classified.urlString
                    provider = classified.provider
                    title = classified.title
                }
                urlFocused = true
            }
        }
    }

    private func saveLink() {
        let u = webURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else { return }
        let classified = SmartURLClassifier.classify(u)
        let normalizedURL = classified?.urlString ?? u
        let resolvedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (classified?.title ?? normalizedURL)
            : title.trimmingCharacters(in: .whitespacesAndNewlines)
        var item = link ?? CloudLink(projectId: projectId, provider: provider, title: resolvedTitle, webURL: normalizedURL, notes: notes)
        item.provider = provider
        item.title = resolvedTitle
        item.webURL = normalizedURL
        item.notes = notes
        store.saveCloudLink(item)
        dismiss()
    }
}

// MARK: - Remote / Local Cloud File Browser Sheet (OneDrive & Google Drive)

struct RemoteFileBrowserSheet: View {
    @Bindable var store: AppStore
    let projectId: UUID
    let provider: CloudProvider
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0 // 0 = Local OneDrive, 1 = Cloud API
    @State private var currentLocalDir: URL?
    @State private var localItems: [RemoteFileItem] = []
    @State private var isLoadingLocal = false
    @State private var searchText = ""

    private var project: Project? { store.project(for: projectId) }

    var body: some View {
        VStack(spacing: 0) {
            MacModalHeader(
                title: provider == .oneDrive ? "Duyệt Microsoft OneDrive" : "Duyệt Google Drive",
                subtitle: project.map { "Gắn vào dự án: \($0.name)" },
                codeBadge: project.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let project {
                    ProjectLogoView(project: project, size: 32)
                } else {
                    Image(systemName: provider.systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 32, height: 32)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            } trailing: {
                if provider == .oneDrive {
                    Picker("Chế độ", selection: $mode) {
                        Text("OneDrive trên máy").tag(0)
                        Text("Cloud API").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }
            }

            if provider == .oneDrive && mode == 0 {
                localOneDriveBrowser
            } else {
                cloudAPIBrowser
            }
        }
        .adaptiveModalFrame(
            minWidth: 560,
            idealWidth: 720,
            maxWidth: 1040,
            minHeight: 400,
            idealHeight: 540,
            maxHeight: 820
        )
        .onAppear {
            if provider == .oneDrive {
                currentLocalDir = store.localOneDriveRoots.first
                if currentLocalDir == nil { mode = 1 }
            } else {
                mode = 1
                Task { await store.refreshGoogleDriveFiles() }
            }
        }
        .task(id: currentLocalDir) {
            guard provider == .oneDrive, mode == 0, let dir = currentLocalDir else {
                localItems = []
                return
            }
            isLoadingLocal = true
            let service = store.oneDriveService
            let loaded = await Task.detached(priority: .userInitiated) {
                service.listLocalItems(in: dir)
            }.value
            guard !Task.isCancelled else { return }
            SharedIconCache.shared.prefetch(paths: loaded.compactMap(\.localPath))
            localItems = loaded
            isLoadingLocal = false
        }
        .onChange(of: mode) { _, newMode in
            if provider == .oneDrive && newMode == 1 {
                Task { await store.refreshOneDriveCloudItems() }
            }
        }
    }

    private var localOneDriveBrowser: some View {
        VStack(spacing: 0) {
            if let dir = currentLocalDir {
                HStack {
                    Button {
                        if let root = store.localOneDriveRoots.first, dir.path != root.path {
                            currentLocalDir = dir.deletingLastPathComponent()
                        }
                    } label: {
                        Label("Lên thư mục cha", systemImage: "chevron.left")
                    }
                    .disabled(store.localOneDriveRoots.contains(dir))

                    Text(UIStyle.prettyPath(dir.path))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)

                    Spacer()

                    Button("Gắn thư mục này") {
                        store.addFinderShortcuts(urls: [dir], to: projectId, category: "OneDrive")
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(12)
                Divider()

                if isLoadingLocal {
                    ProgressView("Đang đọc thư mục OneDrive...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(localItems) { item in
                        HStack(spacing: 10) {
                            if let local = item.localPath {
                                NativeFileIcon(path: local, size: 22)
                            }
                            Text(item.name)
                                .font(.subheadline)
                            Spacer()
                            if item.isFolder, let path = item.localPath {
                                Button("Mở thư mục") {
                                    currentLocalDir = URL(fileURLWithPath: path)
                                }
                                .controlSize(.small)
                            }
                            Button("Gắn vào dự án") {
                                if let path = item.localPath {
                                    store.addFinderShortcuts(urls: [URL(fileURLWithPath: path)], to: projectId, category: "OneDrive")
                                    dismiss()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            } else {
                ContentUnavailableView(
                    "Chưa phát hiện thư mục OneDrive cục bộ",
                    systemImage: "icloud.slash",
                    description: Text("Chuyển sang tab Cloud API hoặc cài ứng dụng OneDrive trên macOS.")
                )
            }
        }
    }

    private var cloudAPIBrowser: some View {
        let isSignedIn = provider == .oneDrive ? store.oneDriveService.isCloudSignedIn() : store.googleService.isSignedIn()
        let items = provider == .oneDrive ? store.oneDriveRemoteItems : store.googleDriveRemoteItems

        return VStack(spacing: 0) {
            if !isSignedIn {
                ContentUnavailableView {
                    Label("Chưa đăng nhập \(provider.displayName) Cloud API", systemImage: "person.crop.circle.badge.exclamationmark")
                } description: {
                    Text("Vào mục \"Tích hợp & Sao lưu\" ở thanh bên trái để nhập Client ID và đăng nhập OAuth2.")
                } actions: {
                    Button("Đi tới Cài đặt Tích hợp") {
                        store.selectedSection = .integrations
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                HStack {
                    TextField("Tìm file trên \(provider.displayName)...", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                    Button("Tìm / Làm mới") {
                        Task {
                            if provider == .oneDrive {
                                await store.refreshOneDriveCloudItems(query: searchText)
                            } else {
                                await store.refreshGoogleDriveFiles(query: searchText)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(12)
                Divider()

                if store.isSyncingCloud {
                    ProgressView("Đang tải danh sách từ \(provider.displayName)...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(items) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.isFolder ? "folder.fill" : "doc.fill")
                                .foregroundStyle(item.isFolder ? .blue : .secondary)
                            VStack(alignment: .leading) {
                                Text(item.name).font(.subheadline.weight(.medium))
                                if let mod = item.modifiedAt {
                                    Text("Sửa: \(UIStyle.dateTime(mod))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if item.isFolder && provider == .oneDrive {
                                Button("Mở") {
                                    Task { await store.refreshOneDriveCloudItems(folderId: item.id) }
                                }
                                .controlSize(.small)
                            }
                            Button("Gắn vào dự án") {
                                store.saveCloudLink(CloudLink(
                                    projectId: projectId,
                                    provider: provider,
                                    title: item.name,
                                    remoteId: item.id,
                                    webURL: item.webURL,
                                    mimeType: item.mimeType
                                ))
                                dismiss()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
    }
}
