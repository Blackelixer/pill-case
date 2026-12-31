import Foundation
import SwiftUI

public enum PillShape: String, Codable, CaseIterable, Identifiable {
    case round, capsule, oval, softgel
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .round: return "Round"
        case .capsule: return "Capsule"
        case .oval: return "Oval"
        case .softgel: return "Softgel"
        }
    }

    public var next: PillShape {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .round }
        return all[(idx + 1) % all.count]
    }
}

public enum DoseSlot: String, Codable, CaseIterable, Identifiable {
    case wake, pre, mid, sleep
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .wake: return "After waking"
        case .pre: return "Before shift"
        case .mid: return "Mid-shift"
        case .sleep: return "Before sleep"
        }
    }
}

public enum ShiftMode: String, Codable, CaseIterable, Identifiable {
    case work, off
    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .work: return "Work night"
        case .off: return "Night off"
        }
    }
}

public struct SlotTime: Codable, Equatable, Hashable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = max(0, min(23, hour))
        self.minute = max(0, min(59, minute))
    }

    public var formatted: String {
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        let ampm = hour < 12 ? "AM" : "PM"
        return String(format: "%d:%02d %@", h12, minute, ampm)
    }

    public var asDateToday: Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return Calendar.current.date(from: comps) ?? Date()
    }

    public static func from(date: Date) -> SlotTime {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        return SlotTime(hour: comps.hour ?? 8, minute: comps.minute ?? 0)
    }
}

public struct ShiftSchedule: Codable, Equatable {
    public var work: [String: SlotTime]
    public var off: [String: SlotTime]

    public static let defaultSchedule = ShiftSchedule(
        work: [
            DoseSlot.wake.rawValue: SlotTime(hour: 14, minute: 0),
            DoseSlot.pre.rawValue: SlotTime(hour: 21, minute: 0),
            DoseSlot.mid.rawValue: SlotTime(hour: 2, minute: 0),
            DoseSlot.sleep.rawValue: SlotTime(hour: 7, minute: 0),
        ],
        off: [
            DoseSlot.wake.rawValue: SlotTime(hour: 10, minute: 0),
            DoseSlot.pre.rawValue: SlotTime(hour: 17, minute: 0),
            DoseSlot.mid.rawValue: SlotTime(hour: 20, minute: 0),
            DoseSlot.sleep.rawValue: SlotTime(hour: 23, minute: 0),
        ]
    )

    public func time(for mode: ShiftMode, slot: DoseSlot) -> SlotTime {
        let dict = mode == .work ? work : off
        if let t = dict[slot.rawValue] { return t }
        let fallback = mode == .work ? Self.defaultSchedule.work : Self.defaultSchedule.off
        return fallback[slot.rawValue] ?? SlotTime(hour: 8, minute: 0)
    }

    public mutating func setTime(_ time: SlotTime, for mode: ShiftMode, slot: DoseSlot) {
        if mode == .work {
            work[slot.rawValue] = time
        } else {
            off[slot.rawValue] = time
        }
    }
}

public struct PillPalette: Identifiable, Equatable {
    public let id: String
    public let label: String
    public let hexA: String
    public let hexB: String

    public var colorA: Color { Color(hex: hexA) }
    public var colorB: Color { Color(hex: hexB) }

    public static let all: [PillPalette] = [
        PillPalette(id: "gold", label: "Gold", hexA: "#FFD859", hexB: "#E89B16"),
        PillPalette(id: "amber", label: "Amber", hexA: "#FF9F2E", hexB: "#D6650B"),
        PillPalette(id: "rose", label: "Rose", hexA: "#FF5C8A", hexB: "#F4F1FF"),
        PillPalette(id: "periwinkle", label: "Blue", hexA: "#8E9BFF", hexB: "#5865DE"),
        PillPalette(id: "mint", label: "Mint", hexA: "#4CE0A8", hexB: "#EEFFF8"),
        PillPalette(id: "coral", label: "Coral", hexA: "#FF7A6B", hexB: "#D14338"),
        PillPalette(id: "sky", label: "Sky", hexA: "#6AD6FF", hexB: "#2C8FD6"),
        PillPalette(id: "berry", label: "Berry", hexA: "#E57BFF", hexB: "#9B42D1"),
    ]

