import ProjectHubCore
import SwiftUI

struct CalendarHubView: View {
    @Bindable var store: AppStore
    @State private var isCreatingEvent = false
    @State private var editingEvent: CalendarEventRecord?
    @State private var filterSource: CalendarSource? = nil
    @State private var showPastEvents = false
    @State private var displayedMonth = Date()
    @State private var selectedDay: Date? = nil
    @Environment(\.appTheme) private var theme

    private var filteredEvents: [CalendarEventRecord] {
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return store.calendarEvents
            .filter { ev in
                let sourceMatch = filterSource == nil || ev.source == filterSource
                if let selectedDay {
                    return sourceMatch && Calendar.current.isDate(ev.startDate, inSameDayAs: selectedDay)
                }
                let timeMatch = showPastEvents || ev.endDate >= startOfToday
                return sourceMatch && timeMatch
            }
            .sorted { $0.startDate < $1.startDate }
    }

    private var upcomingDeadlines: [TaskItem] {
        store.tasks
            .filter { $0.status != .done && $0.dueDate != nil }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var tasksForSelectedDay: [TaskItem] {
        guard let selectedDay else { return [] }
        return store.tasks
            .filter { task in
                guard let due = task.dueDate else { return false }
                return Calendar.current.isDate(due, inSameDayAs: selectedDay)
            }
            .sorted { lhs, rhs in
                if (lhs.status == .done) != (rhs.status == .done) { return lhs.status != .done }
                return lhs.priority.sortRank > rhs.priority.sortRank
            }
    }

    private var milestonesForSelectedDay: [Milestone] {
        guard let selectedDay else { return [] }
        return store.milestones.filter { Calendar.current.isDate($0.dueDate, inSameDayAs: selectedDay) }
    }

    private var eventDaysInMonth: Set<Int> {
        let cal = Calendar.current
        var days = Set<Int>()
        for ev in store.calendarEvents where cal.isDate(ev.startDate, equalTo: displayedMonth, toGranularity: .month) {
            days.insert(cal.component(.day, from: ev.startDate))
        }
        for t in upcomingDeadlines {
            if let d = t.dueDate, cal.isDate(d, equalTo: displayedMonth, toGranularity: .month) {
                days.insert(cal.component(.day, from: d))
            }
        }
        for ms in store.milestones where cal.isDate(ms.dueDate, equalTo: displayedMonth, toGranularity: .month) {
            days.insert(cal.component(.day, from: ms.dueDate))
        }
        return days
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 6) {
                    sourceFilterPill("Tất cả", source: nil)
                    ForEach(CalendarSource.allCases) { src in
                        sourceFilterPill(src.displayName, source: src)
                    }
                    if selectedDay == nil {
                        Toggle("Hiện cả lịch đã qua", isOn: $showPastEvents)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                            .padding(.leading, 8)
                    }
                    if let selectedDay {
                        Button {
                            withAnimation(AppleMotion.snappy) { self.selectedDay = nil }
                        } label: {
                            Label("Ngày \(UIStyle.dayMonth(selectedDay)) ✕", systemImage: "line.3.horizontal.decrease.circle")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Spacer()
                    if store.isSyncingCloud {
                        ProgressView().controlSize(.small)
                    }
                }

                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 22) {
                        if let selectedDay, (!tasksForSelectedDay.isEmpty || !milestonesForSelectedDay.isEmpty) {
                            CleanSection("Hạn chót & Mốc ngày \(UIStyle.dayMonth(selectedDay))", count: tasksForSelectedDay.count + milestonesForSelectedDay.count) {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        ForEach(milestonesForSelectedDay) { ms in
                                            HStack(spacing: 10) {
                                                Image(systemName: ms.isCompleted ? "flag.checkered.circle.fill" : "flag.circle.fill")
                                                    .foregroundStyle(ms.isCompleted ? Color(hex: "#1F8A65") : Color(hex: "#C97A18"))
                                                VStack(alignment: .leading, spacing: 1) {
                                                    Text(ms.title).font(.system(size: 13, weight: .medium))
                                                    Text("Mốc · \(store.project(for: ms.projectId)?.name ?? "")")
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                }
                                                Spacer()
                                                Button("Mở dự án") { store.selectedSection = .project(ms.projectId) }
                                                    .buttonStyle(.bordered)
                                                    .controlSize(.mini)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            Divider().padding(.leading, 40)
                                        }
                                        ForEach(Array(tasksForSelectedDay.enumerated()), id: \.element.id) { idx, task in
                                            let proj = store.project(for: task.projectId)
                                            HStack(spacing: 10) {
                                                Button {
                                                    _ = store.toggleTaskCompletion(task)
                                                } label: {
                                                    Image(systemName: task.status == .done ? "checkmark.circle.fill" : (task.status == .inProgress ? "circle.inset.filled" : "circle"))
                                                        .font(.system(size: 15))
                                                        .foregroundStyle(UIStyle.color(for: task.status))
                                                }
                                                .buttonStyle(.plain)
                                                .help(task.status == .done ? "Bỏ đánh dấu hoàn thành" : "Đánh dấu hoàn thành")

                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(task.title)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .strikethrough(task.status == .done)
                                                        .foregroundStyle(task.status == .done ? .secondary : .primary)
                                                    HStack(spacing: 5) {
                                                        if let proj {
                                                            ProjectLogoView(project: proj, size: 13, cornerRadius: 3)
                                                            Text(proj.name)
                                                        } else {
                                                            Text("Deadline")
                                                        }
                                                    }
                                                    .font(.caption)
                                                    .foregroundStyle(task.isOverdue ? UIStyle.danger : .secondary)
                                                }
                                                Spacer()
                                                Button("Mở dự án") { store.selectedSection = .project(task.projectId) }
                                                    .buttonStyle(.bordered)
                                                    .controlSize(.mini)
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .opacity(task.status == .done ? 0.72 : 1.0)
                                            if idx < tasksForSelectedDay.count - 1 {
                                                Divider().padding(.leading, 40)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        CleanSection("Lịch trình", count: filteredEvents.count) {
                            VStack(spacing: 10) {
                                InlineQuickEventBar(store: store, targetDay: selectedDay)

                                if filteredEvents.isEmpty {
                                    HairlineSurface(cornerRadius: 10, padding: 28) {
                                        VStack(spacing: 6) {
                                            Image(systemName: "calendar")
                                                .font(.title2)
                                                .foregroundStyle(.tertiary)
                                            Text(selectedDay != nil ? "Không có sự kiện lịch trong ngày đã chọn" : "Chưa có sự kiện nào")
                                                .font(.subheadline.weight(.medium))
                                                .foregroundStyle(.secondary)
                                            Text("Gõ nhanh ở thanh trên hoặc đồng bộ từ Google / Apple Calendar.")
                                                .font(.caption)
                                                .foregroundStyle(.tertiary)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                } else {
                                    HairlineSurface(cornerRadius: 10) {
                                        VStack(spacing: 0) {
                                            ForEach(Array(filteredEvents.enumerated()), id: \.element.id) { idx, ev in
                                                AgendaEventRowView(
                                                    event: ev,
                                                    project: ev.projectId.flatMap { store.project(for: $0) },
                                                    allProjects: store.projects,
                                                    onOpenLink: { try? MacOSBridge.openURLString(ev.locationOrLink) },
                                                    onEdit: { editingEvent = ev },
                                                    onAssignProject: { pid in
                                                        store.assignProject(pid, to: ev)
                                                    },
                                                    onDelete: {
                                                        store.deleteCalendarEvent(ev)
                                                    }
                                                )
                                                if idx < filteredEvents.count - 1 {
                                                    Divider().padding(.leading, 84)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 24) {
                        miniMonthCalendar

                        CleanSection("Deadline công việc", count: upcomingDeadlines.count) {
                            if upcomingDeadlines.isEmpty {
                                Text("Không có hạn chót nào đang chờ.")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            } else {
                                HairlineSurface(cornerRadius: 10) {
                                    VStack(spacing: 0) {
                                        let visible = Array(upcomingDeadlines.prefix(10))
                                        ForEach(Array(visible.enumerated()), id: \.element.id) { idx, task in
                                            HStack(spacing: 10) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(task.title)
                                                        .font(.system(size: 12.5, weight: .medium))
                                                        .lineLimit(1)
                                                    HStack(spacing: 5) {
                                                        Text(store.project(for: task.projectId)?.name ?? "")
                                                            .foregroundStyle(.secondary)
                                                        Text("· \(UIStyle.compactDate(task.dueDate))")
                                                            .foregroundStyle(task.isOverdue ? Color(hex: "#D13B3B") : .secondary)
                                                    }
                                                    .font(.system(size: 11))
                                                }
                                                Spacer()
                                                StyledMenu(alignment: .trailing, entries: {
                                                    [
                                                        .item(title: "Google Calendar", systemImage: "calendar") {
                                                            Task { await store.pushTaskDeadlineToCalendar(task, target: .googleCalendar) }
                                                        },
                                                        .item(title: "Apple Calendar (macOS)", systemImage: "calendar") {
                                                            Task { await store.pushTaskDeadlineToCalendar(task, target: .appleCalendar) }
                                                        },
                                                        .item(title: "Lịch nội bộ ProjectHub", systemImage: "calendar.badge.plus") {
                                                            Task { await store.pushTaskDeadlineToCalendar(task, target: .local) }
                                                        }
                                                    ]
                                                }) {
                                                    Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                                                        .font(.system(size: 12.5))
                                                        .foregroundStyle(task.calendarEventId != nil ? Color(hex: "#1F8A65") : .secondary)
                                                        .frame(width: 22, height: 22)
                                                }
                                                .fixedSize()
                                                .help("Đẩy hạn chót lên Google / Apple Calendar")
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)

                                            if idx < visible.count - 1 {
                                                Divider().padding(.leading, 12)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(width: 310)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 20)
            .frame(maxWidth: 1320, alignment: .leading)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(UIStyle.fullVietnameseDate())
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("Lịch & Deadline")
                            .font(.system(size: 22, weight: .semibold))
                            .tracking(-0.3)
                    }
                    Spacer()

                    HStack(spacing: 8) {
                        Button {
                            Task { await store.syncGoogleCalendar() }
                        } label: {
                            Label("Đồng bộ Google", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.isSyncingCloud)

                        Button {
                            Task { await store.syncAppleCalendar() }
                        } label: {
                            Label("Apple Calendar", systemImage: "calendar")
                        }
                        .buttonStyle(.bordered)
                        .disabled(store.isSyncingCloud)

                        Button {
                            isCreatingEvent = true
                        } label: {
                            Label("Sự kiện mới", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 13)
                Divider()
            }
            .background(ThemedHeaderBackground())
        }
        .sheet(isPresented: $isCreatingEvent) {
            CreateCalendarEventSheet(store: store, existingEvent: nil, initialDate: selectedDay)
        }
        .sheet(item: $editingEvent) { ev in
            CreateCalendarEventSheet(store: store, existingEvent: ev, initialDate: nil)
        }
    }

    private func sourceFilterPill(_ title: String, source: CalendarSource?) -> some View {
        let active = filterSource == source
        return Button(title) {
            withAnimation(AppleMotion.snappy) {
                filterSource = source
            }
        }
        .font(.system(size: 12, weight: active ? .semibold : .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(active ? theme.accent.opacity(0.14) : theme.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(active ? theme.accent.opacity(0.45) : theme.hairline, lineWidth: 0.75))
        .foregroundStyle(active ? theme.accent : .secondary)
        .buttonStyle(.plain)
    }

    private var miniMonthCalendar: some View {
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: displayedMonth)) ?? displayedMonth
        let daysRange = cal.range(of: .day, in: .month, for: monthStart) ?? 1..<31
        let firstWeekday = (cal.component(.weekday, from: monthStart) + 5) % 7
        let headers = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
        let markedDays = eventDaysInMonth

        return HairlineSurface(cornerRadius: 10, padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    Text(UIStyle.monthYear(monthStart))
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    HStack(spacing: 6) {
                        Button {
                            displayedMonth = cal.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                        } label: {
                            Image(systemName: "chevron.left").font(.caption)
                        }
                        .buttonStyle(.plain)

                        Button("Hôm nay") {
                            displayedMonth = Date()
                            selectedDay = nil
                        }
                        .font(.caption2)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)

                        Button {
                            displayedMonth = cal.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                        } label: {
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                    ForEach(headers, id: \.self) { h in
                        Text(h)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(0..<firstWeekday, id: \.self) { _ in
                        Color.clear.frame(height: 26)
                    }
                    ForEach(Array(daysRange), id: \.self) { day in
                        let date = cal.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
                        let isToday = cal.isDateInToday(date)
                        let isSelected = selectedDay.map { cal.isDate($0, inSameDayAs: date) } ?? false
                        let hasDot = markedDays.contains(day)

                        Button {
                            withAnimation(AppleMotion.snappy) {
                                selectedDay = isSelected ? nil : date
                            }
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(day)")
                                    .font(.system(size: 11.5, weight: (isToday || isSelected) ? .semibold : .regular).monospacedDigit())
                                    .foregroundStyle(isSelected ? Color.contrastingForeground(forHex: theme.accentHex) : (isToday ? theme.accent : .primary))
                                Circle()
                                    .fill(hasDot ? (isSelected ? Color.contrastingForeground(forHex: theme.accentHex) : theme.accent) : Color.clear)
                                    .frame(width: 3.5, height: 3.5)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? theme.accent : (isToday ? theme.accent.opacity(0.12) : Color.clear))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

private struct AgendaEventRowView: View {
    let event: CalendarEventRecord
    let project: Project?
    let allProjects: [Project]
    let onOpenLink: () -> Void
    let onEdit: () -> Void
    let onAssignProject: (UUID?) -> Void
    let onDelete: () -> Void

    @State private var isHovered = false
    @Environment(\.appTheme) private var theme

    private var barColor: Color {
        if let project { return Color(hex: project.colorHex) }
        switch event.source {
        case .googleCalendar: return UIStyle.success
        case .appleCalendar: return UIStyle.warning
        case .local: return theme.accent
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(UIStyle.dayMonth(event.startDate))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                Text(event.isAllDay ? "Cả ngày" : event.startDate.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(width: 54, alignment: .trailing)

            RoundedRectangle(cornerRadius: 1.5)
                .fill(barColor)
                .frame(width: 3, height: 34)

            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(event.title)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(event.source.displayName)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.tertiary)
                    }
                    if let project {
                        HStack(spacing: 5) {
                            ProjectLogoView(project: project, size: 14, cornerRadius: 3.5)
                            Text(project.name)
                                .font(.caption)
                                .foregroundStyle(Color(hex: project.colorHex))
                        }
                    } else if !event.notes.isEmpty {
                        Text(event.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 10)

            HStack(spacing: 8) {
                if event.locationOrLink.contains("http") {
                    Button("Mở link", action: onOpenLink)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                }

                StyledMenu(alignment: .trailing, entries: {
                    var list: [StyledMenuEntry] = [
                        .item(title: "Không gắn dự án", systemImage: "folder", isSelected: event.projectId == nil) {
                            onAssignProject(nil)
                        },
                        .divider
                    ]
                    list.append(contentsOf: allProjects.map { p in
                        .item(
                            title: p.code.isEmpty ? p.name : "\(p.code) · \(p.name)",
                            image: SharedProjectLogoCache.shared.menuIcon(for: p, size: 16, cornerRadius: 4),
                            isSelected: event.projectId == p.id
                        ) {
                            onAssignProject(p.id)
                        }
                    })
                    return list
                }) {
                    Image(systemName: "folder.badge.plus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                }
                .fixedSize()
                .help("Gắn sự kiện vào dự án")

                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Chỉnh sửa sự kiện")

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .frame(width: 130, alignment: .trailing)
            .opacity(isHovered ? 1 : 0)
            .allowsHitTesting(isHovered)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 2, perform: onEdit)
    }
}

struct CreateCalendarEventSheet: View {
    @Bindable var store: AppStore
    var existingEvent: CalendarEventRecord? = nil
    var initialDate: Date? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var notes = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var startDate = Date().addingTimeInterval(3600)
    @State private var endDate = Date().addingTimeInterval(7200)
    @State private var isAllDay = false
    @State private var locationOrLink = ""
    @State private var targetDestination: CalendarSource = .local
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
                title: existingEvent == nil ? "Tạo sự kiện mới" : "Chỉnh sửa sự kiện",
                subtitle: selectedProject?.name ?? targetDestination.displayName,
                codeBadge: selectedProject.flatMap { $0.code.isEmpty ? nil : $0.code },
                onClose: { dismiss() }
            ) {
                if let selectedProject {
                    ProjectLogoView(project: selectedProject, size: 34)
                } else {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(store.accentColor)
                        .frame(width: 34, height: 34)
                        .background(store.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            Form {
                Section("Thông tin sự kiện") {
                    TextField("Tiêu đề sự kiện *", text: $title, prompt: Text("VD: Họp chốt tiến độ tuần"))
                        .focused($titleFocused)
                        .onSubmit { saveEvent() }
                    Picker("Dự án liên quan", selection: $selectedProjectId) {
                        Text("Chung (không gắn dự án)").tag(UUID?.none)
                        ForEach(store.projects) { p in
                            Text(p.code.isEmpty ? p.name : "[\(p.code)] \(p.name)").tag(UUID?.some(p.id))
                        }
                    }
                    if existingEvent == nil {
                        Picker("Đồng bộ tới", selection: $targetDestination) {
                            Text("Nội bộ ProjectHub").tag(CalendarSource.local)
                            Text("Google Calendar (API)").tag(CalendarSource.googleCalendar)
                            Text("Apple Calendar (EventKit)").tag(CalendarSource.appleCalendar)
                        }
                    }
                }

                Section("Thời gian & Địa điểm") {
                    Toggle("Sự kiện cả ngày", isOn: $isAllDay)
                    DatePicker("Bắt đầu", selection: $startDate, displayedComponents: isAllDay ? [.date] : [.date, .hourAndMinute])
                    if !isAllDay {
                        DatePicker("Kết thúc", selection: $endDate, displayedComponents: [.date, .hourAndMinute])
                    }
                    TextField("Địa điểm / Link họp", text: $locationOrLink, prompt: Text("VD: Google Meet, Zoom, Phòng họp A"))
                }

                Section("Ghi chú") {
                    ZStack(alignment: .topLeading) {
                        if notes.isEmpty {
                            Text("Nội dung chuẩn bị, agenda cuộc họp...")
                                .font(.system(size: 12.5))
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 6)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $notes)
                            .font(.system(size: 12.5))
                            .scrollContentBackground(.hidden)
                            .padding(2)
                    }
                    .frame(minHeight: 68, maxHeight: 120)
                    .background(UIStyle.elevatedBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(UIStyle.hairline, lineWidth: 0.75))
                }
            }
            .formStyle(.grouped)

            MacModalFooter(
                primaryTitle: existingEvent == nil ? "Tạo sự kiện" : "Lưu thay đổi",
                primaryDisabled: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                primaryTint: projectAccent,
                onCancel: { dismiss() },
                onPrimary: saveEvent
            ) {
                if let existingEvent {
                    Button("Xóa", role: .destructive) {
                        store.deleteCalendarEvent(existingEvent)
                        dismiss()
                    }
                }
            }
        }
        .adaptiveModalFrame(
            minWidth: 460,
            idealWidth: 540,
            maxWidth: 780,
            minHeight: 420,
            idealHeight: 520,
            maxHeight: 760
        )
        .onAppear {
            if let ev = existingEvent {
                title = ev.title
                notes = ev.notes
                selectedProjectId = ev.projectId
                startDate = ev.startDate
                endDate = ev.endDate
                isAllDay = ev.isAllDay
                locationOrLink = ev.locationOrLink
                targetDestination = ev.source
            } else {
                if let initialDate {
                    let cal = Calendar.current
                    let start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: initialDate) ?? initialDate
                    startDate = start
                    endDate = start.addingTimeInterval(3600)
                }
                titleFocused = true
            }
        }
    }

    private func saveEvent() {
        Task {
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { return }
            let computedEnd = isAllDay ? startDate.addingTimeInterval(3600) : max(endDate, startDate.addingTimeInterval(1800))

            if var updated = existingEvent {
                updated.title = t
                updated.notes = notes
                updated.projectId = selectedProjectId
                updated.startDate = startDate
                updated.endDate = computedEnd
                updated.locationOrLink = locationOrLink
                updated.isAllDay = isAllDay
                store.saveCalendarEvent(updated)
                store.showToast("Đã cập nhật sự kiện")
                dismiss()
                return
            }

            switch targetDestination {
            case .local:
                store.saveCalendarEvent(CalendarEventRecord(
                    projectId: selectedProjectId,
                    source: .local,
                    title: t,
                    notes: notes,
                    startDate: startDate,
                    endDate: computedEnd,
                    locationOrLink: locationOrLink,
                    isAllDay: isAllDay
                ))
                store.showToast("Đã thêm sự kiện vào lịch")
                dismiss()
            case .googleCalendar:
                do {
                    let created = try await store.googleService.createGoogleCalendarEvent(
                        clientId: store.oauthSettings.googleClientId,
                        clientSecret: store.oauthSettings.googleClientSecret,
                        projectId: selectedProjectId,
                        title: t,
                        notes: notes,
                        startDate: startDate,
                        endDate: computedEnd,
                        isAllDay: isAllDay
                    )
                    store.saveCalendarEvent(created)
                    store.showToast("Đã tạo sự kiện trên Google Calendar")
                    dismiss()
                } catch {
                    store.showToast(error.localizedDescription, isError: true)
                }
            case .appleCalendar:
                do {
                    let created = try await AppleCalendarService.createEvent(
                        projectId: selectedProjectId,
                        title: t,
                        notes: notes,
                        startDate: startDate,
                        endDate: computedEnd,
                        isAllDay: isAllDay
                    )
                    store.saveCalendarEvent(created)
                    store.showToast("Đã tạo sự kiện trên Apple Calendar")
                    dismiss()
                } catch {
                    store.showToast(error.localizedDescription, isError: true)
                }
            }
        }
    }
}
