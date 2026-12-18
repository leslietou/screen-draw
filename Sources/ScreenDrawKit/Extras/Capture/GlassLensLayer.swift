@preconcurrency import IOSurface
import AppKit
import Metal
import QuartzCore

/// Draws the magnifier's picture through a glass edge: the middle stays sharp, and near the rim
/// the picture bends toward the edge with a faint color fringe, like thick curved glass.
/// The shader compiles at launch, so it needs no build tools beyond Swift.
final class GlassLensLayer: CAMetalLayer {
    /// How far the rim bends the picture, as a share of the bend band. 0 turns the bend off.
    var strength: Float = 0.35
    /// Width of the bending band at the rim, in points.
    var band: CGFloat = 34
    /// How much the color fringe splits red and blue, as a share of the bend.
    var fringe: Float = 0.03
    /// How bright the light caught on the rim is: top-left strongest, bottom-right faint, sides dark.
    var shine: Float = 0.55

    private var pipeline: MTLRenderPipelineState?
    private var queue: MTLCommandQueue?
    private var sampler: MTLSamplerState?
    private var textureCache: [ObjectIdentifier: MTLTexture] = [:]
    private var surface: IOSurface?
    /// Pictures handed to the screen but not shown yet. On a 60 Hz display the pointer and the
    /// capture ask for more pictures than it can show; waiting for a free one stalled the app,
    /// so the lens trailed the pointer. Now extra requests just mark the picture out of date.
    private var inFlight = 0
    /// The picture is out of date and should be drawn on the next chance.
    private(set) var needsDraw = false
    /// When set, new frames only mark the picture out of date, and the owner draws once per
    /// screen refresh, together with moving the lens. That keeps the motion even.
    var drawsOnTick = false

    /// The part of the screen texture to show, in 0...1, top-left origin.
    var source = CGRect(x: 0, y: 0, width: 1, height: 1)
    var rounded = false
    var corner: CGFloat = 22

