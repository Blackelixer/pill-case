import Foundation
import CoreGraphics

public struct PillBody: Identifiable {
    public let id: UUID
    public var medId: UUID
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    public var angle: Double
    public var va: Double
    public var r: Double
    public var h: Double
    public var invMass: Double
    public var invInertia: Double
}

public struct PopEffect {
    public var medId: UUID
    public var x: Double
    public var y: Double
    public var angle: Double
    public var r: Double
    public var h: Double
    public var t: Double
}

public struct SparkParticle {
    public var x: Double
    public var y: Double
    public var vx: Double
    public var vy: Double
    public var size: Double
    public var colorHex: String
    public var t: Double
    public var life: Double
    public var isStar: Bool
}

public struct CompartmentCell {
    public let day: Int
    public let row: Int
    public var x: Double = 0
    public var y: Double = 0
    public var w: Double = 40
    public var h: Double = 56
    public var open: Bool = false
    public var lid: Double = 0
    public var lidV: Double = 0
    public var snapped: Bool = true
    public var pills: [PillBody] = []
}

public struct LidGeometry {
    public let x: Double
    public let y: Double
    public let lw: Double
    public let lh: Double
    public let free: Double
    public let spread: Double
}

/// Which compartment rows the case shows. Compact screens show one row (AM or PM) at a time.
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

public final class PillPhysicsEngine {
    public var width: Double = 360
    public var height: Double = 260
    public var caseX: Double = 6
    public var caseY: Double = 28
    public var caseW: Double = 348
    public var caseH: Double = 210
    public var head: Double = 24
    public var rowY: [Double] = [48, 152]
    public var rowMode: CaseRowMode = .both
    /// Largest height the case may occupy (0 = unconstrained). Used on short screens.
    public var maxHeight: Double = 0
    private var laidOut = false

    public var cells: [CompartmentCell] = []
    public var pops: [PopEffect] = []
    public var sparks: [SparkParticle] = []

    // Case drag/shake spring transform
    public var ox: Double = 0
    public var oy: Double = 0
    public var ovx: Double = 0
    public var ovy: Double = 0
    public var rot: Double = 0
    public var rotV: Double = 0
    public var tx: Double = 0
    public var ty: Double = 0
    public var trot: Double = 0

    public var shakeTimer: Double = 0
    public var shakeTick: Double = 0
    public var time: Double = 0

    public var onLidSnap: ((Bool) -> Void)?
    public var onRattle: ((Double) -> Void)?

    public init() {
        for i in 0..<14 {
            cells.append(CompartmentCell(day: i % 7, row: i < 7 ? 0 : 1))
        }
        updateLayout(width: 360, meds: [], isTaken: { _, _, _ in false }, resetPills: false)
    }

    public var anyOpen: Bool {
        cells.contains { $0.open }
    }

    public static func shapeDims(_ shape: PillShape) -> (r: Double, h: Double) {
        switch shape {
        case .round: return (0.145, 0)
        case .oval: return (0.11, 0.065)
        case .softgel: return (0.115, 0.085)
        case .capsule: return (0.11, 0.125)
        }
    }

    public func makePill(med: Med, in cell: CompartmentCell, slotIdx: Int, drop: Bool) -> PillBody {
        let dims = Self.shapeDims(med.shape)
        let s = min(cell.w, cell.h * 0.88)
        let r = max(3.5, dims.r * s)
        let h = dims.h * s
        let mass = r * r * .pi + 4.0 * h * r
        let len = 2.0 * (h + r)
        let inertia = max(1.0, (mass * (len * len + 4.0 * r * r)) / 12.0)
        let pad = min(r + h + 1, cell.w * 0.42)
        let cx = cell.w * (slotIdx % 2 == 0 ? 0.34 : 0.66)
        let px = clamp(cx + Double.random(in: -2...2), pad, max(pad, cell.w - pad))
        let py: Double
        if drop {
            py = clamp(r + 2 + Double(slotIdx) * (r * 1.4), r + 1, max(r + 1, cell.h - r - 1))
        } else {
            py = clamp(cell.h * (slotIdx % 2 == 0 ? 0.68 : 0.42), r + 1, max(r + 1, cell.h - r - 1))
        }
        return PillBody(
            id: UUID(),
            medId: med.id,
            x: px, y: py,
            vx: Double.random(in: -18...18), vy: 0,
            angle: Double.random(in: 0...Double.pi),
            va: Double.random(in: -2...2),
            r: r, h: h,
            invMass: 1.0 / mass,
            invInertia: 1.0 / inertia
        )
    }

