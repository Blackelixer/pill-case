import XCTest
import SwiftUI
import UIKit
@testable import PillCase

@MainActor
final class LayoutSnapshotTests: XCTestCase {
    private func render(width: CGFloat, height: CGFloat, name: String, compactRow: Int = 0) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pillcase-snap-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = PillCaseStore(storageURL: url, skipNotifications: true)

        let view = ContentView(store: store, snapshotMode: false, snapshotOpenLids: true, initialCompactRow: compactRow)
        let host = UIHostingController(rootView: view)
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        let window = UIWindow(frame: frame)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = frame
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        host.view.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(bounds: frame, format: format).image { _ in
            host.view.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let out = URL(fileURLWithPath: dir).appendingPathComponent(name)
        try XCTUnwrap(image.pngData()).write(to: out)
        window.isHidden = true
    }

    func testDuoFront382x580() throws {
        try render(width: 382, height: 580, name: "duo-front-382x580.png")
    }

    func testDuoFrontPM() throws {
        try render(width: 382, height: 580, name: "duo-front-382x580-pm.png", compactRow: 1)
    }

    func testDuoInner669x867() throws {
        try render(width: 669, height: 867, name: "duo-inner-669x867.png")
    }

    func testMedium430x932() throws {
        try render(width: 430, height: 932, name: "medium-430x932.png")
    }

    func testLandscapeWide() throws {
        try render(width: 867, height: 669, name: "duo-inner-landscape-867x669.png")
    }

    func testLayoutClassification() {
        XCTAssertEqual(PillLayoutKind.classify(width: 382, height: 580), .compact)
        XCTAssertEqual(PillLayoutKind.classify(width: 393, height: 852), .compact)
        XCTAssertEqual(PillLayoutKind.classify(width: 430, height: 932), .medium)
        XCTAssertEqual(PillLayoutKind.classify(width: 669, height: 867), .regular)
        XCTAssertEqual(PillLayoutKind.classify(width: 867, height: 669), .regular)
        XCTAssertEqual(PillLayoutKind.classify(width: 430, height: 500), .compact)
    }

    func testResizeKeepsPillsInsideAndPreservesLids() {
        let engine = PillPhysicsEngine()
        let meds = [
            Med(name: "A", slot: .wake, row: 0, shape: .capsule),
            Med(name: "B", slot: .mid, row: 0, shape: .softgel),
            Med(name: "C", slot: .pre, row: 1, shape: .round),
        ]
        engine.updateLayout(width: 390, meds: meds, isTaken: { _, _, _ in false }, resetPills: true)
        engine.openLid(day: 2, row: 1)
        var jx = 400.0, jy = -300.0
        engine.triggerShake()
        for _ in 0..<40 { engine.step(dt: 1.0 / 60.0, gx: 0.6, gy: 0.8, joltX: &jx, joltY: &jy) }

        let sizes: [(Double, CaseRowMode)] = [(362, .single(0)), (362, .single(1)), (640, .both), (300, .both), (390, .both)]
        for (w, mode) in sizes {
            engine.updateLayout(width: w, meds: meds, isTaken: { _, _, _ in false }, resetPills: false, rowMode: mode)
            XCTAssertTrue(engine.cells[7 + 2].open, "lid state should survive reflow")
            for c in engine.cells {
                for p in c.pills {
                    let ex = abs(cos(p.angle)) * p.h + p.r
                    let ey = abs(sin(p.angle)) * p.h + p.r
                    XCTAssertGreaterThanOrEqual(p.x, min(ex, c.w / 2) - 0.01)
                    XCTAssertLessThanOrEqual(p.x, c.w - min(ex, c.w / 2) + 0.01)
                    XCTAssertGreaterThanOrEqual(p.y, min(ey, c.h / 2) - 0.01)
                    XCTAssertLessThanOrEqual(p.y, c.h - min(ey, c.h / 2) + 0.01)
                }
            }
        }
    }

    func testCompactSingleRowTapTargets() {
        let engine = PillPhysicsEngine()
        engine.updateLayout(width: 366, meds: [], isTaken: { _, _, _ in false }, resetPills: false, rowMode: .single(0))
        let lid = engine.lidGeometry(for: engine.cells[0])
        XCTAssertGreaterThanOrEqual(lid.lw, 40)
        XCTAssertGreaterThanOrEqual(lid.lh, 40)
    }
}