    public static func palette(at index: Int) -> PillPalette {
        all[abs(index) % all.count]
    }
}

public struct Med: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var dose: String
    public var slot: DoseSlot
    public var row: Int // 0 = AM, 1 = PM
    public var shape: PillShape
    public var paletteIndex: Int
    public var bottleCount: Int
    public var fullBottle: Int
    public var isExample: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        dose: String = "",
        slot: DoseSlot = .wake,
        row: Int = 0,
        shape: PillShape = .round,
        paletteIndex: Int = 0,
        bottleCount: Int = 30,
        fullBottle: Int = 30,
        isExample: Bool = false
    ) {
        self.id = id
        self.name = name
        self.dose = dose
        self.slot = slot
        self.row = row == 0 ? 0 : 1
        self.shape = shape
        self.paletteIndex = paletteIndex
        self.bottleCount = max(0, bottleCount)
        self.fullBottle = max(1, fullBottle)
        self.isExample = isExample
    }

    public var palette: PillPalette {
        PillPalette.palette(at: paletteIndex)
    }

    public var isLowBottle: Bool {
        bottleCount <= 7
    }

    public var rowLabel: String {
        row == 0 ? "AM" : "PM"
    }
}

public struct FamilyProfile: Identifiable, Codable, Equatable {
    public var id: UUID
    public var name: String
    public var accentHex: String
    public var meds: [Med]

    public init(id: UUID = UUID(), name: String, accentHex: String, meds: [Med]) {
        self.id = id
        self.name = name
        self.accentHex = accentHex
        self.meds = meds
    }

    public var accentColor: Color {
        Color(hex: accentHex)
    }

    public static let presetAccents: [(name: String, hex: String)] = [
        ("Ice", "#74DBFA"),
        ("Lavender", "#C79BFF"),
        ("Mint", "#5BE8AE"),
        ("Blush", "#FF9BB8"),
        ("Gold", "#FFD859"),
        ("Coral", "#FF8B7B"),
    ]
}

public struct DoseLogEntry: Identifiable, Codable, Equatable {
    public var id: UUID
    public var profileId: UUID
    public var medId: UUID
    public var medName: String
    public var dose: String
    public var slot: DoseSlot
    public var row: Int
    public var dateKey: String // yyyy-MM-dd
    public var takenAt: Date

    public init(
        id: UUID = UUID(),
        profileId: UUID,
        medId: UUID,
        medName: String,
        dose: String,
        slot: DoseSlot,
        row: Int,
        dateKey: String,
        takenAt: Date = Date()
    ) {
        self.id = id
        self.profileId = profileId
        self.medId = medId
        self.medName = medName
        self.dose = dose
        self.slot = slot
        self.row = row
        self.dateKey = dateKey
        self.takenAt = takenAt
    }
}

public struct AppPersistedState: Codable, Equatable {
    public var profiles: [FamilyProfile]
    public var activeProfileId: UUID?
    public var shiftMode: ShiftMode
    public var schedule: ShiftSchedule
    public var soundEnabled: Bool
    public var motionEnabled: Bool
    public var remindersEnabled: Bool
    public var logs: [DoseLogEntry]
    /// Keyed by "\(profileId.uuidString)|\(weekStartKey)" -> ["\(day)|\(row)|\(medId.uuidString)": true]
    public var weekTaken: [String: [String: Bool]]

