import Foundation
import SwiftUI

@MainActor
public final class PillCaseStore: ObservableObject {
    @Published public var state: AppPersistedState
    private let storageURL: URL
    private let skipNotifications: Bool

    public init(storageURL: URL? = nil, skipNotifications: Bool = false) {
        self.skipNotifications = skipNotifications
        if let custom = storageURL {
            self.storageURL = custom
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.storageURL = docs.appendingPathComponent("pillcase-state.json")
        }

        if let data = try? Data(contentsOf: self.storageURL),
           let decoded = try? JSONDecoder.pillCaseDecoder.decode(AppPersistedState.self, from: data),
           !decoded.profiles.isEmpty {
            self.state = decoded
        } else {
            self.state = AppPersistedState.seededDefault()
            save()
        }

        if !skipNotifications {
            NotificationService.shared.onMarkTakenFromNotification = { [weak self] profileId, medId in
                Task { @MainActor in
                    self?.markMedTakenToday(profileId: profileId, medId: medId)
                }
            }
        }
    }

    public var activeProfileIndex: Int {
        if let id = state.activeProfileId,
           let idx = state.profiles.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return 0
    }

    public var activeProfile: FamilyProfile {
        state.profiles[activeProfileIndex]
    }

    public var todayWeekday: Int {
        DateKey.weekdayIndex(for: Date())
    }

    public var currentWeekKey: String {
        DateKey.weekStartKey(for: Date())
    }

    private func weekBucketKey(profileId: UUID, weekKey: String? = nil) -> String {
        "\(profileId.uuidString)|\(weekKey ?? currentWeekKey)"
    }

    private func cellMedKey(day: Int, row: Int, medId: UUID) -> String {
        "\(day)|\(row)|\(medId.uuidString)"
    }

    public func isTaken(profileId: UUID, day: Int, row: Int, medId: UUID) -> Bool {
        let bucket = weekBucketKey(profileId: profileId)
        return state.weekTaken[bucket]?[cellMedKey(day: day, row: row, medId: medId)] == true
    }

    public func isMedTakenToday(profileId: UUID, med: Med) -> Bool {
        isTaken(profileId: profileId, day: todayWeekday, row: med.row, medId: med.id)
    }

    public func takenTodayCount(for profile: FamilyProfile) -> Int {
        profile.meds.filter { isMedTakenToday(profileId: profile.id, med: $0) }.count
    }

    public func isWeekComplete(for profile: FamilyProfile) -> Bool {
        guard !profile.meds.isEmpty else { return false }
        for day in 0..<7 {
            for med in profile.meds {
                if !isTaken(profileId: profile.id, day: day, row: med.row, medId: med.id) {
                    return false
                }
            }
        }
        return true
    }

    public func selectProfile(_ id: UUID) {
        state.activeProfileId = id
        save()
        syncNotifications()
    }

