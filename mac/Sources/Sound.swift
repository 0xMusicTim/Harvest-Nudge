#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// Synthesised soft mallet chime (no audio files needed) — the same sound as on Windows.
/// Drop a "chime.wav" into the data folder to use your own sound instead.
enum Chime {
    private static var cache: [String: Data] = [:]
    private static var playing: NSSound?   // keep alive while playing

    static func play(soft: Bool, volume: Int, dataDir: URL?) {
        if let d = dataDir {
            let custom = d.appendingPathComponent("chime.wav")
            if FileManager.default.fileExists(atPath: custom.path), let s = NSSound(contentsOf: custom, byReference: true) {
                s.volume = Float(max(0, min(100, volume))) / 100
                playing = s
                _ = s.play()
                return
            }
        }
        guard let s = NSSound(data: get(soft: soft, volume: volume)) else { return }
        playing = s
        _ = s.play()
    }

    static func get(soft: Bool, volume: Int) -> Data {
        let key = (soft ? "s" : "c") + String(volume)
        if let b = cache[key] { return b }
        let b = build(soft: soft, volume: volume)
        cache[key] = b
        return b
    }

    static func build(soft: Bool, volume: Int) -> Data {
        let sr = 44100
        let n = Int(Double(sr) * 2.4)
        var l = [Double](repeating: 0, count: n), r = [Double](repeating: 0, count: n)
        if !soft {
            note(&l, &r, sr, 0.000, 659.26, 0.40, 1.00)   // E5
            note(&l, &r, sr, 0.135, 987.77, 0.60, 0.80)   // B5 — a soft rising fifth
        } else {
            note(&l, &r, sr, 0.000, 987.77, 0.50, 0.70)   // single B5 for repeat nudges
        }
        reverb(&l, &r, sr, 0.18)
        let fade = Int(Double(sr) * 0.35)
        for i in 0..<fade {
            let g = Double(i) / Double(fade)
            l[n - 1 - i] *= g; r[n - 1 - i] *= g
        }
        var peak = 1e-9
        for i in 0..<n { peak = max(peak, max(abs(l[i]), abs(r[i]))) }
        let target = pow(10, -9 / 20.0) * Double(max(0, min(100, volume))) / 100.0 * (soft ? 0.8 : 1.0)
        return wav(l, r, sr, target / peak)
    }

    private static func note(_ l: inout [Double], _ r: inout [Double], _ sr: Int, _ t0: Double, _ f: Double, _ pan: Double, _ amp: Double) {
        let s0 = Int(t0 * Double(sr))
        let gl = cos(pan * Double.pi / 2), gr = sin(pan * Double.pi / 2)
        var i = 0
        while s0 + i < l.count {
            let t = Double(i) / Double(sr)
            let att = t < 0.004 ? sin(Double.pi / 2 * t / 0.004) : 1.0
            let a = sin(2 * Double.pi * f * t) * exp(-t / 0.55)
            let b = 0.20 * sin(2 * Double.pi * f * 2.0 * t) * exp(-t / 0.22)
            let c = 0.07 * sin(2 * Double.pi * f * 3.99 * t) * exp(-t / 0.05)   // mallet "tok"
            let v = (a + b + c) * att * amp
            l[s0 + i] += v * gl
            r[s0 + i] += v * gr
            i += 1
        }
    }

    // Small Schroeder reverb, slightly different per side for width.
    private static func reverb(_ l: inout [Double], _ r: inout [Double], _ sr: Int, _ wet: Double) {
        let wl = verb(l, sr, [29.7, 37.1, 41.1, 43.7], [5.0, 1.7])
        let wr = verb(r, sr, [30.9, 36.3, 42.4, 45.1], [5.3, 1.9])
        for i in 0..<l.count { l[i] += wl[i] * wet; r[i] += wr[i] * wet }
    }

    private static func verb(_ x: [Double], _ sr: Int, _ combMs: [Double], _ apMs: [Double]) -> [Double] {
        let n = x.count
        var sum = [Double](repeating: 0, count: n)
        for ms in combMs {
            let d = Int(ms * Double(sr) / 1000)
            var buf = [Double](repeating: 0, count: d)
            var p = 0
            var lp = 0.0
            for i in 0..<n {
                let y = buf[p]
                lp = y * 0.7 + lp * 0.3           // damping
                buf[p] = x[i] + lp * 0.80
                p = (p + 1) % d
                sum[i] += y * 0.25
            }
        }
        for ms in apMs {
            let d = Int(ms * Double(sr) / 1000)
            var buf = [Double](repeating: 0, count: d)
            var p = 0
            for i in 0..<n {
                let b = buf[p]
                let y = -sum[i] * 0.5 + b
                buf[p] = sum[i] + y * 0.5
                p = (p + 1) % d
                sum[i] = y
            }
        }
        return sum
    }

    private static func wav(_ l: [Double], _ r: [Double], _ sr: Int, _ k: Double) -> Data {
        let n = l.count
        var d = Data(capacity: 44 + n * 4)
        func u32(_ v: UInt32) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func s16(_ v: Double) { u16(UInt16(bitPattern: Int16(max(-32767, min(32767, (v * k * 32767).rounded()))))) }
        let dataLen = UInt32(n * 4)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + dataLen)
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(2)
        u32(UInt32(sr)); u32(UInt32(sr * 4)); u16(4); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(dataLen)
        for i in 0..<n { s16(l[i]); s16(r[i]) }
        return d
    }
}

/// Menu-bar icon drawn in code: a clock (filled tile when clocked in, outline when clocked out).
/// Template images, so macOS tints them for light and dark menu bars.
enum Icons {
    static func menuBar(active: Bool) -> NSImage {
        let s: CGFloat = 18
        let img = NSImage(size: CGSize(width: s, height: s), flipped: true) { rect in
            let r = rect.insetBy(dx: 1.5, dy: 1.5)
            let cx = rect.midX, cy = rect.midY, rad = r.width * 0.30
            if active {
                NSColor.black.setFill()
                G.round(r, r.width * 0.2).fill()
                // the clock is cut out of the tile
                NSGraphicsContext.current?.compositingOperation = .clear
            }
            let ring = NSBezierPath(ovalIn: CGRect(x: cx - rad, y: cy - rad, width: rad * 2, height: rad * 2))
            ring.lineWidth = 1.6
            NSColor.black.setStroke()
            ring.stroke()
            let hands = NSBezierPath()
            hands.move(to: CGPoint(x: cx, y: cy - rad * 0.56)); hands.line(to: CGPoint(x: cx, y: cy)); hands.line(to: CGPoint(x: cx + rad * 0.44, y: cy))
            hands.lineWidth = 1.6
            hands.lineCapStyle = .round
            hands.lineJoinStyle = .round
            hands.stroke()
            if !active {
                let tile = G.round(r, r.width * 0.2)
                tile.lineWidth = 1.2
                tile.stroke()
            }
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            return true
        }
        img.isTemplate = true
        return img
    }
}
