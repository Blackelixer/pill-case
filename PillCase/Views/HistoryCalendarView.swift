import SwiftUI

public struct HistoryCalendarView: View {
    @ObservedObject public var store: PillCaseStore

    @State private var displayedMonth: Date = Date()
    @State private var selectedDateKey: String = DateKey.string(from: Date())

    private let cal = Calendar.current
    private let weekdayHeaders = ["S", "M", "T", "W", "T", "F", "S"]

    public var body: some View {
        let prof = store.activeProfile
        let accent = prof.accentColor
        let adherence = store.monthAdherence(for: prof, monthDate: displayedMonth)
        let streaks = store.streaks(for: prof)

        VStack(alignment: .leading, spacing: 12) {
            // Header + Month switcher
            HStack {
                Text("History")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.09), in: Circle())
                    }
                    Text(monthTitle(displayedMonth))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(minWidth: 104)
                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(canGoNextMonth ? .white.opacity(0.85) : .white.opacity(0.28))
                            .frame(width: 28, height: 28)
                            .background(Color.white.opacity(0.09), in: Circle())
                    }
                    .disabled(!canGoNextMonth)
                }
            }

            // Stats row: Adherence %, Current Streak, Best Streak
            HStack(spacing: 8) {
                statTile(title: "Adherence", value: "\(adherence)%", accent: accent)
                statTile(title: "Streak", value: "\(streaks.current)d", accent: Color(hex: "#7CF0BC"))
                statTile(title: "Best", value: "\(streaks.best)d", accent: Color(hex: "#FFD859"))
            }

            // Weekday labels
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { idx in
                    Text(weekdayHeaders[idx])
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(.white.opacity(0.45))
                }

                // Day cells
                ForEach(monthDays(), id: \.id) { item in
                    if let date = item.date {
                        let key = DateKey.string(from: date)
                        let prog = store.dayProgress(for: prof, dateKey: key)
                        let ratio: Double = prog.total > 0 ? min(1.0, Double(prog.taken) / Double(prog.total)) : 0
                        let isSelected = key == selectedDateKey
                        let isToday = cal.isDateInToday(date)
                        let isFuture = date > cal.startOfDay(for: Date())

                        Button {
                            selectedDateKey = key
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(isFuture ? 0.06 : 0.14), lineWidth: 3)
                                if ratio > 0 {
                                    Circle()
                                        .trim(from: 0, to: ratio)
                                        .stroke(
                                            ratio >= 1.0 ? Color(hex: "#7CF0BC") : accent,
                                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                }
                                Text("\(cal.component(.day, from: date))")
                                    .font(.system(size: 12, weight: isToday || isSelected ? .bold : .medium, design: .rounded))
                                    .foregroundColor(isFuture ? .white.opacity(0.28) : (isSelected ? .white : .white.opacity(0.86)))
                            }
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(isSelected ? accent.opacity(0.24) : (isToday ? Color.white.opacity(0.08) : Color.clear))
                            )
                        }
                        .disabled(isFuture)
                    } else {
                        Color.clear.frame(height: 34)
                    }
                }
            }

            // Selected day dose details
            selectedDayDetails(profile: prof, accent: accent)
        }
        .padding(14)
        .glassCard()
    }

    @ViewBuilder
    private func selectedDayDetails(profile: FamilyProfile, accent: Color) -> some View {
        let dayLogs = store.logs(for: profile.id, dateKey: selectedDateKey)
        let selectedDate = DateKey.date(from: selectedDateKey) ?? Date()
        let isToday = cal.isDateInToday(selectedDate)
        let loggedMedIds = Set(dayLogs.map(\.medId))

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(dayDetailTitle(selectedDate))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(accent)
                Spacer()
                Text("\(dayLogs.count) logged")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }

            if dayLogs.isEmpty && !isToday {
                Text("No doses recorded on this day.")
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.vertical, 4)
            } else {
                ForEach(dayLogs) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Color(hex: "#7CF0BC"))
                        Text(entry.medName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(.white)
                        if !entry.dose.isEmpty {
                            Text(entry.dose)
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        Spacer()
                        Text(timeFormatted(entry.takenAt))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundColor(.white.opacity(0.72))
                    }
                }
                if isToday {
                    let remaining = profile.meds.filter { !loggedMedIds.contains($0.id) }
                    ForEach(remaining) { med in
                        HStack(spacing: 8) {
                            Image(systemName: "circle")
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.35))
                            Text(med.name)
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.65))
                            Spacer()
                            Text("Due")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(.white.opacity(0.45))
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private func statTile(title: String, value: String, accent: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(accent)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.64))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }

    private struct CalendarDayItem: Identifiable {
        let id: String
        let date: Date?
    }

    private func monthDays() -> [CalendarDayItem] {
        guard let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: displayedMonth)),
              let range = cal.range(of: .day, in: .month, for: firstOfMonth) else {
            return []
        }
        let leadingBlanks = DateKey.weekdayIndex(for: firstOfMonth)
        var items: [CalendarDayItem] = (0..<leadingBlanks).map { CalendarDayItem(id: "blank-\($0)", date: nil) }
        for d in range {
            if let date = cal.date(byAdding: .day, value: d - 1, to: firstOfMonth) {
                items.append(CalendarDayItem(id: DateKey.string(from: date), date: date))
            }
        }
        return items
    }

    private var canGoNextMonth: Bool {
        let nowComps = cal.dateComponents([.year, .month], from: Date())
        let dispComps = cal.dateComponents([.year, .month], from: displayedMonth)
        if let ny = nowComps.year, let nm = nowComps.month, let dy = dispComps.year, let dm = dispComps.month {
            return dy < ny || (dy == ny && dm < nm)
        }
        return false
    }

    private func shiftMonth(by delta: Int) {
        if let next = cal.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = next
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let df = DateFormatter()
        df.dateFormat = "MMMM yyyy"
        return df.string(from: date)
    }

    private func dayDetailTitle(_ date: Date) -> String {
        if cal.isDateInToday(date) { return "Today" }
        let df = DateFormatter()
        df.dateStyle = .medium
        return df.string(from: date)
    }

    private func timeFormatted(_ date: Date) -> String {
        let df = DateFormatter()
        df.timeStyle = .short
        return df.string(from: date)
    }
}