    /// Returns true if this action newly completed the active profile's entire week.
    @discardableResult
    public func markDoseTaken(profileId: UUID, day: Int, row: Int, medId: UUID) -> Bool {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }),
              let mIdx = state.profiles[pIdx].meds.firstIndex(where: { $0.id == medId }) else {
            return false
        }
        let wasWeekComplete = isWeekComplete(for: state.profiles[pIdx])
        let bucket = weekBucketKey(profileId: profileId)
        let key = cellMedKey(day: day, row: row, medId: medId)
        if state.weekTaken[bucket]?[key] == true {
            return false
        }

        var dict = state.weekTaken[bucket] ?? [:]
        dict[key] = true
        state.weekTaken[bucket] = dict

        // Decrement bottle count
        if state.profiles[pIdx].meds[mIdx].bottleCount > 0 {
            state.profiles[pIdx].meds[mIdx].bottleCount -= 1
        }

        // Compute the calendar date for this weekday in the current week
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())
        let delta = day - todayWeekday
        let targetDate = cal.date(byAdding: .day, value: delta, to: todayStart) ?? Date()
        let dateKey = DateKey.string(from: targetDate)

        // Append real history log (avoid duplicate for same profile+med+dateKey)
        let med = state.profiles[pIdx].meds[mIdx]
        let alreadyLogged = state.logs.contains {
            $0.profileId == profileId && $0.medId == medId && $0.dateKey == dateKey
        }
        if !alreadyLogged {
            state.logs.append(DoseLogEntry(
                profileId: profileId,
                medId: med.id,
                medName: med.name,
                dose: med.dose,
                slot: med.slot,
                row: med.row,
                dateKey: dateKey,
                takenAt: Date()
            ))
        }

        if !skipNotifications && day == todayWeekday {
            NotificationService.shared.cancelNudges(profileId: profileId, medId: medId)
        }

        save()
        let nowComplete = isWeekComplete(for: state.profiles[pIdx])
        return !wasWeekComplete && nowComplete
    }

    public func markMedTakenToday(profileId: UUID, medId: UUID) {
        guard let prof = state.profiles.first(where: { $0.id == profileId }),
              let med = prof.meds.first(where: { $0.id == medId }) else { return }
        _ = markDoseTaken(profileId: profileId, day: todayWeekday, row: med.row, medId: med.id)
    }

    @discardableResult
    public func takeAllToday() -> Bool {
        let prof = activeProfile
        var justCompletedWeek = false
        for med in prof.meds {
            if markDoseTaken(profileId: prof.id, day: todayWeekday, row: med.row, medId: med.id) {
                justCompletedWeek = true
            }
        }
        return justCompletedWeek
    }

    public func refillWeekCase() {
        let bucket = weekBucketKey(profileId: activeProfile.id)
        state.weekTaken[bucket] = [:]
        save()
        syncNotifications()
    }

    // MARK: - Med CRUD

    public func addMed(_ med: Med, to profileId: UUID) {
        guard let idx = state.profiles.firstIndex(where: { $0.id == profileId }) else { return }
        state.profiles[idx].meds.append(med)
        save()
        syncNotifications()
    }

    public func updateMed(_ med: Med, in profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }),
              let mIdx = state.profiles[pIdx].meds.firstIndex(where: { $0.id == med.id }) else { return }
        state.profiles[pIdx].meds[mIdx] = med
        save()
        syncNotifications()
    }

    public func deleteMed(medId: UUID, from profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }) else { return }
        state.profiles[pIdx].meds.removeAll { $0.id == medId }
        if !skipNotifications {
            NotificationService.shared.cancelNudges(profileId: profileId, medId: medId)
        }
        save()
        syncNotifications()
    }

    public func clearExampleMeds(in profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }) else { return }
        state.profiles[pIdx].meds.removeAll { $0.isExample }
        save()
        syncNotifications()
    }

    public func cycleShape(medId: UUID, in profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }),
              let mIdx = state.profiles[pIdx].meds.firstIndex(where: { $0.id == medId }) else { return }
        state.profiles[pIdx].meds[mIdx].shape = state.profiles[pIdx].meds[mIdx].shape.next
        save()
    }

    public func cycleColor(medId: UUID, in profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }),
              let mIdx = state.profiles[pIdx].meds.firstIndex(where: { $0.id == medId }) else { return }
        state.profiles[pIdx].meds[mIdx].paletteIndex = (state.profiles[pIdx].meds[mIdx].paletteIndex + 1) % PillPalette.all.count
        save()
    }

    public func refillBottle(medId: UUID, in profileId: UUID) {
        guard let pIdx = state.profiles.firstIndex(where: { $0.id == profileId }),
              let mIdx = state.profiles[pIdx].meds.firstIndex(where: { $0.id == medId }) else { return }
        state.profiles[pIdx].meds[mIdx].bottleCount = state.profiles[pIdx].meds[mIdx].fullBottle
        save()
    }

    // MARK: - Profile CRUD

    public func addProfile(name: String, accentHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let prof = FamilyProfile(name: trimmed, accentHex: accentHex, meds: [])
        state.profiles.append(prof)
        state.activeProfileId = prof.id
        save()
        syncNotifications()
    }

    public func updateProfile(_ profile: FamilyProfile) {
        guard let idx = state.profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        state.profiles[idx] = profile
        save()
        syncNotifications()
    }

    public func deleteProfile(_ profileId: UUID) {
        guard state.profiles.count > 1 else { return }
        state.profiles.removeAll { $0.id == profileId }
        if state.activeProfileId == profileId {
            state.activeProfileId = state.profiles.first?.id
        }
        save()
        syncNotifications()
    }

    // MARK: - Shift & Toggles

    public func setShiftMode(_ mode: ShiftMode) {
        state.shiftMode = mode
        save()
        syncNotifications()
    }

    public func setSlotTime(_ time: SlotTime, mode: ShiftMode, slot: DoseSlot) {
        state.schedule.setTime(time, for: mode, slot: slot)
        save()
        syncNotifications()
    }

    public func toggleSound() {
        state.soundEnabled.toggle()
        save()
    }

    public func toggleMotion() {
        state.motionEnabled.toggle()
        save()
    }

    public func setRemindersEnabled(_ enabled: Bool) {
        state.remindersEnabled = enabled
        save()
        syncNotifications()
    }

    public func syncNotifications() {
        guard !skipNotifications else { return }
        let prof = activeProfile
        let takenIds = Set(prof.meds.filter { isMedTakenToday(profileId: prof.id, med: $0) }.map(\.id))
        NotificationService.shared.reschedule(
            profile: prof,
            shiftMode: state.shiftMode,
            schedule: state.schedule,
            enabled: state.remindersEnabled,
            takenTodayMedIds: takenIds
        )
    }

    // MARK: - Real History Queries

    public func logs(for profileId: UUID, dateKey: String) -> [DoseLogEntry] {
        state.logs
            .filter { $0.profileId == profileId && $0.dateKey == dateKey }
            .sorted { $0.takenAt < $1.takenAt }
    }

    public func dayProgress(for profile: FamilyProfile, dateKey: String) -> (taken: Int, total: Int) {
        let dayLogs = logs(for: profile.id, dateKey: dateKey)
        let uniqueMedIds = Set(dayLogs.map(\.medId))
        let total = max(profile.meds.count, uniqueMedIds.count)
        return (uniqueMedIds.count, total)
    }

    public func monthAdherence(for profile: FamilyProfile, monthDate: Date) -> Int {
        let cal = Calendar.current
        guard let range = cal.range(of: .day, in: .month, for: monthDate),
              let firstOfMonth = cal.date(from: cal.dateComponents([.year, .month], from: monthDate)) else {
            return 0
        }
        let today = cal.startOfDay(for: Date())
        var takenSum = 0
        var possibleSum = 0

        for dayNum in range {
            guard let d = cal.date(byAdding: .day, value: dayNum - 1, to: firstOfMonth) else { continue }
            if d > today { continue }
            let key = DateKey.string(from: d)
            let prog = dayProgress(for: profile, dateKey: key)
            // Only count days with logs or today so empty pre-install days don't skew adherence
            if prog.taken > 0 || cal.isDate(d, inSameDayAs: today) {
                takenSum += prog.taken
                possibleSum += prog.total
            }
        }
        guard possibleSum > 0 else { return 0 }
        return Int(round(Double(takenSum) / Double(possibleSum) * 100.0))
    }

    public func streaks(for profile: FamilyProfile) -> (current: Int, best: Int) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let profileLogs = state.logs.filter { $0.profileId == profile.id }
        let byDate = Dictionary(grouping: profileLogs, by: \.dateKey)
        let expected = max(1, profile.meds.count)

        let perfectKeys: Set<String> = Set(byDate.compactMap { key, entries in
            let uniqueCount = Set(entries.map(\.medId)).count
            return uniqueCount >= expected ? key : nil
        })

        // Current streak: count backwards from today (or yesterday if today isn't complete yet)
        var current = 0
        var cursor = today
        if !perfectKeys.contains(DateKey.string(from: cursor)) {
            if let yesterday = cal.date(byAdding: .day, value: -1, to: cursor),
               perfectKeys.contains(DateKey.string(from: yesterday)) {
                cursor = yesterday
            }
        }
        while perfectKeys.contains(DateKey.string(from: cursor)) {
            current += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }

        // Best streak across all logged perfect days
        let sortedDates = perfectKeys.compactMap { DateKey.date(from: $0) }.sorted()
        var best = 0
        var run = 0
        var prevDate: Date? = nil
        for d in sortedDates {
            if let p = prevDate, let nextExpected = cal.date(byAdding: .day, value: 1, to: p),
               cal.isDate(d, inSameDayAs: nextExpected) {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            prevDate = d
        }
        return (current, max(best, current))
    }

    // MARK: - Persistence

    public func save() {
        if let data = try? JSONEncoder.pillCaseEncoder.encode(state) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }
}

private extension JSONEncoder {
    static let pillCaseEncoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

private extension JSONDecoder {
    static let pillCaseDecoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
