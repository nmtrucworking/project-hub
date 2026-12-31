import AppKit
import ProjectHubCore
import SwiftUI
import UniformTypeIdentifiers

struct UserProfileView: View {
    @Bindable var store: AppStore

    @State private var draft: UserProfile = UserProfile.systemDefault()
    @State private var isLoaded = false
    @State private var isAvatarDropTargeted = false
    @State private var isAvatarHovered = false
    @State private var saveIndicator = ""
    @State private var debounceSaveTask: Task<Void, Never>?
    @State private var showResetConfirm = false
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var systemColorScheme

    private var hasConnectedCloudAccount: Bool {
        store.googleToken != nil || store.oneDriveToken != nil
    }

    private var liveAccent: Color {
        if draft.useSystemAccentColor {
            return Color(nsColor: .controlAccentColor)
        }
        return Color(hex: draft.accentColorHex)
    }

    private var liveAccentHex: String {
        draft.useSystemAccentColor ? Color.systemAccentHex() : (ColorHex.normalize(draft.accentColorHex) ?? "#2F66D0")
    }

    private var previewIsDark: Bool {
        switch draft.appearanceMode {
        case .light: return false
        case .dark: return true
        case .system: return systemColorScheme == .dark
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                heroIdentityCard
                avatarStudioSection
                personalInfoSection
                appearanceWorkspaceSection
                workflowDefaultsSection
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: 860, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hồ sơ & Cá nhân hóa")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                        Text("Ảnh đại diện, thông tin cá nhân, màu chủ đạo, giao diện và mặc định quy trình")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 10) {
                        if !saveIndicator.isEmpty {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color(hex: "#1F8A65"))
                                    .frame(width: 6, height: 6)
                                Text(saveIndicator)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .transition(.opacity)
                        }

                        Button("Khôi phục mặc định") {
                            showResetConfirm = true
                        }
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                Divider()
            }
            .background(ThemedHeaderBackground(tintOverride: liveAccent))
        }
        .onAppear {
            draft = store.userProfile
            isLoaded = true
        }
        .onChange(of: store.userProfile) { _, latest in
            // Sync external updates (avatar picker, pasteboard, quick status, reset)
            if latest != draft {
                draft = latest
            }
        }
        .onDisappear {
            flushPendingSave()
        }
        .confirmationDialog(
            "Khôi phục toàn bộ cá nhân hóa về mặc định?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Khôi phục mặc định", role: .destructive) {
                debounceSaveTask?.cancel()
                store.resetUserProfileToDefault()
                draft = store.userProfile
            }
            Button("Hủy", role: .cancel) {}
        } message: {
            Text("Ảnh đại diện, giao diện, màu chủ đạo và thông tin cá nhân sẽ quay về cấu hình ban đầu.")
        }
    }

    // MARK: - Live Hero Identity Preview

    private var heroIdentityCard: some View {
        HairlineSurface(cornerRadius: 12) {
            ZStack(alignment: .topTrailing) {
                // Subtle top-right personal accent glow
                RadialGradient(
                    colors: [liveAccent.opacity(theme.headerTintOpacity * 1.45), Color.clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 300
                )
                .allowsHitTesting(false)

                HStack(alignment: .center, spacing: 18) {
                    // Interactive Drop-Target Avatar
                    ZStack {
                        UserAvatarView(
                            profile: draft,
                            cachedImage: store.avatarNSImage,
                            size: 76,
                            showStatusBadge: true,
                            showRing: isAvatarDropTargeted || isAvatarHovered
                        )

                        if isAvatarHovered || isAvatarDropTargeted {
                            Circle()
                                .fill(Color.black.opacity(0.42))
                                .frame(width: 76, height: 76)
                                .overlay {
                                    VStack(spacing: 2) {
                                        Image(systemName: isAvatarDropTargeted ? "arrow.down.circle.fill" : "camera.fill")
                                            .font(.system(size: 16, weight: .semibold))
                                        Text(isAvatarDropTargeted ? "Thả ảnh" : "Đổi ảnh")
                                            .font(.system(size: 9.5, weight: .semibold))
                                    }
                                    .foregroundStyle(.white)
                                }
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(Circle())
                    .onHover { hovering in
                        withAnimation(AppleMotion.hover) { isAvatarHovered = hovering }
                    }
                    .onTapGesture {
                        store.pickAndSetAvatarFromFile()
                    }
                    .onDrop(of: [.fileURL, .image], isTargeted: $isAvatarDropTargeted) { providers in
                        handleAvatarDrop(providers)
                    }
                    .help("Bấm để chọn ảnh đại diện hoặc kéo-thả ảnh trực tiếp vào đây")

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(draft.effectiveDisplayName)
                                .font(.system(size: 18, weight: .semibold))
                            if let statusText = draft.formattedStatus {
                                Text(statusText)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2.5)
                                    .background(liveAccent.opacity(0.11), in: Capsule())
                                    .overlay(Capsule().stroke(liveAccent.opacity(0.22), lineWidth: 0.75))
                            }
                        }

                        if !draft.subtitleLine.isEmpty || !draft.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack(spacing: 6) {
                                if !draft.subtitleLine.isEmpty {
                                    Text(draft.subtitleLine)
                                }
                                if !draft.subtitleLine.isEmpty && !draft.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text("·").foregroundStyle(.tertiary)
                                }
                                if !draft.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(draft.email)
                                }
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        }

                        HStack(spacing: 8) {
                            Label(draft.formattedGreeting(), systemImage: "sparkles")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(liveAccent)
                            if !draft.bioOrMotto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                Text(draft.bioOrMotto)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.top, 2)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 6) {
                        Button {
                            store.pickAndSetAvatarFromFile()
                        } label: {
                            Label("Chọn ảnh...", systemImage: "photo.badge.plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        HStack(spacing: 6) {
                            Button {
                                store.setAvatarFromPasteboard()
                            } label: {
                                Label("Dán ảnh", systemImage: "doc.on.clipboard")
                            }
                            .controlSize(.small)
                            .help("Dán ảnh đang copy trong Clipboard làm ảnh đại diện")

                            if hasConnectedCloudAccount {
                                Button {
                                    store.syncProfileFromConnectedAccounts()
                                } label: {
                                    Label("Lấy từ Cloud", systemImage: "icloud.and.arrow.down")
                                }
                                .controlSize(.small)
                                .help("Tự động điền tên & email từ Google hoặc OneDrive đã đăng nhập")
                            }
                        }
                    }
                }
                .padding(18)
            }
        }
    }

    // MARK: - Avatar Studio

    private var avatarStudioSection: some View {
        CleanSection("Ảnh đại diện (Avatar)") {
            HairlineSurface(cornerRadius: 10, padding: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Kiểu ảnh đại diện", selection: Binding(
                        get: { draft.avatarKind },
                        set: { newKind in
                            draft.avatarKind = newKind
                            commitImmediate()
                        }
                    )) {
                        ForEach(UserAvatarKind.allCases) { kind in
                            Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    switch draft.avatarKind {
                    case .photo:
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isAvatarDropTargeted ? liveAccent.opacity(0.10) : UIStyle.subtleFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(
                                                isAvatarDropTargeted ? liveAccent : UIStyle.strongHairline,
                                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                                            )
                                    )
                                HStack(spacing: 12) {
                                    UserAvatarView(
                                        profile: draft,
                                        cachedImage: store.avatarNSImage,
                                        size: 46,
                                        showStatusBadge: false
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(draft.avatarImageData != nil ? "Đã có ảnh đại diện cá nhân" : "Kéo-thả ảnh vào đây hoặc chọn từ máy")
                                            .font(.system(size: 13, weight: .medium))
                                        Text("Hỗ trợ PNG, JPEG, HEIC · Tự động cắt vuông gọn nhẹ và lưu cùng SQLite Backup.")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Button("Chọn tệp...") {
                                            store.pickAndSetAvatarFromFile()
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)

                                        Button("Dán Clipboard") {
                                            store.setAvatarFromPasteboard()
                                        }
                                        .controlSize(.small)

                                        if draft.avatarImageData != nil {
                                            Button("Gỡ ảnh", role: .destructive) {
                                                store.removeAvatarPhoto()
                                            }
                                            .controlSize(.small)
                                        }
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                            }
                            .onDrop(of: [.fileURL, .image], isTargeted: $isAvatarDropTargeted) { providers in
                                handleAvatarDrop(providers)
                            }
                        }

                    case .initials:
                        HStack(spacing: 12) {
                            UserAvatarView(profile: draft, cachedImage: nil, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chữ viết tắt tự động: \(draft.initials)")
                                    .font(.system(size: 13, weight: .medium))
                                Text("Tự động trích từ Tên hiển thị của bạn. Chọn màu nền yêu thích bên dưới.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }

                    case .emoji:
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Text("Chọn Emoji:")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                TextField("Hoặc nhập emoji bất kỳ", text: Binding(
                                    get: { draft.avatarEmoji },
                                    set: { newVal in
                                        // Keep first visible emoji/grapheme cluster
                                        draft.avatarEmoji = newVal.isEmpty ? "" : String(newVal.prefix(2))
                                        scheduleDebouncedSave()
                                    }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                                .controlSize(.small)
                                Spacer()
                            }

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 36), spacing: 6)], spacing: 6) {
                                ForEach(UIStyle.avatarEmojis, id: \.self) { emoji in
                                    let active = draft.avatarEmoji == emoji
                                    Button {
                                        draft.avatarEmoji = emoji
                                        draft.avatarKind = .emoji
                                        commitImmediate()
                                    } label: {
                                        Text(emoji)
                                            .font(.system(size: 19))
                                            .frame(width: 36, height: 34)
                                            .background(
                                                active ? Color(hex: draft.avatarColorHex).opacity(0.20) : UIStyle.subtleFill,
                                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .stroke(active ? Color(hex: draft.avatarColorHex) : UIStyle.hairline, lineWidth: active ? 1.5 : 0.75)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                    case .sfSymbol:
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 8)], spacing: 8) {
                            ForEach(UIStyle.avatarSymbols, id: \.self) { sym in
                                let active = draft.avatarSymbol == sym
                                Button {
                                    draft.avatarSymbol = sym
                                    draft.avatarKind = .sfSymbol
                                    commitImmediate()
                                } label: {
                                    Image(systemName: sym)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(active ? Color(hex: draft.avatarColorHex) : .secondary)
                                        .frame(width: 42, height: 36)
                                        .background(
                                            active ? Color(hex: draft.avatarColorHex).opacity(0.16) : UIStyle.subtleFill,
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .stroke(active ? Color(hex: draft.avatarColorHex) : UIStyle.hairline, lineWidth: active ? 1.5 : 0.75)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if draft.avatarKind != .photo || draft.avatarImageData == nil {
                        Divider()
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Màu nền avatar")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                                Text("Chọn nhanh, mở bánh xe màu macOS hoặc nhập mã #Hex")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            FreeColorPickerRow(
                                selectedHex: Binding(
                                    get: { draft.avatarColorHex },
                                    set: { draft.avatarColorHex = $0 }
                                ),
                                quickSwatches: UIStyle.accentColors,
                                recentColors: draft.recentColorsHex,
                                onCommitColor: { hex in
                                    draft.avatarColorHex = hex
                                    scheduleDebouncedSave()
                                },
                                onRecordRecent: { hex in
                                    draft.recordRecentColor(hex)
                                    commitImmediate()
                                }
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Personal Info & Status

    private var personalInfoSection: some View {
        CleanSection("Thông tin cá nhân & Trạng thái") {
            HairlineSurface(cornerRadius: 10, padding: 16) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        labeledField("Tên hiển thị") {
                            TextField("VD: Nguyễn Minh Trúc", text: textBinding(\.displayName))
                                .textFieldStyle(.roundedBorder)
                        }
                        labeledField("Chức danh / Vai trò") {
                            TextField("VD: Product Lead, Kỹ sư phần mềm...", text: textBinding(\.roleTitle))
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    HStack(spacing: 14) {
                        labeledField("Nhóm / Công ty") {
                            TextField("VD: Studio, Phòng Kỹ thuật...", text: textBinding(\.organization))
                                .textFieldStyle(.roundedBorder)
                        }
                        labeledField("Email liên hệ") {
                            TextField("name@company.com", text: textBinding(\.email))
                                .textFieldStyle(.roundedBorder)
                        }
                    }

                    labeledField("Châm ngôn / Mục tiêu tập trung hôm nay") {
                        TextField("VD: Hoàn thiện từng cột mốc quan trọng trước khi bắt đầu việc mới", text: textBinding(\.bioOrMotto))
                            .textFieldStyle(.roundedBorder)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Trạng thái hiện tại")
                                .font(.system(size: 12.5, weight: .semibold))
                            Spacer()
                            if draft.hasCustomStatus {
                                Button("Xóa trạng thái") {
                                    draft.statusText = ""
                                    commitImmediate()
                                }
                                .buttonStyle(.plain)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        }

                        // Preset Status Pills
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 7)], spacing: 7) {
                            ForEach(UserStatusPreset.defaults) { preset in
                                let active = draft.statusText == preset.text && draft.statusEmoji == preset.emoji
                                Button {
                                    draft.statusEmoji = preset.emoji
                                    draft.statusText = preset.text
                                    commitImmediate()
                                } label: {
                                    HStack(spacing: 5) {
                                        Text(preset.emoji)
                                        Text(preset.text)
                                            .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(
                                        active ? liveAccent.opacity(0.13) : UIStyle.subtleFill,
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(active ? liveAccent : UIStyle.hairline, lineWidth: active ? 1.25 : 0.75)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 8) {
                            TextField("🎯", text: Binding(
                                get: { draft.statusEmoji },
                                set: { val in
                                    draft.statusEmoji = val.isEmpty ? "" : String(val.prefix(2))
                                    scheduleDebouncedSave()
                                }
                            ))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 48)
                            .multilineTextAlignment(.center)

                            TextField("Hoặc nhập trạng thái riêng của bạn...", text: textBinding(\.statusText))
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Appearance & Workspace

    private var appearanceWorkspaceSection: some View {
        CleanSection("Giao diện, Chủ đề & Không gian làm việc") {
            HairlineSurface(cornerRadius: 10) {
                VStack(spacing: 0) {
                    // Theme cards (Light / Dark / System)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Chế độ hiển thị")
                            .font(.system(size: 13.5, weight: .medium))

                        HStack(spacing: 12) {
                            ForEach(AppAppearanceMode.allCases) { mode in
                                appearanceCard(mode)
                            }
                        }
                    }
                    .padding(16)

                    Divider().padding(.leading, 16)

                    // Workspace Surface Theme Gallery
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Chủ đề bề mặt & Nền không gian")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text(draft.colorTheme.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if draft.colorTheme != .native && draft.colorTheme != .tinted && draft.colorTheme != .customSurface,
                               draft.useSystemAccentColor || draft.accentColorHex.caseInsensitiveCompare(draft.colorTheme.suggestedAccentHex) != .orderedSame {
                                Button {
                                    draft.useSystemAccentColor = false
                                    draft.accentColorHex = draft.colorTheme.suggestedAccentHex
                                    commitImmediate()
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(Color(hex: draft.colorTheme.suggestedAccentHex))
                                            .frame(width: 8, height: 8)
                                        Text("Phối màu nhấn gợi ý")
                                            .font(.caption)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 162), spacing: 10)], spacing: 10) {
                            ForEach(AppColorTheme.allCases) { themeOption in
                                surfaceThemeCard(themeOption)
                            }
                        }

                        if draft.colorTheme == .customSurface {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Màu nền tùy chỉnh")
                                        .font(.system(size: 12.5, weight: .medium))
                                    Text("Tự động cân bằng độ tương phản cho cả chế độ Sáng và Tối")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                FreeColorPickerRow(
                                    selectedHex: Binding(
                                        get: { draft.customSurfaceHex },
                                        set: { draft.customSurfaceHex = $0 }
                                    ),
                                    quickSwatches: Array(UIStyle.surfacePresets.prefix(6)),
                                    recentColors: draft.recentColorsHex,
                                    showSurfacePresets: true,
                                    onCommitColor: { hex in
                                        draft.customSurfaceHex = hex
                                        scheduleDebouncedSave()
                                    },
                                    onRecordRecent: { hex in
                                        draft.recordRecentColor(hex)
                                        commitImmediate()
                                    }
                                )
                            }
                            .padding(11)
                            .background(theme.subtleFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(theme.hairline, lineWidth: 0.75))
                        }
                    }
                    .padding(16)

                    Divider().padding(.leading, 16)

                    // Accent color selector (Unrestricted: System + Curated + Wheel/Eyedropper + #Hex + Recent)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Màu nhấn chủ đạo (Accent)")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Áp dụng đồng bộ cho điều hướng, lịch, biểu đồ, nút chính và báo cáo PDF")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("Theo màu macOS", isOn: toggleBinding(\.useSystemAccentColor))
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }

                        if !draft.useSystemAccentColor {
                            HStack {
                                Text("Chọn tự do:")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                FreeColorPickerRow(
                                    selectedHex: Binding(
                                        get: { draft.accentColorHex },
                                        set: { draft.accentColorHex = $0 }
                                    ),
                                    quickSwatches: UIStyle.accentColors,
                                    recentColors: draft.recentColorsHex,
                                    onCommitColor: { hex in
                                        draft.accentColorHex = hex
                                        scheduleDebouncedSave()
                                    },
                                    onRecordRecent: { hex in
                                        draft.recordRecentColor(hex)
                                        commitImmediate()
                                    }
                                )
                            }
                        } else {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Color(nsColor: .controlAccentColor))
                                    .frame(width: 12, height: 12)
                                Text("Đang tự động đồng bộ theo Accent Color trong Cài đặt Hệ thống macOS (\(Color.systemAccentHex()))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)

                    Divider().padding(.leading, 16)

                    // Color Vibrancy / Saturation Control
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Độ phủ & sắc độ màu")
                                .font(.system(size: 13.5, weight: .medium))
                            Text(draft.colorVibrancy.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("Độ phủ màu", selection: Binding(
                            get: { draft.colorVibrancy },
                            set: { val in
                                draft.colorVibrancy = val
                                commitImmediate()
                            }
                        )) {
                            ForEach(ColorVibrancy.allCases) { level in
                                Text(level.displayName).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    // Colorful Tags toggle with live preview pills
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tô màu tự động cho Thẻ phân loại (Tags)")
                                .font(.system(size: 13.5, weight: .medium))
                            HStack(spacing: 5) {
                                Text("Xem trước:")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TagPill(text: "Design")
                                TagPill(text: "API")
                                TagPill(text: "Ưu tiên")
                                TagPill(text: "QA")
                            }
                        }
                        Spacer()
                        Toggle("", isOn: toggleBinding(\.colorfulTagsEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    // Workspace Name
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Tên không gian làm việc")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Hiển thị trên Menu Bar và chế độ lời chào tối giản")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        TextField("ProjectHub", text: textBinding(\.workspaceName))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    // Greeting style
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Lời chào trang Tổng quan")
                                    .font(.system(size: 13.5, weight: .medium))
                                Text("Xem trước: \"\(draft.formattedGreeting())\"")
                                    .font(.caption)
                                    .foregroundStyle(liveAccent)
                            }
                            Spacer()
                            Picker("Lời chào", selection: Binding(
                                get: { draft.greetingStyle },
                                set: { val in
                                    draft.greetingStyle = val
                                    commitImmediate()
                                }
                            )) {
                                ForEach(GreetingStyle.allCases) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 190)
                        }

                        if draft.greetingStyle == .custom {
                            VStack(alignment: .leading, spacing: 4) {
                                TextField("VD: Bắt đầu ngày hiệu quả, {name}!", text: textBinding(\.customGreeting))
                                    .textFieldStyle(.roundedBorder)
                                Text("Mẹo: Dùng {name} để tự động chèn tên ngắn của bạn.")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    toggleRow(
                        title: "Hiển thị ảnh đại diện ở đầu trang Tổng quan",
                        subtitle: "Đặt ảnh đại diện cạnh lời chào để truy cập nhanh hồ sơ",
                        isOn: toggleBinding(\.showAvatarInDashboard)
                    )

                    Divider().padding(.leading, 16)

                    toggleRow(
                        title: "Hiển thị trạng thái & châm ngôn trên Tổng quan",
                        subtitle: "Nhắc nhở mục tiêu tập trung và trạng thái hiện tại của bạn",
                        isOn: toggleBinding(\.showDailyFocusMotto)
                    )
                }
            }
        }
    }

    // MARK: - Workflow Defaults & Reporting

    private var workflowDefaultsSection: some View {
        CleanSection("Mặc định Quy trình & Báo cáo") {
            HairlineSurface(cornerRadius: 10) {
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Màn hình mở đầu khi khởi động")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Chọn mục bạn muốn truy cập ngay mỗi lần mở ProjectHub")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("Mở đầu", selection: Binding(
                            get: { draft.defaultStartSection },
                            set: { val in
                                draft.defaultStartSection = val
                                commitImmediate()
                            }
                        )) {
                            ForEach(DefaultStartSection.allCases) { sec in
                                Label(sec.displayName, systemImage: sec.systemImage).tag(sec)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Mẫu dự án mặc định")
                                .font(.system(size: 13.5, weight: .medium))
                            Text("Tự động chọn sẵn mẫu khi bấm Tạo dự án mới (⌘N)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Picker("Mẫu dự án", selection: Binding(
                            get: { draft.defaultProjectTemplate },
                            set: { val in
                                draft.defaultProjectTemplate = val
                                commitImmediate()
                            }
                        )) {
                            ForEach(ProjectTemplate.allCases) { tpl in
                                Text(tpl.displayName).tag(tpl)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    Divider().padding(.leading, 16)

                    toggleRow(
                        title: "Tự điền tên tôi làm Người phụ trách dự án mới",
                        subtitle: "Điền sẵn \"\(draft.effectiveDisplayName)\" vào trường Khách hàng / Phụ trách",
                        isOn: toggleBinding(\.defaultOwnerForNewProjects)
                    )

                    Divider().padding(.leading, 16)

                    toggleRow(
                        title: "Ký tên cá nhân & ảnh đại diện vào Báo cáo",
                        subtitle: "Tự động hiển thị tên, chức danh, đơn vị và ảnh đại diện trên PDF, Markdown & Tóm tắt tuần",
                        isOn: toggleBinding(\.includeAuthorInReports)
                    )
                }
            }
        }
    }

    // MARK: - Subviews & Helpers

    private func appearanceCard(_ mode: AppAppearanceMode) -> some View {
        let selected = draft.appearanceMode == mode
        return Button {
            draft.appearanceMode = mode
            commitImmediate()
        } label: {
            VStack(spacing: 8) {
                // Mini macOS window mockup
                ZStack {
                    switch mode {
                    case .light:
                        miniWindowMockup(isDark: false)
                    case .dark:
                        miniWindowMockup(isDark: true)
                    case .system:
                        GeometryReader { geo in
                            HStack(spacing: 0) {
                                miniWindowMockup(isDark: false)
                                    .frame(width: geo.size.width / 2)
                                    .clipped()
                                miniWindowMockup(isDark: true)
                                    .frame(width: geo.size.width / 2)
                                    .clipped()
                            }
                        }
                    }
                }
                .frame(height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(selected ? liveAccent : UIStyle.strongHairline, lineWidth: selected ? 2 : 0.75)
                )

                HStack(spacing: 5) {
                    Image(systemName: mode.systemImage)
                        .font(.system(size: 11))
                        .foregroundStyle(selected ? liveAccent : .secondary)
                    Text(mode.displayName)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .primary : .secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(
                selected ? liveAccent.opacity(0.08) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(selected ? liveAccent.opacity(0.45) : UIStyle.hairline, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
    }

    private func surfaceThemeCard(_ themeOption: AppColorTheme) -> some View {
        let selected = draft.colorTheme == themeOption
        let previewProfile: UserProfile = {
            var copy = draft
            copy.colorTheme = themeOption
            return copy
        }()
        let resolved = AppThemePalette.resolve(
            profile: previewProfile,
            colorScheme: previewIsDark ? .dark : .light
        )
        let cardAccent: Color = {
            switch themeOption {
            case .native, .tinted, .customSurface: return liveAccent
            default: return Color(hex: themeOption.suggestedAccentHex)
            }
        }()

        return Button {
            draft.colorTheme = themeOption
            commitImmediate()
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                // Mini canvas & card preview
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Circle().fill(cardAccent).frame(width: 5, height: 5)
                        RoundedRectangle(cornerRadius: 1.5).fill(resolved.strongHairline).frame(width: 18, height: 3)
                        RoundedRectangle(cornerRadius: 1.5).fill(resolved.hairline).frame(width: 14, height: 3)
                        Spacer()
                    }
                    .padding(5)
                    .frame(width: 30)
                    .background(resolved.surfaceBg.opacity(0.75))

                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(resolved.surfaceBg)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .stroke(resolved.hairline, lineWidth: 0.6)
                            )
                            .overlay(alignment: .leading) {
                                HStack(spacing: 3) {
                                    RoundedRectangle(cornerRadius: 1).fill(cardAccent).frame(width: 12, height: 3)
                                    RoundedRectangle(cornerRadius: 1).fill(resolved.strongHairline).frame(width: 24, height: 3)
                                }
                                .padding(.horizontal, 5)
                            }
                            .frame(height: 13)

                        HStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(resolved.surfaceBg)
                                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(resolved.hairline, lineWidth: 0.6))
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(resolved.elevatedBg)
                                .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).stroke(resolved.hairline, lineWidth: 0.6))
                        }
                        .frame(height: 14)
                    }
                    .padding(5)
                    .frame(maxWidth: .infinity)
                    .background(resolved.canvasBg)
                }
                .frame(height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(selected ? liveAccent : theme.strongHairline, lineWidth: selected ? 1.8 : 0.75)
                )

                HStack(spacing: 5) {
                    Text(themeOption.displayName)
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(liveAccent)
                    }
                }
            }
            .padding(8)
            .background(
                selected ? liveAccent.opacity(0.08) : Color.clear,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(selected ? liveAccent.opacity(0.42) : theme.hairline, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .help(themeOption.subtitle)
    }

    private func miniWindowMockup(isDark: Bool) -> some View {
        let resolved = AppThemePalette.resolve(profile: draft, colorScheme: isDark ? .dark : .light)
        let bg = resolved.canvasBg
        let sidebarBg = resolved.surfaceBg
        let cardBg = resolved.elevatedBg
        let lineColor = isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.14)

        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 2.5) {
                    Circle().fill(Color.red.opacity(0.75)).frame(width: 4, height: 4)
                    Circle().fill(Color.yellow.opacity(0.75)).frame(width: 4, height: 4)
                    Circle().fill(Color.green.opacity(0.75)).frame(width: 4, height: 4)
                }
                RoundedRectangle(cornerRadius: 2).fill(liveAccent.opacity(0.8)).frame(height: 5)
                RoundedRectangle(cornerRadius: 2).fill(lineColor).frame(width: 24, height: 4)
                RoundedRectangle(cornerRadius: 2).fill(lineColor).frame(width: 20, height: 4)
                Spacer()
            }
            .padding(6)
            .frame(width: 40)
            .background(sidebarBg)

            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 3).fill(cardBg).frame(height: 16)
                    .overlay(
                        HStack(spacing: 4) {
                            Circle().fill(liveAccent).frame(width: 6, height: 6)
                            RoundedRectangle(cornerRadius: 1.5).fill(lineColor).frame(width: 34, height: 4)
                            Spacer()
                        }
                        .padding(.horizontal, 5)
                    )
                RoundedRectangle(cornerRadius: 3).fill(cardBg).frame(height: 22)
                Spacer()
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(bg)
        }
    }

    private func labeledField<Field: View>(_ label: String, @ViewBuilder field: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            field()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func textBinding(_ keyPath: WritableKeyPath<UserProfile, String>) -> Binding<String> {
        Binding(
            get: { draft[keyPath: keyPath] },
            set: { newValue in
                draft[keyPath: keyPath] = newValue
                scheduleDebouncedSave()
            }
        )
    }

    private func toggleBinding(_ keyPath: WritableKeyPath<UserProfile, Bool>) -> Binding<Bool> {
        Binding(
            get: { draft[keyPath: keyPath] },
            set: { newValue in
                draft[keyPath: keyPath] = newValue
                commitImmediate()
            }
        )
    }

    private func commitImmediate() {
        guard isLoaded else { return }
        debounceSaveTask?.cancel()
        store.saveUserProfile(draft, silent: true)
        flashSavedIndicator()
    }

    private func scheduleDebouncedSave() {
        guard isLoaded else { return }
        debounceSaveTask?.cancel()
        saveIndicator = "Đang lưu..."
        let snapshot = draft
        debounceSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                store.saveUserProfile(snapshot, silent: true)
                flashSavedIndicator()
            }
        }
    }

    private func flushPendingSave() {
        guard isLoaded else { return }
        debounceSaveTask?.cancel()
        if draft != store.userProfile {
            store.saveUserProfile(draft, silent: true)
        }
    }

    private func flashSavedIndicator() {
        withAnimation(AppleMotion.smooth) {
            saveIndicator = "Đã tự động lưu"
        }
    }

    private func handleAvatarDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let resolvedURL: URL?
                    if let data = item as? Data {
                        resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                    } else if let url = item as? URL {
                        resolvedURL = url
                    } else {
                        resolvedURL = nil
                    }
                    guard let url = resolvedURL else { return }
                    Task { @MainActor in
                        store.setAvatar(fromImageURL: url)
                    }
                }
                return true
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in
                        store.setAvatar(fromImageData: data)
                    }
                }
                return true
            }
        }
        return false
    }
}