    public static func seededDefault() -> AppPersistedState {
        let dillan = FamilyProfile(
            name: "Dillan",
            accentHex: "#74DBFA",
            meds: [
                Med(name: "Vitamin D", dose: "1000 IU", slot: .sleep, row: 0, shape: .softgel, paletteIndex: 0, bottleCount: 24, fullBottle: 30, isExample: true),
                Med(name: "Fish oil", dose: "1200 mg", slot: .mid, row: 0, shape: .softgel, paletteIndex: 1, bottleCount: 5, fullBottle: 30, isExample: true),
                Med(name: "Multivitamin", dose: "1 cap", slot: .wake, row: 1, shape: .capsule, paletteIndex: 2, bottleCount: 18, fullBottle: 30, isExample: true),
                Med(name: "Magnesium", dose: "400 mg", slot: .pre, row: 1, shape: .round, paletteIndex: 3, bottleCount: 12, fullBottle: 30, isExample: true),
            ]
        )
        let lauren = FamilyProfile(
            name: "Lauren",
            accentHex: "#C79BFF",
            meds: [
                Med(name: "Iron + Vitamin C", dose: "65 mg", slot: .wake, row: 0, shape: .round, paletteIndex: 5, bottleCount: 6, fullBottle: 30, isExample: true),
                Med(name: "B-Complex", dose: "1 tab", slot: .wake, row: 0, shape: .oval, paletteIndex: 0, bottleCount: 26, fullBottle: 30, isExample: true),
                Med(name: "Omega-3", dose: "1000 mg", slot: .sleep, row: 1, shape: .softgel, paletteIndex: 1, bottleCount: 21, fullBottle: 30, isExample: true),
                Med(name: "Probiotic", dose: "1 cap", slot: .sleep, row: 1, shape: .capsule, paletteIndex: 4, bottleCount: 15, fullBottle: 30, isExample: true),
            ]
        )
        let finnley = FamilyProfile(
            name: "Finnley",
            accentHex: "#5BE8AE",
            meds: [
                Med(name: "Kids multivitamin", dose: "1 chew", slot: .wake, row: 0, shape: .round, paletteIndex: 1, bottleCount: 19, fullBottle: 30, isExample: true),
                Med(name: "Vitamin D drops", dose: "400 IU", slot: .sleep, row: 1, shape: .softgel, paletteIndex: 0, bottleCount: 4, fullBottle: 30, isExample: true),
            ]
        )
        let leah = FamilyProfile(
            name: "Leah",
            accentHex: "#FF9BB8",
            meds: [
                Med(name: "Kids multivitamin", dose: "1 chew", slot: .wake, row: 0, shape: .oval, paletteIndex: 7, bottleCount: 22, fullBottle: 30, isExample: true),
                Med(name: "Kids calcium chew", dose: "250 mg", slot: .sleep, row: 1, shape: .round, paletteIndex: 6, bottleCount: 14, fullBottle: 30, isExample: true),
            ]
        )
        return AppPersistedState(
            profiles: [dillan, lauren, finnley, leah],
            activeProfileId: dillan.id,
            shiftMode: .work,
            schedule: .defaultSchedule,
            soundEnabled: true,
            motionEnabled: true,
            remindersEnabled: false,
            logs: [],
            weekTaken: [:]
        )
    }
}

public enum DateKey {
    private static let formatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar.current
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone.current
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    public static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    public static func date(from key: String) -> Date? {
        formatter.date(from: key)
    }

    /// 0 = Sunday ... 6 = Saturday
    public static func weekdayIndex(for date: Date = Date()) -> Int {
        let wd = Calendar.current.component(.weekday, from: date)
        return (wd - 1 + 7) % 7
    }

    /// Sunday date key for the week containing date
    public static func weekStartKey(for date: Date = Date()) -> String {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: date)
        let offset = weekdayIndex(for: startOfDay)
        let sunday = cal.date(byAdding: .day, value: -offset, to: startOfDay) ?? startOfDay
        return string(from: sunday)
    }
}

public extension Color {
    init(hex: String) {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: clean).scanHexInt64(&int)
        let r, g, b: Double
        if clean.count == 6 {
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        } else {
            r = 0.45; g = 0.86; b = 0.98
        }
        self.init(red: r, green: g, blue: b)
    }
}
