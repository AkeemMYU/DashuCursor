import Foundation
import AppKit

/// Zero-dependency procedural sound synthesizer for soft, non-intrusive Dashu audio cues.
/// Generates tiny 16-bit PCM WAV buffers once in memory and plays via NSSound for ultra-low CPU overhead.
@MainActor
public final class DashuSoundEngine {
    private var cachedWavData: [SoundCue: Data] = [:]
    private var lastPlayedAt: [SoundCue: TimeInterval] = [:]

    public init() {
        prebakeSounds()
    }

    public func play(_ cue: SoundCue, volume: Float, force: Bool = false) {
        let clampedVol = max(0.0, min(1.0, volume))
        guard clampedVol > 0.01 else { return }

        let now = ProcessInfo.processInfo.systemUptime
        if !force, let last = lastPlayedAt[cue], (now - last) < 0.08 {
            return
        }
        lastPlayedAt[cue] = now

        guard let data = cachedWavData[cue], let sound = NSSound(data: data) else { return }
        sound.volume = clampedVol
        sound.play()
    }

    private func prebakeSounds() {
        // Soft cute mouse squeak ("吱~") — gentle upward FM chirp
        cachedWavData[.squeak] = makeWav(duration: 0.14) { t, dur in
            let p = t / dur
            let env = sin(p * .pi) * exp(-p * 2.2)
            let freq = 1350.0 + 780.0 * sin(p * .pi * 0.85)
            return sin(2.0 * .pi * freq * t) * env * 0.28
        }

        // Soft padded paw tap on click
        cachedWavData[.swat] = makeWav(duration: 0.055) { t, dur in
            let p = t / dur
            let env = exp(-p * 9.0)
            let freq = 420.0 - 240.0 * p
            return sin(2.0 * .pi * freq * t) * env * 0.34
        }

        // Gentle roll whoosh
        cachedWavData[.roll] = makeWav(duration: 0.11) { t, dur in
            let p = t / dur
            let env = sin(p * .pi)
            let freq = 260.0 + 180.0 * sin(p * .pi * 2.0)
            return sin(2.0 * .pi * freq * t) * env * 0.20
        }

        // Playful dizzy boing
        cachedWavData[.dizzy] = makeWav(duration: 0.28) { t, dur in
            let p = t / dur
            let env = sin(p * .pi) * exp(-p * 1.4)
            let freq = 520.0 + 210.0 * sin(p * 16.0)
            return sin(2.0 * .pi * freq * t) * env * 0.24
        }

        // Cute gentle iced-coffee sip
        cachedWavData[.sip] = makeWav(duration: 0.16) { t, dur in
            let p = t / dur
            let env = sin(p * .pi)
            let freq = 620.0 + 420.0 * p
            return sin(2.0 * .pi * freq * t) * env * 0.18
        }

        // Peaceful tiny sigh / yawn when settling onto 粘鼠板
        cachedWavData[.nap] = makeWav(duration: 0.24) { t, dur in
            let p = t / dur
            let env = sin(p * .pi) * exp(-p * 1.5)
            let freq = 480.0 - 210.0 * p
            return sin(2.0 * .pi * freq * t) * env * 0.16
        }

        // Playful toy bat pop
        cachedWavData[.batToy] = makeWav(duration: 0.085) { t, dur in
            let p = t / dur
            let env = exp(-p * 7.5)
            let freq = 520.0 + 360.0 * p
            return sin(2.0 * .pi * freq * t) * env * 0.28
        }
    }

    private func makeWav(duration: Double, sampleRate: Int = 22050, generator: (Double, Double) -> Double) -> Data {
        let count = max(1, Int(duration * Double(sampleRate)))
        let dataBytes = count * 2
        var data = Data(capacity: 44 + dataBytes)

        func appendUInt32(_ v: UInt32) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        func appendUInt16(_ v: UInt16) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }

        data.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        appendUInt32(UInt32(36 + dataBytes))
        data.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        data.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "
        appendUInt32(16)
        appendUInt16(1) // PCM
        appendUInt16(1) // mono
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * 2))
        appendUInt16(2)
        appendUInt16(16)
        data.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        appendUInt32(UInt32(dataBytes))

        for i in 0..<count {
            let t = Double(i) / Double(sampleRate)
            let sample = max(-1.0, min(1.0, generator(t, duration)))
            var int16 = Int16(sample * 32767.0).littleEndian
            withUnsafeBytes(of: &int16) { data.append(contentsOf: $0) }
        }
        return data
    }
}
