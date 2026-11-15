import Metal
import simd

/// One frame of overlay content, ready to composite.
/// `glass` holds shapes that become refractive glass (alpha = coverage, rgb = tint colour, premultiplied);
/// `ink` holds ordinary content drawn on top (premultiplied). Both cover the same block of the screen.
struct OverlayFrame {
    let glass: MTLTexture
    let ink: MTLTexture
    /// Top-left corner of the block in drawable pixels (y down) and its size.
    var origin: SIMD2<Float>
    var size: SIMD2<Float>
    /// Width of the glass edge bevel, in drawable pixels.
    var bevel: Float
    /// 0…1: how much of the glass's own tint colour replaces what is seen through it.
    var tint: Float
    /// Blur radius in pixels for frosted glass (0 = clear).
    var frost: Float
    var opacity: Float
    /// The glass texture changed and needs new mipmaps before use.
    var needsMips: Bool
}

struct GlassUniforms {
    var origin = SIMD2<Float>(0, 0)
    var size = SIMD2<Float>(1, 1)
    var resolution = SIMD2<Float>(1, 1)
    var bevel: Float = 8
    var tint: Float = 0.15
    var frost: Float = 0
    var opacity: Float = 1
    var hasOverlay: Float = 0
    var pad: Float = 0
}

/// Final pass: draws the scene texture to the screen and turns the overlay's glass layer into
/// lens-like glass — edge refraction with slight colour dispersion, rim highlights, soft shadow.
final class GlassCompositor {
    private let state: MTLRenderPipelineState
    private let dummy: MTLTexture

