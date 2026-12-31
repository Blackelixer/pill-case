
import pathlib
p = pathlib.Path("/workspace/pill-case/PillCase/Views/PillCaseCanvasView.swift")
s = pathlib.Path("/tmp/orig_canvas.swift").read_text()

anchor = "public struct PillCaseCanvasView: View {"
head, tail = s.split(anchor, 1)
tail = tail.replace("""    public let onLidStateChanged: (Bool) -> Void
""", """    public let onLidStateChanged: (Bool) -> Void
    public var rowMode: CaseRowMode = .both
    /// Height budget for the case (0 = unconstrained).
    public var maxCaseHeight: Double = 0
    /// When true, draw a single static frame (used by snapshot rendering).
    public var staticRender: Bool = false
""", 1)

old_body_start = tail.index("    public var body: some View {")
old_body_end = tail.index("    private func syncLayout(")
new_body = r'''    public var body: some View {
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

'''
tail = tail[:old_body_start] + new_body + tail[old_body_end:]
tail = tail.replace("""        engine.updateLayout(width: width, meds: profile.meds, isTaken: isTaken, resetPills: reset)""",
"""        engine.updateLayout(width: width, meds: profile.meds, isTaken: isTaken, resetPills: reset, rowMode: rowMode, maxHeight: maxCaseHeight)""", 1)
tail = tail.replace("""            // Draw compartments (wells + pills)
            for cell in engine.cells {""", """            // Draw compartments (wells + pills)
            for cell in engine.cells where engine.isCellVisible(cell) {""", 1)
tail = tail.replace("""            for cell in engine.cells where !cell.open {""", """            for cell in engine.cells where !cell.open && engine.isCellVisible(cell) {""", 1)
tail = tail.replace("""            for cell in engine.cells where cell.open {""", """            for cell in engine.cells where cell.open && engine.isCellVisible(cell) {""", 1)
tail = tail.replace("""            for rIdx in 0..<2 {""", """            for rIdx in 0..<2 where engine.rowMode.shows(row: rIdx) {""", 1)
p.write_text(head + anchor + tail)
print("patched canvas")
