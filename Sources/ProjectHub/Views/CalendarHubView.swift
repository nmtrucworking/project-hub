import ProjectHubCore
import SwiftUI

struct CalendarHubView: View {
    @Bindable var store: AppStore
    @State private var isCreatingEvent = false
    @State private var filterSource: CalendarSource? = nil
    @State private var displayedMonth = Date()
    @State private var selectedDay: Date? = nil
    @State private var hoveredEventId: UUID?

    private var filteredEvents: [CalendarEventRecord] {
        store.calendarEvents
            .filter { ev in
                let sourceMatch = filterSource == nil || ev.source == filterSource
                let dayMatch = selectedDay == nil || Calendar.current.isDate(ev.startDate, inSameDayAs: selectedDay!)
                return sourceMatch && dayMatch
            }
            .sorted { $0.startDate < $1.startDate }
    }

    private var upcomingDeadlines: [TaskItem] {
        store.tasks
            .filter { $0.status != .done && $0.dueDate != nil }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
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
        return days
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Clean Editorial Header
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(UIStyle.fullVietnameseDate())
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("Lịch & Deadline")
                            .font(.system(size: 26, weight: .semibold))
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

                // Subtle Source Filter Strip
                HStack(spacing: 6) {
                    sourceFilterPill("Tất cả", source: nil)
                    ForEach(CalendarSource.allCases) { src in
                        sourceFilterPill(src.displayName, source: src)
                    }
                    if let selectedDay {
                        Button {
                            self.selectedDay = nil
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

                // 2-Column Layout: Agenda + Right Mini-Calendar & Deadlines
                HStack(alignment: .top, spacing: 26) {
                    CleanSection("Lịch trình", count: filteredEvents.count) {
                        if filteredEvents.isEmpty {
                            HairlineSurface(cornerRadius: 10, padding: 32) {
                                VStack(spacing: 8) {
                                    Image(systemName: "calendar")
                                        .font(.title2)
                                        .foregroundStyle(.tertiary)
                                    Text(selectedDay != nil ? "Không có sự kiện trong ngày đã chọn" : "Chưa có sự kiện nào")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    Text("Đồng bộ từ Google Calendar / Apple Calendar hoặc tạo sự kiện mới.")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        } else {
                            HairlineSurface(cornerRadius: 10) {
                                VStack(spacing: 0) {
                                    ForEach(Array(filteredEvents.enumerated()), id: \.element.id) { idx, ev in
                                        agendaEventRow(ev)
                                        if idx < filteredEvents.count - 1 {
                                            Divider().padding(.leading, 84)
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
                                        ForEach(Array(upcomingDeadlines.prefix(10).enumerated()), id: \.element.id) { idx, task in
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
                                                Button {
                                                    Task { await store.pushTaskDeadlineToCalendar(task) }
                                                } label: {
                                                    Image(systemName: task.calendarEventId != nil ? "calendar.badge.checkmark" : "calendar.badge.plus")
                                                        .font(.system(size: 12))
                                                        .foregroundStyle(task.calendarEventId != nil ? Color(hex: "#1F8A65") : .secondary)
                                                }
                                                .buttonStyle(.plain)
                                                .help("Đẩy lên Google Calendar")
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)

                                            if idx < min(upcomingDeadlines.count, 10) - 1 {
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
            .padding(.vertical, 24)
            .frame(maxWidth: 1320, alignment: .leading)
        }
        .sheet(isPresented: $isCreatingEvent) {
            CreateCalendarEventSheet(store: store)
        }
    }

    private func sourceFilterPill(_ title: String, source: CalendarSource?) -> some View {
        let active = filterSource == source
        return Button(title) {
            withAnimation(.easeOut(duration: 0.14)) {
                filterSource = source
            }
        }
        .font(.system(size: 12, weight: active ? .semibold : .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(active ? UIStyle.elevatedBg : UIStyle.subtleFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(active ? UIStyle.strongHairline : UIStyle.hairline, lineWidth: 0.75))
        .foregroundStyle(active ? .primary : .secondary)
        .buttonStyle(.plain)
    }

    private func agendaEventRow(_ ev: CalendarEventRecord) -> some View {
        let isHovered = hoveredEventId == ev.id
        let barColor: Color = {
            if let pid = ev.projectId, let p = store.project(for: pid) {
                return Color(hex: p.colorHex)
            }
            switch ev.source {
            case .googleCalendar: return Color(hex: "#1F8A65")
            case .appleCalendar: return Color(hex: "#C97A18")
            case .local: return Color(hex: "#2F66D0")
            }
        }()

        return HStack(spacing: 12) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(UIStyle.dayMonth(ev.startDate))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                Text(ev.isAllDay ? "Cả ngày" : ev.startDate.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(width: 54, alignment: .trailing)

            RoundedRectangle(cornerRadius: 1.5)
                .fill(barColor)
                .frame(width: 3, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(ev.title)
                        .font(.system(size: 13.5, weight: .medium))
                    Text(ev.source.displayName)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
                if let pid = ev.projectId, let p = store.project(for: pid) {
                    Text(p.name)
                        .font(.caption)
                        .foregroundStyle(Color(hex: p.colorHex))
                } else if !ev.notes.isEmpty {
                    Text(ev.notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            if isHovered {
                HStack(spacing: 8) {
                    if ev.locationOrLink.contains("http") {
                        Button("Mở link") {
                            try? MacOSBridge.openURLString(ev.locationOrLink)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                    Button {
                        store.deleteCalendarEvent(ev)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(isHovered ? UIStyle.hoverFill : Color.clear)
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                hoveredEventId = hovering ? ev.id : nil
            }
        }
    }

    // MARK: - Compact Interactive Month Calendar

    private var miniMonthCalendar: some View {
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: displayedMonth)) ?? displayedMonth
        let daysRange = cal.range(of: .day, in: .month, for: monthStart) ?? 1..<31
        let firstWeekday = (cal.component(.weekday, from: monthStart) + 5) % 7 // Monday = 0
        let headers = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]
        let markedDays = eventDaysInMonth

        let titleFmt: String = {
            let df = DateFormatter()
            df.locale = Locale(identifier: "vi_VN")
            df.dateFormat = "MMMM, yyyy"
            let s = df.string(from: monthStart)
            return s.prefix(1).uppercased() + s.dropFirst()
        }()

        return HairlineSurface(cornerRadius: 10, padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    Text(titleFmt)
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
                            selectedDay = isSelected ? nil : date
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(day)")
                                    .font(.system(size: 11.5, weight: (isToday || isSelected) ? .semibold : .regular).monospacedDigit())
                                    .foregroundStyle(isSelected ? .white : (isToday ? Color(hex: "#2F66D0") : .primary))
                                Circle()
                                    .fill(hasDot ? (isSelected ? Color.white : Color(hex: "#2F66D0")) : Color.clear)
                                    .frame(width: 3.5, height: 3.5)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(isSelected ? Color(hex: "#2F66D0") : (isToday ? Color(hex: "#2F66D0").opacity(0.1) : Color.clear))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct CreateCalendarEventSheet: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var notes = ""
    @State private var selectedProjectId: UUID? = nil
    @State private var startDate = Date().addingTimeInterval(3600)
    @State private var endDate = Date().addingTimeInterval(7200)
    @State private var locationOrLink = ""
    @State private var targetDestination: CalendarSource = .local

    var body: some View {
        VStack(spacing: 0) {
            Text("Tạo sự kiện mới")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            Divider()

            Form {
                TextField("Tiêu đề sự kiện *", text: $title)
                Picker("Dự án liên quan", selection: $selectedProjectId) {
                    Text("Chung (không gắn dự án)").tag(UUID?.none)
                    ForEach(store.projects) { p in
                        Text(p.name).tag(UUID?.some(p.id))
                    }
                }
                Picker("Đồng bộ tới", selection: $targetDestination) {
                    Text("Nội bộ ProjectHub").tag(CalendarSource.local)
                    Text("Google Calendar (API)").tag(CalendarSource.googleCalendar)
                    Text("Apple Calendar (EventKit)").tag(CalendarSource.appleCalendar)
                }
                DatePicker("Bắt đầu", selection: $startDate)
                DatePicker("Kết thúc", selection: $endDate)
                TextField("Địa điểm / Link họp", text: $locationOrLink)
                TextField("Ghi chú", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Spacer()
                Button("Hủy") { dismiss() }
                Button("Tạo sự kiện") {
                    Task {
                        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        switch targetDestination {
                        case .local:
                            store.saveCalendarEvent(CalendarEventRecord(
                                projectId: selectedProjectId,
                                source: .local,
                                title: t,
                                notes: notes,
                                startDate: startDate,
                                endDate: max(endDate, startDate.addingTimeInterval(1800)),
                                locationOrLink: locationOrLink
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
                                    endDate: max(endDate, startDate.addingTimeInterval(1800))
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
                                    endDate: max(endDate, startDate.addingTimeInterval(1800))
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
                .buttonStyle(.borderedProminent)
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
        }
        .frame(width: 480, height: 430)
    }
}