    init(device: MTLDevice, pixelFormat: MTLPixelFormat = .bgra8Unorm) throws {
        let lib = try device.makeLibrary(source: GlassCompositor.source, options: nil)
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "glass_vertex")
        d.fragmentFunction = lib.makeFunction(name: "glass_fragment")
        d.colorAttachments[0].pixelFormat = pixelFormat
        state = try device.makeRenderPipelineState(descriptor: d)
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
        td.usage = .shaderRead
        dummy = device.makeTexture(descriptor: td)!
        var zero: UInt32 = 0
        dummy.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 4)
    }

    func encode(into enc: MTLRenderCommandEncoder, scene: MTLTexture, overlay: OverlayFrame?, resolution: SIMD2<Float>) {
        var u = GlassUniforms()
        u.resolution = resolution
        if let o = overlay {
            u.origin = o.origin
            u.size = o.size
            u.bevel = o.bevel
            u.tint = o.tint
            u.frost = o.frost
            u.opacity = o.opacity
            u.hasOverlay = 1
        }
        enc.setRenderPipelineState(state)
        enc.setFragmentBytes(&u, length: MemoryLayout<GlassUniforms>.stride, index: 0)
        enc.setFragmentTexture(scene, index: 0)
        enc.setFragmentTexture(overlay?.glass ?? dummy, index: 1)
        enc.setFragmentTexture(overlay?.ink ?? dummy, index: 2)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct GU {
        float2 origin;
        float2 size;
        float2 resolution;
        float bevel;
        float tint;
        float frost;
        float opacity;
        float hasOverlay;
        float pad;
    };
    struct VOut { float4 pos [[position]]; };

    vertex VOut glass_vertex(uint vid [[vertex_id]]) {
        float2 p = float2((vid << 1) & 2, vid & 2);
        VOut o;
        o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
        return o;
    }

    fragment float4 glass_fragment(VOut in [[stage_in]], constant GU &u [[buffer(0)]],
                                   texture2d<float> scene [[texture(0)]],
                                   texture2d<float> glass [[texture(1)]],
                                   texture2d<float> ink [[texture(2)]]) {
        constexpr sampler lin(filter::linear, address::clamp_to_edge);
        constexpr sampler tri(filter::linear, mip_filter::linear, address::clamp_to_zero);
        float2 frag = in.pos.xy;
        float2 suv = frag / u.resolution;
        float3 base = scene.sample(lin, suv).rgb;
        if (u.hasOverlay < 0.5) return float4(base, 1.0);

        float2 buv = (frag - u.origin) / u.size;
        if (buv.x < 0.0 || buv.y < 0.0 || buv.x > 1.0 || buv.y > 1.0) return float4(base, 1.0);

        float2 px = 1.0 / u.size;
        float d = u.bevel;
        float lod = max(log2(d) - 0.5, 0.0);

        float4 g0 = glass.sample(tri, buv, level(0.0));
        float cov = g0.a * u.opacity;

        // Height field = blurred coverage. Its slope gives the bevel normal.
        float hC = glass.sample(tri, buv, level(lod)).a;
        float hL = glass.sample(tri, buv + float2(-d, 0.0) * px, level(lod)).a;
        float hR = glass.sample(tri, buv + float2( d, 0.0) * px, level(lod)).a;
        float hU = glass.sample(tri, buv + float2(0.0, -d) * px, level(lod)).a;
        float hD = glass.sample(tri, buv + float2(0.0,  d) * px, level(lod)).a;
        float2 grad = float2(hR - hL, hD - hU);          // points toward the inside of a shape
        float gl = length(grad);
        float2 n = gl > 1e-4 ? grad / gl : float2(0.0);
        float edge = smoothstep(0.02, 0.55, gl);

        // Soft shadow cast down-right onto the scene.
        float sh = glass.sample(tri, buv - float2(0.25, 1.1) * d * px, level(lod + 1.6)).a;
        float amb = glass.sample(tri, buv, level(lod + 2.6)).a;
        base *= 1.0 - (0.34 * sh + 0.16 * amb) * (1.0 - g0.a) * u.opacity;

        // Refraction: the bevel bends the view toward the inside, with a little dispersion.
        float2 off = grad * d * 2.6 * (1.0 - 0.55 * hC);
        float2 inv = 1.0 / u.resolution;
        float3 rc;
        rc.r = scene.sample(lin, suv + off * 0.80 * inv).r;
        rc.g = scene.sample(lin, suv + off * 1.00 * inv).g;
        rc.b = scene.sample(lin, suv + off * 1.22 * inv).b;
        if (u.frost > 0.5) {
            float3 acc = rc;
            for (int i = 0; i < 8; i++) {
                float a = float(i) * 2.39996 + 0.7;
                float r = u.frost * sqrt((float(i) + 0.5) / 8.0);
                acc += scene.sample(lin, suv + (off + float2(cos(a), sin(a)) * r) * inv).rgb;
            }
            rc = acc / 9.0;
        }

        float3 tintCol = g0.a > 0.003 ? g0.rgb / g0.a : float3(1.0);
        float3 gc = mix(rc, tintCol, u.tint);
        gc = gc * 1.05 + 0.02;

        // Rim lighting: key light from the top-left, softer fill on the opposite rim.
        float2 L = normalize(float2(0.55, 0.83));
        float key = pow(saturate(dot(n, L)), 1.6);
        float fill = pow(saturate(dot(n, -L)), 2.4);
        float rimBand = edge * (1.0 - smoothstep(0.55, 1.0, hC));
        gc += rimBand * (key * 0.62 + fill * 0.26);
        gc -= rimBand * saturate(dot(n, -L)) * 0.10 * (1.0 - fill);

        // A fine bright line hugging the very edge.
        float hS = glass.sample(tri, buv, level(min(lod, 1.2))).a;
        float lip = g0.a * (1.0 - smoothstep(0.55, 0.98, hS));
        gc += lip * (0.20 + 0.45 * key);

        float3 col = mix(base, gc, cov);
        float4 k = ink.sample(tri, buv, level(0.0)) * u.opacity;
        col = col * (1.0 - k.a) + k.rgb;
        return float4(saturate(col), 1.0);
    }
    """
}
