
import re, pathlib
p = pathlib.Path("/workspace/pill-case/PillCase/Engine/PillPhysicsEngine.swift")
s = p.read_text()

s = s.replace("""public final class PillPhysicsEngine {""", """/// Which compartment rows the case shows. Compact screens show one row (AM or PM) at a time.
public enum CaseRowMode: Equatable {
    case both
    case single(Int)

    public func shows(row: Int) -> Bool {
        switch self {
        case .both: return true
        case .single(let r): return r == row
        }
    }
}

public final class PillPhysicsEngine {""", 1)

s = s.replace("""    public var rowY: [Double] = [48, 152]
""", """    public var rowY: [Double] = [48, 152]
    public var rowMode: CaseRowMode = .both
    /// Largest height the case may occupy (0 = unconstrained). Used on short screens.
    public var maxHeight: Double = 0
    private var laidOut = false
""", 1)

start = s.index("    public func updateLayout(")
end = s.index("    public func triggerShake()")
new_fn = r'''    public func updateLayout(width newW: Double, meds: [Med], isTaken: (Int, Int, UUID) -> Bool, resetPills: Bool, rowMode newMode: CaseRowMode? = nil, maxHeight newMax: Double? = nil) {
        if let m = newMode { rowMode = m }
        if let mh = newMax { maxHeight = mh }
        let W = max(240, newW)
        let narrow = W < 440
        let spacious = W >= 560
        let single: Bool = { if case .single = rowMode { return true } else { return false } }()
        let margin: Double = narrow ? 6 : (spacious ? 16 : 14)
        let pad: Double = narrow ? 6 : (spacious ? 12 : 10)
        let gap: Double = narrow ? 4 : (spacious ? 9 : 7)
        let inset: Double = narrow ? 2 : (spacious ? 5 : 4)
        let cw = (W - margin * 2 - pad * 2 - gap * 6) / 7.0
        var ch: Double
        if single {
            ch = round(clamp(cw * 1.9, 84, 170))
        } else if spacious {
            ch = round(clamp(cw * 1.22, 70, 150))
        } else {
            ch = round(clamp(cw * (narrow ? 1.38 : 1.18), 58, 118))
        }
        var headH = round(clamp(ch * (single ? 0.30 : 0.35), 20, spacious || single ? 48 : 42))
        let labelH: Double = narrow && !single ? 15 : 18
        let bottomPad: Double = 18

        func totalHeight(_ ch: Double, _ headH: Double) -> Double {
            let cy = headH + 8
            if single { return ceil(cy + pad + labelH + ch + pad + bottomPad) }
            let rowGap = headH + labelH + 6
            return ceil(cy + pad + labelH + ch + rowGap + ch + pad + bottomPad)
        }
        // Short screens: shrink the compartments vertically so the case fits the height budget.
        if maxHeight > 0 {
            var guardCount = 0
            while totalHeight(ch, headH) > maxHeight && ch > 56 && guardCount < 200 {
                ch -= 1
                headH = round(clamp(ch * (single ? 0.30 : 0.35), 18, 48))
                guardCount += 1
            }
        }
        let rowGap = headH + labelH + 6
        let cx = margin
        let cy = headH + 8
        let r0y = cy + pad + labelH
        let r1y: Double
        let cH: Double
        if single {
            r1y = r0y
            cH = (r0y + ch + pad) - cy
        } else {
            r1y = r0y + ch + rowGap
            cH = (r1y + ch + pad) - cy
        }

        let modeChanged = laidOut && false
        _ = modeChanged
        self.width = W
        self.height = ceil(cy + cH + bottomPad)
        self.caseX = cx
        self.caseY = cy
        self.caseW = W - margin * 2
        self.caseH = cH
        self.head = headH
        self.rowY = [r0y, r1y]
        laidOut = true

        let medMap = Dictionary(meds.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        for i in 0..<14 {
            let row = i < 7 ? 0 : 1
            let day = i % 7
            let x = cx + pad + Double(day) * (cw + gap)
            let y = row == 0 ? r0y : r1y
            let ow = cells[i].w
            let oh = cells[i].h
            cells[i].x = x + inset
            cells[i].y = y + inset
            cells[i].w = max(16, cw - inset * 2)
            cells[i].h = max(24, ch - inset * 2)

            if resetPills {
                cells[i].pills = []
                var si = 0
                for m in meds where m.row == row {
                    if !isTaken(day, row, m.id) {
                        cells[i].pills.append(makePill(med: m, in: cells[i], slotIdx: si, drop: true))
                        si += 1
                    }
                }
            } else {
                // Reconcile pills with current meds + taken state, preserving relative positions and lid state.
                var existingByMed: [UUID: PillBody] = [:]
                for p in cells[i].pills { existingByMed[p.medId] = p }
                var nextPills: [PillBody] = []
                var si = 0
                for m in meds where m.row == row {
                    if isTaken(day, row, m.id) { continue }
                    if let old = existingByMed[m.id], let currentMed = medMap[m.id] {
                        var updated = makePill(med: currentMed, in: cells[i], slotIdx: si, drop: false)
                        if ow > 0 && oh > 0 {
                            updated.x = (old.x / ow) * cells[i].w
                            updated.y = (old.y / oh) * cells[i].h
                        }
                        updated.angle = old.angle
                        updated.vx = old.vx
                        updated.vy = old.vy
                        updated.va = old.va
                        nextPills.append(updated)
                    } else {
                        nextPills.append(makePill(med: m, in: cells[i], slotIdx: si, drop: false))
                    }
                    si += 1
                }
                cells[i].pills = nextPills
            }
            containPills(cellIdx: i)
        }
        // Effects use absolute coordinates; drop them on re-layout so nothing floats outside the case.
        if ow_changed_placeholder { }
    }

    /// Keep every pill fully inside its compartment walls (accounts for elongated shapes and rotation).
    public func containPills(cellIdx i: Int) {
        guard i < cells.count else { return }
        let w = cells[i].w
        let h = cells[i].h
        for k in 0..<cells[i].pills.count {
            var p = cells[i].pills[k]
            let ex = abs(cos(p.angle)) * p.h + p.r
            let ey = abs(sin(p.angle)) * p.h + p.r
            let mx = min(ex, w / 2)
            let my = min(ey, h / 2)
            if !p.x.isFinite { p.x = w / 2 }
            if !p.y.isFinite { p.y = h / 2 }
            p.x = clamp(p.x, mx, max(mx, w - mx))
            p.y = clamp(p.y, my, max(my, h - my))
            cells[i].pills[k] = p
        }
    }

    public func isCellVisible(_ cell: CompartmentCell) -> Bool {
        rowMode.shows(row: cell.row)
    }

    /// Open a lid instantly (no animation), used for screenshots and previews.
    public func openLidInstantly(day: Int, row: Int) {
        let idx = row * 7 + day
        guard idx >= 0 && idx < cells.count else { return }
        cells[idx].open = true
        cells[idx].lid = 1
        cells[idx].lidV = 0
        cells[idx].snapped = true
    }

'''
s = s[:start] + new_fn + s[end:]
s = s.replace("        if ow_changed_placeholder { }\n", "")

# hit testing: skip hidden rows
s = s.replace("""        for i in 0..<cells.count {
            guard cells[i].open && cells[i].lid > 0.45 else { continue }""", """        for i in 0..<cells.count {
            guard isCellVisible(cells[i]) else { continue }
            guard cells[i].open && cells[i].lid > 0.45 else { continue }""")
s = s.replace("""        for i in 0..<cells.count where cells[i].open {
            let L = lidGeometry(for: cells[i])
            let top""", """        for i in 0..<cells.count where cells[i].open && isCellVisible(cells[i]) {
            let L = lidGeometry(for: cells[i])
            let top""")
s = s.replace("""        for i in 0..<cells.count where !cells[i].open {""", """        for i in 0..<cells.count where !cells[i].open && isCellVisible(cells[i]) {""")
p.write_text(s)
print("patched engine")
