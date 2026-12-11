import Foundation
import simd

/// Детерминированный генератор (SplitMix64). Один seed — один и тот же мир.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Float { Float(next() >> 40) / Float(1 << 24) }
    mutating func range(_ a: Float, _ b: Float) -> Float { a + (b - a) * unit() }
    mutating func int(_ upper: Int) -> Int { upper <= 1 ? 0 : Int(next() % UInt64(upper)) }
    mutating func chance(_ p: Float) -> Bool { unit() < p }
    mutating func pick<T>(_ items: [T]) -> T { items[int(items.count)] }
}

func hash3(_ a: Int32, _ b: Int32, _ c: UInt32) -> UInt64 {
    var h = (UInt64(UInt32(bitPattern: a)) &* 0x9E37_79B1) ^ (UInt64(UInt32(bitPattern: b)) &* 0x85EB_CA77) ^ (UInt64(c) &* 0xC2B2_AE3D)
    h = (h ^ (h >> 29)) &* 0xBF58_476D_1CE4_E5B9
    return h ^ (h >> 32)
}

struct Noise {
    let seed: UInt32

    func lattice(_ x: Int32, _ z: Int32) -> Float {
        var h = (UInt32(bitPattern: x) &* 374_761_393) &+ (UInt32(bitPattern: z) &* 668_265_263) &+ (seed &* 2_246_822_519)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h = h ^ (h >> 16)
        return Float(h & 0xFFFFFF) / Float(0xFFFFFF)
    }

    func value(_ x: Float, _ z: Float) -> Float {
        let xf = floor(x), zf = floor(z)
        let xi = Int32(xf), zi = Int32(zf)
        let tx = x - xf, tz = z - zf
        let sx = tx * tx * (3 - 2 * tx), sz = tz * tz * (3 - 2 * tz)
        let a = lattice(xi, zi), b = lattice(xi + 1, zi)
        let c = lattice(xi, zi + 1), d = lattice(xi + 1, zi + 1)
        let top = a + (b - a) * sx, bottom = c + (d - c) * sx
        return top + (bottom - top) * sz
    }

    /// Фрактальный шум, результат 0...1.
    func fbm(_ x: Float, _ z: Float, octaves: Int) -> Float {
        var sum: Float = 0, amp: Float = 0.5, freq: Float = 1, norm: Float = 0
        for o in 0..<octaves {
            sum += value(x * freq + Float(o) * 17.3, z * freq - Float(o) * 9.1) * amp
            norm += amp; amp *= 0.5; freq *= 2.03
        }
        return sum / norm
    }
}

@inline(__always) func clampf(_ v: Float, _ a: Float, _ b: Float) -> Float { min(b, max(a, v)) }
@inline(__always) func lerpf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
@inline(__always) func smooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
    let t = clampf((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)
}
@inline(__always) func mix3(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> { a + (b - a) * t }