    static func make() -> GlassLensLayer? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let l = GlassLensLayer()
        l.device = device
        guard l.setUp() else { return nil }
        return l
    }

    override init() { super.init() }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { super.init(coder: coder) }

    private func setUp() -> Bool {
        guard let device else { return false }
        pixelFormat = .bgra8Unorm
        framebufferOnly = true
        isOpaque = false
        // Show each picture in the same screen update as the lens move, so the two never drift apart.
        presentsWithTransaction = true
        do {
            let lib = try device.makeLibrary(source: Self.shader, options: nil)
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: "lensVertex")
            d.fragmentFunction = lib.makeFunction(name: "lensFragment")
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: d)
        } catch {
            return false
        }
        queue = device.makeCommandQueue()
        let s = MTLSamplerDescriptor()
        s.minFilter = .linear
        s.magFilter = .linear
        s.sAddressMode = .clampToEdge
        s.tAddressMode = .clampToEdge
        sampler = device.makeSamplerState(descriptor: s)
        return pipeline != nil && queue != nil
    }

    func setSurface(_ s: IOSurface?) {
        surface = s
        if s == nil { textureCache.removeAll(); inFlight = 0; needsDraw = false; return }
        if drawsOnTick { needsDraw = true } else { redraw() }
    }

    private func texture(for s: IOSurface) -> MTLTexture? {
        let key = ObjectIdentifier(s)
        if let t = textureCache[key] { return t }
        guard let device else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: IOSurfaceGetWidth(s),
                                                         height: IOSurfaceGetHeight(s), mipmapped: false)
        d.usage = .shaderRead
        d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d, iosurface: s, plane: 0) else { return nil }
        // The stream cycles through a few surfaces; keep only those.
        if textureCache.count > 6 { textureCache.removeAll() }
        textureCache[key] = t
        return t
    }

    private struct Uniforms {
        var size: SIMD2<Float>
        var source: SIMD4<Float>
        var band: Float
        var strength: Float
        var fringe: Float
        var corner: Float
        var rounded: Float
        var shine: Float
    }

    func redraw() {
        guard inFlight < 2 else { needsDraw = true; return }
        needsDraw = false
        guard let s = surface, let pipeline, let queue, let sampler, bounds.width > 1,
              let tex = texture(for: s) else { return }
        let scale = contentsScale
        let want = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if drawableSize != want { drawableSize = want }
        guard let drawable = nextDrawable(), let cb = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = Uniforms(size: SIMD2(Float(bounds.width), Float(bounds.height)),
                         source: SIMD4(Float(source.minX), Float(source.minY), Float(source.width), Float(source.height)),
                         band: Float(band), strength: strength, fringe: fringe,
                         corner: Float(corner), rounded: rounded ? 1 : 0, shine: shine)
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentTexture(tex, index: 0)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        inFlight += 1
        drawable.addPresentedHandler { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight -= 1
                if self.needsDraw && !self.drawsOnTick { self.redraw() }
            }
        }
        cb.commit()
        cb.waitUntilScheduled()
        drawable.present()
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct V { float4 pos [[position]]; float2 uv; };

    vertex V lensVertex(uint id [[vertex_id]]) {
        float2 p = float2((id << 1) & 2, id & 2);
        V v;
        v.pos = float4(p * float2(2, -2) + float2(-1, 1), 0, 1);
        v.uv = p;
        return v;
    }

    struct U { float2 size; float4 source; float band; float strength; float fringe; float corner; float rounded; float shine; };

    // Signed distance to the lens edge, in points. Negative inside.
    float edgeDist(float2 p, float2 hs, float corner, float rounded) {
        if (rounded < 0.5) { return length(p) - min(hs.x, hs.y); }
        float2 q = abs(p) - hs + corner;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
    }

    fragment float4 lensFragment(V in [[stage_in]], texture2d<float> tex [[texture(0)]],
                                 sampler s [[sampler(0)]], constant U& u [[buffer(0)]]) {
        float2 hs = u.size * 0.5;
        float2 p = in.uv * u.size - hs;               // points from the center, y down
        float d = edgeDist(p, hs, u.corner, u.rounded);
        // Outward direction from the edge's slope.
        float e = 0.5;
        float2 n = float2(edgeDist(p + float2(e, 0), hs, u.corner, u.rounded) - edgeDist(p - float2(e, 0), hs, u.corner, u.rounded),
                          edgeDist(p + float2(0, e), hs, u.corner, u.rounded) - edgeDist(p - float2(0, e), hs, u.corner, u.rounded));
        n = length(n) > 0.0001 ? normalize(n) : float2(0);
        // 0 in the middle, 1 at the rim, curving like the side of a lens.
        float t = clamp(1.0 + d / u.band, 0.0, 1.0);
        float bend = t * t * u.band * u.strength;
        float3 c;
        for (int i = 0; i < 3; i++) {
            float k = 1.0 + (float(i) - 1.0) * u.fringe;   // red bends a bit less, blue a bit more
            float2 q = p - n * bend * k;                     // sample further in: the rim stretches the picture
            float2 uv = (q + hs) / u.size;
            float2 suv = u.source.xy + uv * u.source.zw;
            c[i] = tex.sample(s, suv)[i];
        }
        // Light caught on the rim instead of an outline: a thin glint hugging the edge,
        // brightest where the edge faces the top-left light, faint opposite it, none on the sides.
        float r = clamp(1.0 + d / 9.0, 0.0, 1.0);
        float hug = r * r * r;
        float2 light = normalize(float2(-1.0, -1.3));
        float facing = dot(n, light);
        float lit = pow(max(facing, 0.0), 2.0) + 0.3 * pow(max(-facing, 0.0), 3.0);
        c = mix(c, float3(1.0), clamp(hug * lit * u.shine, 0.0, 1.0));
        return float4(c, 1.0);
    }
    """
}
