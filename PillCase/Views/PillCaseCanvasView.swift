import SwiftUI

public struct PillSwatchView: View {
    public let shape: PillShape
    public let palette: PillPalette
    public var size: CGFloat = 24

    public init(shape: PillShape, palette: PillPalette, size: CGFloat = 24) {
        self.shape = shape
        self.palette = palette
        self.size = size
    }

    public var body: some View {
        GeometryReader { geo in
            let w = Double(max(240, geo.size.width))
            Group {
                if staticRender {
                    Canvas { ctx, size in
                        drawCase(in: &ctx, size: size)
                    }
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { timeline in
                        Canvas { ctx, size in
                            let now = timeline.date
                            let dt = now.timeIntervalSince(lastDate)
                            DispatchQueue.main.async {
                                lastDate = now
                            }

                            let gx = motionEnabled && motionService.isRunning ? motionService.gravityX : 0.0
                            let gy = motionEnabled && motionService.isRunning ? motionService.gravityY : 1.0
                            var jx = motionEnabled && motionService.isRunning ? motionService.joltX : 0.0
                            var jy = motionEnabled && motionService.isRunning ? motionService.joltY : 0.0

                            engine.step(dt: dt > 0 && dt < 0.25 ? dt : 1.0 / 60.0, gx: gx, gy: gy, joltX: &jx, joltY: &jy)
                            if motionEnabled && motionService.isRunning {
                                motionService.joltX = jx
                                motionService.joltY = jy
                            }

                            drawCase(in: &ctx, size: size)
                        }
                        .contentShape(Rectangle())
                        .gesture(dragGesture)
                    }
                }
            }
            .onAppear {
                syncLayout(width: w, reset: false)
            }
            .onChange(of: geo.size) { _, newSize in
                syncLayout(width: Double(max(240, newSize.width)), reset: false)
            }
            .onChange(of: rowMode) { _, _ in
                syncLayout(width: w, reset: false)
            }
            .onChange(of: maxCaseHeight) { _, _ in
                syncLayout(width: w, reset: false)
            }
            .onChange(of: profile) { _, _ in
                syncLayout(width: w, reset: false)
            }
        }
        .frame(height: canvasHeight)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let dist = hypot(value.translation.width, value.translation.height)
                if dist > 8 {
                    isDragging = true
                    engine.tx = max(-22, min(22, Double(value.translation.width) * 0.28))
                    engine.ty = max(-14, min(14, Double(value.translation.height) * 0.22))
                    engine.trot = max(-0.06, min(0.06, Double(value.translation.width) * 0.0009))
                }
            }
            .onEnded { value in
                if isDragging {
                    isDragging = false
                    engine.tx = 0
                    engine.ty = 0
                    engine.trot = 0
                    engine.ovx += max(-360, min(360, Double(value.predictedEndTranslation.width - value.translation.width) * 1.4))
                    engine.ovy += max(-240, min(240, Double(value.predictedEndTranslation.height - value.translation.height) * 1.2))
                } else {
                    let outcome = engine.handleTap(at: value.location)
                    switch outcome {
                    case .none:
                        break
                    case .toggledLid:
                        onLidStateChanged(engine.anyOpen)
                    case .tookPill(let day, let row, let medId):
                        onTapCellPill(day, row, medId)
                    }
                }
            }
    }

    private func syncLayout(width: Double, reset: Bool) {
        engine.updateLayout(width: width, meds: profile.meds, isTaken: isTaken, resetPills: reset, rowMode: rowMode, maxHeight: maxCaseHeight)
        let nextH = CGFloat(engine.height)
        if abs(canvasHeight - nextH) > 1 {
            canvasHeight = nextH
        }
    }

    private func drawCase(in ctx: inout GraphicsContext, size: CGSize) {
        let medMap = Dictionary(uniqueKeysWithValues: profile.meds.map { ($0.id, $0) })
        let accent = profile.accentColor

        ctx.drawLayer { g in
            let cx = engine.caseX + engine.caseW / 2
            let cy = engine.caseY + engine.caseH / 2
            g.translateBy(x: cx + engine.ox, y: cy + engine.oy)
            g.rotate(by: .radians(engine.rot))
            g.translateBy(x: -cx, y: -cy)

            // Outer liquid-glass chassis shadow
            let chassisRect = CGRect(x: engine.caseX, y: engine.caseY, width: engine.caseW, height: engine.caseH)
            let shadowRect = chassisRect.offsetBy(dx: 0, dy: 8)
            g.fill(Path(roundedRect: shadowRect, cornerRadius: 20), with: .color(.black.opacity(0.35)))

            // Outer liquid-glass body
            let chassisPath = Path(roundedRect: chassisRect, cornerRadius: 20)
            let chassisGrad = Gradient(stops: [
                .init(color: .white.opacity(0.16), location: 0.0),
                .init(color: accent.opacity(0.08), location: 0.5),
                .init(color: .white.opacity(0.05), location: 1.0),
            ])
            g.fill(chassisPath, with: .linearGradient(chassisGrad, startPoint: CGPoint(x: chassisRect.minX, y: chassisRect.minY), endPoint: CGPoint(x: chassisRect.maxX, y: chassisRect.maxY)))
            g.stroke(chassisPath, with: .color(.white.opacity(0.24)), lineWidth: 1.2)

            // Top glass rim specular line
            var rim = Path()
            rim.move(to: CGPoint(x: chassisRect.minX + 20, y: chassisRect.minY + 1.2))
            rim.addLine(to: CGPoint(x: chassisRect.maxX - 20, y: chassisRect.minY + 1.2))
            g.stroke(rim, with: .color(.white.opacity(0.45)), lineWidth: 1.0)

            // Row headers: AM and PM
            let rowTitles = ["AM", "PM"]
            for rIdx in 0..<2 where engine.rowMode.shows(row: rIdx) {
                let ry = engine.rowY[rIdx] - (engine.width < 440 ? 9 : 11)
                let label = Text(rowTitles[rIdx])
                    .font(.system(size: engine.width < 440 ? 10 : 11, weight: .bold, design: .rounded))
                    .foregroundColor(.white.opacity(0.55))
                g.draw(label, at: CGPoint(x: engine.caseX + (engine.width < 440 ? 16 : 20), y: ry), anchor: .leading)
            }

            // Draw compartments (wells + pills)
            for cell in engine.cells where engine.isCellVisible(cell) {
                let isToday = cell.day == todayWeekday
                let wellRect = CGRect(x: cell.x, y: cell.y, width: cell.w, height: cell.h)
                let wellPath = Path(roundedRect: wellRect, cornerRadius: 9)

                // Dark translucent well interior
                g.fill(wellPath, with: .color(Color(red: 0.04, green: 0.07, blue: 0.16).opacity(isToday ? 0.62 : 0.48)))
                g.stroke(wellPath, with: .color(isToday ? accent.opacity(0.55) : .white.opacity(0.14)), lineWidth: isToday ? 1.4 : 0.9)

                // Pills clipped inside well
                g.drawLayer { pg in
                    pg.clip(to: wellPath)
                    for pill in cell.pills {
                        if let med = medMap[pill.medId] {
                            PillRenderer.drawPill(
                                in: &pg,
                                shape: med.shape,
                                palette: med.palette,
                                x: cell.x + pill.x,
                                y: cell.y + pill.y,
                                angle: pill.angle,
                                r: pill.r,
                                h: pill.h,
                                scale: 1.0,
                                alpha: cell.open ? 1.0 : 0.86
                            )
                        }
                    }
                }
            }

            // Draw closed lids first, then open lids on top so open lids never get occluded
            for cell in engine.cells where !cell.open && engine.isCellVisible(cell) {
                drawLid(in: &g, cell: cell, accent: accent)
            }
            for cell in engine.cells where cell.open && engine.isCellVisible(cell) {
                drawLid(in: &g, cell: cell, accent: accent)
            }

            // Draw pop effects
            for pop in engine.pops {
                if let med = medMap[pop.medId] {
                    let s = 1.0 + pop.t * 0.65
                    let a = max(0.0, 1.0 - pop.t)
                    PillRenderer.drawPill(
                        in: &g,
                        shape: med.shape,
                        palette: med.palette,
                        x: pop.x,
                        y: pop.y - pop.t * 24.0,
                        angle: pop.angle + pop.t * 0.8,
                        r: pop.r,
                        h: pop.h,
                        scale: s,
                        alpha: a
                    )
                }
            }

            // Draw celebration sparkles
            for sp in engine.sparks {
                let alpha = max(0.0, 1.0 - sp.t / sp.life)
                let col = Color(hex: sp.colorHex).opacity(alpha)
                let rect = CGRect(x: sp.x - sp.size / 2, y: sp.y - sp.size / 2, width: sp.size, height: sp.size)
                if sp.isStar {
                    var star = Path()
                    star.move(to: CGPoint(x: sp.x, y: sp.y - sp.size))
                    star.addLine(to: CGPoint(x: sp.x + sp.size * 0.35, y: sp.y - sp.size * 0.35))
                    star.addLine(to: CGPoint(x: sp.x + sp.size, y: sp.y))
                    star.addLine(to: CGPoint(x: sp.x + sp.size * 0.35, y: sp.y + sp.size * 0.35))
                    star.addLine(to: CGPoint(x: sp.x, y: sp.y + sp.size))
                    star.addLine(to: CGPoint(x: sp.x - sp.size * 0.35, y: sp.y + sp.size * 0.35))
                    star.addLine(to: CGPoint(x: sp.x - sp.size, y: sp.y))
                    star.addLine(to: CGPoint(x: sp.x - sp.size * 0.35, y: sp.y - sp.size * 0.35))
                    star.closeSubpath()
                    g.fill(star, with: .color(col))
                } else {
                    g.fill(Path(ellipseIn: rect), with: .color(col))
                }
            }
        }
    }

    private func drawLid(in g: inout GraphicsContext, cell: CompartmentCell, accent: Color) {
        let L = engine.lidGeometry(for: cell)
        let isToday = cell.day == todayWeekday
        let fy = L.y + L.free
        let hgt = abs(L.free)

        // Hinge bar at top of compartment
        var hinge = Path()
        hinge.move(to: CGPoint(x: L.x + 6, y: L.y))
        hinge.addLine(to: CGPoint(x: L.x + L.lw - 6, y: L.y))
        g.stroke(hinge, with: .color(.white.opacity(0.42)), lineWidth: 2.0)

        if hgt < 1.8 {
            var edge = Path()
            edge.move(to: CGPoint(x: L.x, y: L.y))
            edge.addLine(to: CGPoint(x: L.x + L.lw, y: L.y))
            g.stroke(edge, with: .color(.white.opacity(0.75)), lineWidth: 2.0)
            return
        }

        let lidPath: Path
        if abs(cell.lid) < 0.02 {
            lidPath = Path(roundedRect: CGRect(x: L.x, y: L.y, width: L.lw, height: L.lh), cornerRadius: 10)
        } else {
            var p = Path()
            p.move(to: CGPoint(x: L.x + 3, y: L.y))
            p.addLine(to: CGPoint(x: L.x + L.lw - 3, y: L.y))
            p.addLine(to: CGPoint(x: L.x + L.lw + L.spread, y: fy))
            p.addLine(to: CGPoint(x: L.x - L.spread, y: fy))
            p.closeSubpath()
            lidPath = p
        }

        let topY = min(L.y, fy)
        let botY = max(L.y, fy)
        let lidGrad = Gradient(stops: [
            .init(color: .white.opacity(isToday ? 0.28 : 0.20), location: 0.0),
            .init(color: (isToday ? accent : .white).opacity(isToday ? 0.16 : 0.06), location: 0.55),
            .init(color: .white.opacity(0.12), location: 1.0),
        ])
        g.fill(lidPath, with: .linearGradient(lidGrad, startPoint: CGPoint(x: L.x, y: topY), endPoint: CGPoint(x: L.x + L.lw, y: botY)))
        g.stroke(lidPath, with: .color(isToday ? accent.opacity(0.85) : .white.opacity(0.32)), lineWidth: isToday ? 1.5 : 1.0)

        // Specular diagonal glass streak on closed/semi-closed lid
        if cell.lid < 0.35 {
            g.drawLayer { sg in
                sg.clip(to: lidPath)
                var streak = Path()
                streak.move(to: CGPoint(x: L.x - 4, y: L.y + L.lh * 0.28))
                streak.addLine(to: CGPoint(x: L.x + L.lw + 4, y: L.y + L.lh * 0.08))
                streak.addLine(to: CGPoint(x: L.x + L.lw + 4, y: L.y + L.lh * 0.22))
                streak.addLine(to: CGPoint(x: L.x - 4, y: L.y + L.lh * 0.42))
                streak.closeSubpath()
                sg.fill(streak, with: .color(.white.opacity(0.16)))
            }
        }

        // Day letter + checkmark badge on lid
        let rowHasMeds = profile.meds.contains { $0.row == cell.row }
        let allTakenInCell = rowHasMeds && cell.pills.isEmpty
        if hgt > 14 {
            let midY = L.y + L.free * (cell.open ? 0.52 : 0.22)
            let dayText = Text(dayLetters[cell.day])
                .font(.system(size: engine.width < 440 ? 11 : 12, weight: .bold, design: .rounded))
                .foregroundColor(isToday ? accent : .white.opacity(0.88))
            g.draw(dayText, at: CGPoint(x: L.x + L.lw / 2, y: midY), anchor: .center)

            if allTakenInCell && !cell.open && hgt > 32 {
                let check = Text("✓")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: "#7CF0BC"))
                g.draw(check, at: CGPoint(x: L.x + L.lw / 2, y: L.y + L.lh * 0.66), anchor: .center)
            }
        }
    }
}
