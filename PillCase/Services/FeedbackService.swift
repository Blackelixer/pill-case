import Foundation
import AVFoundation
import UIKit

@MainActor
public final class FeedbackService {
    public static let shared = FeedbackService()

    private var openPlayer: AVAudioPlayer?
    private var closePlayer: AVAudioPlayer?
    private var rattlePlayer: AVAudioPlayer?
    private var lastRattleTime: TimeInterval = 0

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let notifyFeedback = UINotificationFeedbackGenerator()

    private init() {
        configureAudioSession()
        openPlayer = makeTonePlayer(startFreq: 620, endFreq: 980, duration: 0.042, volume: 0.25, triangle: false)
        closePlayer = makeTonePlayer(startFreq: 1250, endFreq: 340, duration: 0.046, volume: 0.36, triangle: true)
        rattlePlayer = makeTonePlayer(startFreq: 1950, endFreq: 740, duration: 0.030, volume: 0.20, triangle: true)
        lightImpact.prepare()
        mediumImpact.prepare()
    }

    private func configureAudioSession() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    public func playLidSnap(open: Bool, soundEnabled: Bool) {
        lightImpact.impactOccurred(intensity: open ? 0.65 : 0.95)
        guard soundEnabled else { return }
        let p = open ? openPlayer : closePlayer
        p?.currentTime = 0
        p?.play()
    }

    public func playRattle(strength: Double, soundEnabled: Bool) {
        guard soundEnabled, strength >= 95 else { return }
        let now = Date().timeIntervalSinceReferenceDate
        guard now - lastRattleTime >= 0.05 else { return }
        lastRattleTime = now
        if let p = rattlePlayer {
            p.volume = Float(min(0.32, max(0.06, strength / 5500.0)))
            p.currentTime = 0
            p.play()
        }
    }

    public func playTakePill(soundEnabled: Bool) {
        mediumImpact.impactOccurred(intensity: 0.85)
        if soundEnabled {
            openPlayer?.currentTime = 0
            openPlayer?.play()
        }
    }

    public func playShake() {
        mediumImpact.impactOccurred(intensity: 0.75)
    }

    public func playWeekComplete() {
        notifyFeedback.notificationOccurred(.success)
    }

    private func makeTonePlayer(startFreq: Double, endFreq: Double, duration: Double, volume: Float, triangle: Bool) -> AVAudioPlayer? {
        let sampleRate: Double = 22050
        let count = Int(sampleRate * duration)
        var pcm = [Int16](repeating: 0, count: count)
        var phase: Double = 0
        for i in 0..<count {
            let t = Double(i) / Double(max(1, count))
            let freq = startFreq * pow(endFreq / startFreq, t)
            phase += (2.0 * .pi * freq) / sampleRate
            let env = pow(1.0 - t, 2.2)
            let wave: Double
            if triangle {
                let norm = (phase / (2.0 * .pi)).truncatingRemainder(dividingBy: 1.0)
                wave = 4.0 * abs(norm - 0.5) - 1.0
            } else {
                wave = sin(phase)
            }
            let sample = max(-1.0, min(1.0, wave * env))
            pcm[i] = Int16(sample * 32000.0)
        }
        let wav = buildWavData(samples: pcm, sampleRate: UInt32(sampleRate))
        let player = try? AVAudioPlayer(data: wav)
        player?.volume = volume
        player?.prepareToPlay()
        return player
    }

    private func buildWavData(samples: [Int16], sampleRate: UInt32) -> Data {
        let dataSize = UInt32(samples.count * 2)
        let chunkSize = 36 + dataSize
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        data.append(contentsOf: withUnsafeBytes(of: chunkSize.littleEndian) { Array($0) })
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) }) // PCM
        data.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian) { Array($0) }) // Mono
        data.append(contentsOf: withUnsafeBytes(of: sampleRate.littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: (sampleRate * 2).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt16(2).littleEndian) { Array($0) })
        data.append(contentsOf: withUnsafeBytes(of: UInt16(16).littleEndian) { Array($0) })
        data.append(contentsOf: "data".utf8)
        data.append(contentsOf: withUnsafeBytes(of: dataSize.littleEndian) { Array($0) })
        samples.withUnsafeBufferPointer { buf in
            let bytes = UnsafeRawBufferPointer(buf)
            data.append(contentsOf: bytes)
        }
        return data
    }
}
