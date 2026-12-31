import XCTest
@testable import PillCase

@MainActor
final class PillCaseTests: XCTestCase {
    private func makeTempStore() -> (PillCaseStore, URL) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("pillcase-test-\(UUID().uuidString).json")
        let store = PillCaseStore(storageURL: url, skipNotifications: true)
        return (store, url)
    }

    func testSeededProfilesAndExampleMeds() {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertEqual(store.state.profiles.count, 4)
        XCTAssertEqual(store.state.profiles.map(\.name), ["Dillan", "Lauren", "Finnley", "Leah"])
        XCTAssertEqual(store.activeProfile.name, "Dillan")
        XCTAssertEqual(store.activeProfile.meds.count, 4)
        XCTAssertTrue(store.activeProfile.meds.allSatisfy { $0.isExample })
        XCTAssertTrue(store.state.logs.isEmpty, "Real history starts empty without fake data")
    }

    func testShiftScheduleDefaultsAndEditing() {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertEqual(store.state.schedule.time(for: .work, slot: .wake).formatted, "2:00 PM")
        XCTAssertEqual(store.state.schedule.time(for: .work, slot: .pre).formatted, "9:00 PM")
        XCTAssertEqual(store.state.schedule.time(for: .work, slot: .mid).formatted, "2:00 AM")
        XCTAssertEqual(store.state.schedule.time(for: .work, slot: .sleep).formatted, "7:00 AM")

        XCTAssertEqual(store.state.schedule.time(for: .off, slot: .wake).formatted, "10:00 AM")
        XCTAssertEqual(store.state.schedule.time(for: .off, slot: .sleep).formatted, "11:00 PM")

        store.setSlotTime(SlotTime(hour: 21, minute: 30), mode: .work, slot: .pre)
        XCTAssertEqual(store.state.schedule.time(for: .work, slot: .pre).formatted, "9:30 PM")
    }

    func testTakingDoseLogsHistoryDecrementsBottleAndUpdatesStreaks() {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let prof = store.activeProfile
        let firstMed = prof.meds[0]
        let initialBottle = firstMed.bottleCount

        _ = store.markDoseTaken(profileId: prof.id, day: store.todayWeekday, row: firstMed.row, medId: firstMed.id)

        XCTAssertTrue(store.isMedTakenToday(profileId: prof.id, med: firstMed))
        XCTAssertEqual(store.activeProfile.meds[0].bottleCount, initialBottle - 1)
        XCTAssertEqual(store.state.logs.count, 1)

        _ = store.takeAllToday()
        XCTAssertEqual(store.takenTodayCount(for: store.activeProfile), prof.meds.count)
        XCTAssertEqual(store.monthAdherence(for: store.activeProfile, monthDate: Date()), 100)

        let streaks = store.streaks(for: store.activeProfile)
        XCTAssertEqual(streaks.current, 1)
        XCTAssertEqual(streaks.best, 1)
    }

    func testMedAndProfileCRUDAndPersistenceRoundTrip() {
        let (store, url) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: url) }

        let profId = store.activeProfile.id
        store.clearExampleMeds(in: profId)
        XCTAssertTrue(store.activeProfile.meds.isEmpty)

        let custom = Med(name: "Melatonin", dose: "3 mg", slot: .sleep, row: 1, shape: .round, paletteIndex: 3, bottleCount: 60, fullBottle: 60, isExample: false)
        store.addMed(custom, to: profId)
        XCTAssertEqual(store.activeProfile.meds.count, 1)

        store.addProfile(name: "Guest", accentHex: "#FFD859")
        XCTAssertEqual(store.state.profiles.count, 5)
        let guestId = store.activeProfile.id

        // Reload from disk
        let reloaded = PillCaseStore(storageURL: url, skipNotifications: true)
        XCTAssertEqual(reloaded.state.profiles.count, 5)
        XCTAssertEqual(reloaded.activeProfile.id, guestId)
        XCTAssertEqual(reloaded.state.profiles[0].meds.first?.name, "Melatonin")

        reloaded.deleteProfile(guestId)
        XCTAssertEqual(reloaded.state.profiles.count, 4)
    }

    func testPhysicsEngineStepAndTap() {
        let engine = PillPhysicsEngine()
        let med = Med(name: "Test", dose: "1", slot: .wake, row: 0, shape: .capsule, paletteIndex: 0)
        engine.updateLayout(width: 390, meds: [med], isTaken: { _, _, _ in false }, resetPills: true)
        XCTAssertEqual(engine.cells.count, 14)
        XCTAssertEqual(engine.cells[0].pills.count, 1)

        var jx = 120.0
        var jy = -80.0
        engine.triggerShake()
        for _ in 0..<20 {
            engine.step(dt: 1.0 / 60.0, gx: 0.2, gy: 1.0, joltX: &jx, joltY: &jy)
        }
        let p = engine.cells[0].pills[0]
        XCTAssertGreaterThanOrEqual(p.x, 0)
        XCTAssertLessThanOrEqual(p.x, engine.cells[0].w)
        XCTAssertGreaterThanOrEqual(p.y, 0)
        XCTAssertLessThanOrEqual(p.y, engine.cells[0].h)
    }
}
