import Foundation
import CoreMotion

@MainActor
public final class MotionService: ObservableObject {
    private let manager = CMMotionManager()
    @Published public private(set) var isAvailable: Bool = false
    @Published public private(set) var isRunning: Bool = false

    public var gravityX: Double = 0
    public var gravityY: Double = 1
    public var joltX: Double = 0
    public var joltY: Double = 0

    private var prevX: Double = 0
    private var prevY: Double = -1

    public init() {
        isAvailable = manager.isAccelerometerAvailable
    }

    public func start() {
        guard manager.isAccelerometerAvailable, !isRunning else { return }
        manager.accelerometerUpdateInterval = 1.0 / 60.0
        manager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let self, let acc = data?.acceleration else { return }
            // Low-pass for gravity direction
            let gx = max(-1.25, min(1.25, acc.x * 1.15))
            let gy = max(-1.25, min(1.25, -acc.y * 1.15))
            self.gravityX = self.gravityX * 0.75 + gx * 0.25
            self.gravityY = self.gravityY * 0.75 + gy * 0.25

            // High-pass for shake jolt
            let dx = acc.x - self.prevX
            let dy = acc.y - self.prevY
            self.prevX = acc.x
            self.prevY = acc.y
            if abs(dx) > 0.35 {
                self.joltX = max(-520, min(520, self.joltX + dx * 260))
            }
            if abs(dy) > 0.35 {
                self.joltY = max(-520, min(520, self.joltY - dy * 260))
            }
        }
        isRunning = true
    }

    public func stop() {
        if isRunning {
            manager.stopAccelerometerUpdates()
            isRunning = false
        }
        gravityX = 0
        gravityY = 1
        joltX = 0
        joltY = 0
    }
}
