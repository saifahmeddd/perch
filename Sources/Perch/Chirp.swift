import AppKit

/// One soft "tweet-tweet", worked out from two short sliding tones.
@MainActor enum Chirp {
    private static let sound: NSSound? = {
        let rate = 44_100.0
        var samples: [Int16] = []
        for (from, to, length) in [(2_300.0, 3_100.0, 0.07), (0, 0, 0.045), (2_700.0, 3_500.0, 0.09)] {
            var phase = 0.0
            let count = Int(rate * length)
            for index in 0..<count {
                let at = Double(index) / Double(count)
                phase += 2 * .pi * (from + (to - from) * at) / rate
                // Fades in and out so that it never clicks.
                samples.append(from == 0 ? 0 : Int16(sin(phase) * pow(sin(.pi * at), 1.5) * 5_000))
            }
        }
        var wave = Data()
        func add<Number: FixedWidthInteger>(_ number: Number) { withUnsafeBytes(of: number.littleEndian) { wave.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        wave.append(Data("RIFF".utf8)); add(36 + size); wave.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate) * 2); add(UInt16(2)); add(UInt16(16))
        wave.append(Data("data".utf8)); add(size)
        samples.forEach { add($0) }
        return NSSound(data: wave)
    }()

    static func play() {
        sound?.stop()
        sound?.play()
    }
}
