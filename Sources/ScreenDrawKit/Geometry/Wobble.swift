import CoreGraphics
import Foundation

/// The hand-drawn look: each point moves a little along the stroke's normal,
/// following smooth noise seeded per mark so redraws never shimmer.
public enum Wobble {
    public static func apply(_ pts: [StrokePoint], seed: UInt64, width: Double,
                             wavelength: Double = 40) -> [StrokePoint] {
        applyAmplitude(pts, seed: seed, amplitude: 0.9 + 0.1 * width, wavelength: wavelength)
    }

    public static func applyAmplitude(_ pts: [StrokePoint], seed: UInt64, amplitude: Double,
                                      wavelength: Double = 40) -> [StrokePoint] {
        guard pts.count > 2 else { return pts }
        var out = pts
        var dist = 0.0
        for i in pts.indices {
            if i > 0 { dist += hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y) }
            let a = pts[max(0, i - 2)], b = pts[min(pts.count - 1, i + 2)]
            var nx = -(b.y - a.y), ny = b.x - a.x
            let len = hypot(nx, ny)
            guard len > 0 else { continue }
            nx /= len; ny /= len
            // Ease in at both ends so the stroke starts and ends where the pointer was.
            let ramp = min(1, dist / 12)
            let off = noise(dist / wavelength, seed: seed) * amplitude * ramp
            out[i].x += nx * off
            out[i].y += ny * off
        }
        return out
    }

    /// Smooth 1D value noise in -1...1.
    static func noise(_ x: Double, seed: UInt64) -> Double {
        let i = floor(x)
        let f = x - i
        let u = f * f * (3 - 2 * f)
        let a = hash(Int64(i), seed), b = hash(Int64(i) + 1, seed)
        return a + (b - a) * u
    }

    private static func hash(_ n: Int64, _ seed: UInt64) -> Double {
        var z = UInt64(bitPattern: n) &+ seed &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Double(z % 20001) / 10000 - 1
    }
}