    public func updateLayout(width newW: Double, meds: [Med], isTaken: (Int, Int, UUID) -> Bool, resetPills: Bool, rowMode newMode: CaseRowMode? = nil, maxHeight newMax: Double? = nil) {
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

    public func triggerShake() {
        shakeTimer = 0.75
        shakeTick = 0
    }

    public func openLid(day: Int, row: Int) {
        let idx = row * 7 + day
        guard idx >= 0 && idx < cells.count else { return }
        if !cells[idx].open {
            cells[idx].open = true
            cells[idx].snapped = true
        }
    }

    public func spawnPop(for pill: PillBody, in cell: CompartmentCell) {
        pops.append(PopEffect(
            medId: pill.medId,
            x: cell.x + pill.x,
            y: cell.y + pill.y,
            angle: pill.angle,
            r: pill.r,
            h: pill.h,
            t: 0
        ))
    }

    public func spawnSparkles() {
        let colors = ["#74DBFA", "#FFD859", "#FF8FB8", "#5BE8AE", "#C79BFF", "#FFFFFF"]
        for i in 0..<48 {
            let ang = Double.random(in: -Double.pi...0)
            let spd = Double.random(in: 110...320)
            sparks.append(SparkParticle(
                x: caseX + Double.random(in: (caseW * 0.12)...(caseW * 0.88)),
                y: caseY + Double.random(in: (caseH * 0.2)...(caseH * 0.8)),
                vx: cos(ang) * spd + Double.random(in: -60...60),
                vy: sin(ang) * spd - Double.random(in: 40...120),
                size: Double.random(in: 3...6.5),
                colorHex: colors[i % colors.count],
                t: 0,
                life: Double.random(in: 0.9...1.55),
                isStar: i % 3 == 0
            ))
        }
    }

    public func lidGeometry(for cell: CompartmentCell) -> LidGeometry {
        let pad: Double = width < 440 ? 2 : 4
        let x = cell.x - pad
        let y = cell.y - pad
        let lw = cell.w + pad * 2
        let lh = cell.h + pad * 2
        let th = cell.lid * 2.15
        let cs = cos(th)
        let free = cs >= 0 ? lh * cs : -head * (cs / cos(2.15))
        let spread = sin(clamp(th, 0, .pi)) * lw * 0.1
        return LidGeometry(x: x, y: y, lw: lw, lh: lh, free: free, spread: spread)
    }

    public enum TapOutcome {
        case none
        case toggledLid(open: Bool)
        case tookPill(day: Int, row: Int, medId: UUID)
    }

    public func handleTap(at pt: CGPoint) -> TapOutcome {
        // Transform point into case-local coordinates
        let mx = Double(pt.x) - ox
        let my = Double(pt.y) - oy

        // 1. Check pills inside open compartments first
        for i in 0..<cells.count {
            guard isCellVisible(cells[i]) else { continue }
            guard cells[i].open && cells[i].lid > 0.45 else { continue }
            let c = cells[i]
            let lx = mx - c.x
            let ly = my - c.y
            if lx >= -6 && lx <= c.w + 6 && ly >= -6 && ly <= c.h + 6 {
                // Find closest pill within generous touch radius
                var bestIdx: Int? = nil
                var bestDist = Double.greatestFiniteMagnitude
                for (pi, p) in c.pills.enumerated() {
                    let dx = lx - p.x
                    let dy = ly - p.y
                    let dist = hypot(dx, dy)
                    let hitR = max(18.0, p.r + p.h + 8.0)
                    if dist <= hitR && dist < bestDist {
                        bestDist = dist
                        bestIdx = pi
                    }
                }
                if let pi = bestIdx {
                    let pill = cells[i].pills.remove(at: pi)
                    spawnPop(for: pill, in: cells[i])
                    return .tookPill(day: cells[i].day, row: cells[i].row, medId: pill.medId)
                }
                // Tapped empty open well -> close lid
                cells[i].open = false
                cells[i].snapped = false
                return .toggledLid(open: false)
            }
        }

        // 2. Check open lids (swung upward above the cell)
        for i in 0..<cells.count where cells[i].open && isCellVisible(cells[i]) {
            let L = lidGeometry(for: cells[i])
            let top = min(L.y, L.y + L.free) - 6
            let bottom = max(L.y, L.y + L.free) + 6
            if mx >= L.x - 4 && mx <= L.x + L.lw + 4 && my >= top && my <= bottom {
                cells[i].open = false
                cells[i].snapped = false
                return .toggledLid(open: false)
            }
        }

        // 3. Check closed lids -> open
        for i in 0..<cells.count where !cells[i].open && isCellVisible(cells[i]) {
            let L = lidGeometry(for: cells[i])
            if mx >= L.x - 2 && mx <= L.x + L.lw + 2 && my >= L.y - 2 && my <= L.y + L.lh + 2 {
                cells[i].open = true
                cells[i].snapped = false
                return .toggledLid(open: true)
            }
        }

        return .none
    }

    public func step(dt rawDt: Double, gx: Double, gy: Double, joltX: inout Double, joltY: inout Double) {
        let dt = min(max(rawDt, 1.0 / 240.0), 1.0 / 24.0)
        time += dt

        // Shake button animation
        if shakeTimer > 0 {
            shakeTimer = max(0, shakeTimer - dt)
            shakeTick += dt * 36.0
            let amp = shakeTimer / 0.75
            tx = sin(shakeTick) * 14.0 * amp
            ty = cos(shakeTick * 1.3) * 6.0 * amp
            trot = sin(shakeTick) * 0.045 * amp
            if shakeTimer == 0 {
                tx = 0; ty = 0; trot = 0
            }
        }

        // Case spring
        let prevOvx = ovx
        let prevOvy = ovy
        ovx += ((tx - ox) * 240.0 - ovx * 16.0) * dt
        ovy += ((ty - oy) * 240.0 - ovy * 16.0) * dt
        ox += ovx * dt
        oy += ovy * dt

        rotV += ((trot - rot) * 220.0 - rotV * 15.0) * dt
        rot += rotV * dt

        let axCase = clamp((ovx - prevOvx) / dt, -2400, 2400)
        let ayCase = clamp((ovy - prevOvy) / dt, -2400, 2400)

        let gravX = gx * 780.0 - axCase * 0.85 + joltX
        let gravY = gy * 780.0 - ayCase * 0.85 + joltY
        joltX *= 0.80
        joltY *= 0.80

        // Step lids and pills
        for i in 0..<cells.count {
            let target: Double = cells[i].open ? 1.0 : 0.0
            let prevLid = cells[i].lid
            cells[i].lidV += ((target - cells[i].lid) * 210.0 - cells[i].lidV * 15.0) * dt
            cells[i].lid = clamp(cells[i].lid + cells[i].lidV * dt, -0.05, 1.08)

            if !cells[i].snapped {
                if cells[i].open && prevLid < 0.7 && cells[i].lid >= 0.7 {
                    cells[i].snapped = true
                    onLidSnap?(true)
                } else if !cells[i].open && prevLid > 0.08 && cells[i].lid <= 0.08 {
                    cells[i].snapped = true
                    onLidSnap?(false)
                }
            }

            // Pills integration (2 substeps for crisp collisions)
            let subDt = dt * 0.5
            for _ in 0..<2 {
                for pIdx in 0..<cells[i].pills.count {
                    cells[i].pills[pIdx].vx += gravX * subDt
                    cells[i].pills[pIdx].vy += gravY * subDt
                    cells[i].pills[pIdx].vx *= 0.992
                    cells[i].pills[pIdx].vy *= 0.992
                    cells[i].pills[pIdx].va *= 0.985
                    cells[i].pills[pIdx].x += cells[i].pills[pIdx].vx * subDt
                    cells[i].pills[pIdx].y += cells[i].pills[pIdx].vy * subDt
                    cells[i].pills[pIdx].angle += cells[i].pills[pIdx].va * subDt
                    resolveWalls(cellIdx: i, pillIdx: pIdx)
                }
                let count = cells[i].pills.count
                if count > 1 {
                    for a in 0..<(count - 1) {
                        for b in (a + 1)..<count {
                            resolvePillPair(cellIdx: i, aIdx: a, bIdx: b)
                        }
                    }
                }
            }
        }

        // Update pop effects
        for idx in (0..<pops.count).reversed() {
            pops[idx].t += dt * 3.8
            if pops[idx].t >= 1.0 {
                pops.remove(at: idx)
            }
        }

        // Update sparkles
        for idx in (0..<sparks.count).reversed() {
            sparks[idx].t += dt
            sparks[idx].vy += 420.0 * dt
            sparks[idx].x += sparks[idx].vx * dt
            sparks[idx].y += sparks[idx].vy * dt
            if sparks[idx].t >= sparks[idx].life {
                sparks.remove(at: idx)
            }
        }
    }

    private func resolveWalls(cellIdx: Int, pillIdx: Int) {
        let w = cells[cellIdx].w
        let h = cells[cellIdx].h
        let count = cells[cellIdx].pills[pillIdx].h > 0 ? 2 : 1
        for k in 0..<count {
            let sgn: Double = k == 0 ? 1 : -1
            let p = cells[cellIdx].pills[pillIdx]
            let ex = p.x + cos(p.angle) * p.h * sgn
            let ey = p.y + sin(p.angle) * p.h * sgn
            if ex - p.r < 0 { applyWallHit(cellIdx, pillIdx, ex - p.r, ey, 1, 0, p.r - ex) }
            if ex + p.r > w { applyWallHit(cellIdx, pillIdx, ex + p.r, ey, -1, 0, ex + p.r - w) }
            if ey - p.r < 0 { applyWallHit(cellIdx, pillIdx, ex, ey - p.r, 0, 1, p.r - ey) }
            if ey + p.r > h { applyWallHit(cellIdx, pillIdx, ex, ey + p.r, 0, -1, ey + p.r - h) }
        }
    }

    private func applyWallHit(_ cellIdx: Int, _ pillIdx: Int, _ px: Double, _ py: Double, _ nx: Double, _ ny: Double, _ depth: Double) {
        var p = cells[cellIdx].pills[pillIdx]
        p.x += nx * depth
        p.y += ny * depth
        let rx = px - p.x
        let ry = py - p.y
        let vx = p.vx - p.va * ry
        let vy = p.vy + p.va * rx
        let vn = vx * nx + vy * ny
        if vn < 0 {
            let rn = rx * ny - ry * nx
            let e: Double = vn < -80 ? 0.42 : 0.0
            let j = (-(1.0 + e) * vn) / (p.invMass + rn * rn * p.invInertia)
            p.vx += nx * j * p.invMass
            p.vy += ny * j * p.invMass
            p.va += rn * j * p.invInertia
            let tx = -ny
            let ty = nx
            let vt = vx * tx + vy * ty
            let rt = rx * ty - ry * tx
            let jt = clamp(-vt / (p.invMass + rt * rt * p.invInertia), -0.3 * j, 0.3 * j)
            p.vx += tx * jt * p.invMass
            p.vy += ty * jt * p.invMass
            p.va += rt * jt * p.invInertia
            onRattle?(-vn)
        }
        cells[cellIdx].pills[pillIdx] = p
    }

    private func resolvePillPair(cellIdx: Int, aIdx: Int, bIdx: Int) {
        var a = cells[cellIdx].pills[aIdx]
        var b = cells[cellIdx].pills[bIdx]
        let dx = b.x - a.x
        let dy = b.y - a.y
        let minDist = (a.r + a.h * 0.45) + (b.r + b.h * 0.45)
        let distSq = dx * dx + dy * dy
        guard distSq < minDist * minDist else { return }
        let dist = max(0.001, sqrt(distSq))
        let nx = dx / dist
        let ny = dy / dist
        let overlap = minDist - dist
        let totalInv = a.invMass + b.invMass
        guard totalInv > 0 else { return }

        a.x -= nx * overlap * (a.invMass / totalInv)
        a.y -= ny * overlap * (a.invMass / totalInv)
        b.x += nx * overlap * (b.invMass / totalInv)
        b.y += ny * overlap * (b.invMass / totalInv)

        let rvx = b.vx - a.vx
        let rvy = b.vy - a.vy
        let vn = rvx * nx + rvy * ny
        if vn < 0 {
            let e: Double = vn < -60 ? 0.38 : 0.05
            let j = -(1.0 + e) * vn / totalInv
            a.vx -= nx * j * a.invMass
            a.vy -= ny * j * a.invMass
            b.vx += nx * j * b.invMass
            b.vy += ny * j * b.invMass
            a.va += Double.random(in: -0.6...0.6)
            b.va += Double.random(in: -0.6...0.6)
            onRattle?(-vn * 0.8)
        }

        cells[cellIdx].pills[aIdx] = a
        cells[cellIdx].pills[bIdx] = b
    }

    private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        v < lo ? lo : (v > hi ? hi : v)
    }
}
