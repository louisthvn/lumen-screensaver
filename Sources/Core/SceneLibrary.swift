import Foundation
import Metal

/// A scene is one Metal fragment shader stored as Resources/Scenes/<id>.msl.
/// Metadata lives in leading comment lines:  // name: …  // blurb: …  // palette: …  // order: …
/// One colour scheme for an artwork: four shader colours plus the text colour that reads on it.
struct Colorway {
    let name: String
    let a: SIMD4<Float>
    let b: SIMD4<Float>
    let c: SIMD4<Float>
    let d: SIMD4<Float>
    /// Colour for type drawn over the artwork.
    let ink: SIMD4<Float>
    /// true = dark artwork (light type, dark glass); false = light artwork.
    let dark: Bool

    static func rgb(_ hex: UInt32) -> SIMD4<Float> {
        SIMD4(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255, Float(hex & 0xFF) / 255, 1)
    }
    static let fallback = Colorway(name: "Default", a: rgb(0x04081C), b: rgb(0x1D4BFF), c: rgb(0x4CC9FF),
                                   d: rgb(0xE8D9FF), ink: rgb(0xFFFFFF), dark: true)

    /// Parses "Name, A, B, C, D, INK, dark|light" (hex without #).
    init?(line: String) {
        let f = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard f.count >= 7 else { return nil }
        let hex = f[1...5].compactMap { UInt32($0.replacingOccurrences(of: "#", with: ""), radix: 16) }
        guard hex.count == 5 else { return nil }
        self.init(name: f[0], a: Colorway.rgb(hex[0]), b: Colorway.rgb(hex[1]), c: Colorway.rgb(hex[2]),
                  d: Colorway.rgb(hex[3]), ink: Colorway.rgb(hex[4]), dark: f[6].lowercased() != "light")
    }
    init(name: String, a: SIMD4<Float>, b: SIMD4<Float>, c: SIMD4<Float>, d: SIMD4<Float>, ink: SIMD4<Float>, dark: Bool) {
        self.name = name; self.a = a; self.b = b; self.c = c; self.d = d; self.ink = ink; self.dark = dark
    }
}

/// An artwork is one Metal fragment shader stored as Resources/Scenes/<id>.msl.
/// Metadata lives in leading comment lines:
///   // name: …   // blurb: …   // order: …   // grain: 0..1
///   // colorway: Name, A, B, C, D, INK, dark|light      (one line per colourway, first = default)
struct SceneDescriptor {
    let id: String
    let name: String
    let blurb: String
    let order: Int
    /// Default film-grain strength for this artwork, 0…1.
    let grain: Float
    let colorways: [Colorway]
    let source: String

    func colorway(_ index: Int) -> Colorway {
        colorways.isEmpty ? .fallback : colorways[min(max(index, 0), colorways.count - 1)]
    }
}

private final class BundleAnchor {}

enum SceneLibrary {
    /// Set before first use of `all` to load scenes from somewhere other than the bundle.
    static var directoryOverride: URL?

    static let all: [SceneDescriptor] = load()

    static func scene(id: String) -> SceneDescriptor? { all.first { $0.id == id } }

    static func load() -> [SceneDescriptor] {
        let dir = directoryOverride
            ?? Bundle(for: BundleAnchor.self).resourceURL?.appendingPathComponent("Scenes")
        guard let dir,
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        var out: [SceneDescriptor] = []
        for url in files where url.pathExtension == "msl" {
            guard let src = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let id = url.deletingPathExtension().lastPathComponent
            var meta: [String: String] = [:]
            var ways: [Colorway] = []
            for line in src.split(separator: "\n", omittingEmptySubsequences: false).prefix(24) {
                let t = line.trimmingCharacters(in: .whitespaces)
                guard t.hasPrefix("//") else { continue }
                let body = t.dropFirst(2)
                guard let colon = body.firstIndex(of: ":") else { continue }
                let key = body[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = body[body.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                if key == "colorway" { if let w = Colorway(line: value) { ways.append(w) } }
                else { meta[key] = value }
            }
            out.append(SceneDescriptor(
                id: id,
                name: meta["name"] ?? id.capitalized,
                blurb: meta["blurb"] ?? "",
                order: Int(meta["order"] ?? "") ?? 100,
                grain: Float(meta["grain"] ?? "") ?? 0.5,
                colorways: ways,
                source: src))
        }
        return out.sorted { ($0.order, $0.name) < ($1.order, $1.name) }
    }

    static func fullSource(for scene: SceneDescriptor) -> String {
        header + "\n#line 1\n" + scene.source + "\n" + footer
    }

    static let header = """
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4 colorA;      // darkest background tone
        float4 colorB;      // primary
        float4 colorC;      // secondary / brighter
        float4 colorD;      // highlight
        float2 resolution;  // pixels
        float time;         // seconds, already scaled by the user's speed
        float intensity;    // 0..1 user "energy" slider
        float fade;
        float dim;
        float seed;         // random 0..1, fixed per launch
        float dayTime;      // local time of day, 0..1 (0.5 = noon)
        float vignette;
        float grain;       // 0..1 film grain strength (applied for you after scene())
        float pad0;
        float pad1;
    };

    struct VOut { float4 pos [[position]]; };

    vertex VOut lumen_vertex(uint vid [[vertex_id]]) {
        float2 p = float2((vid << 1) & 2, vid & 2);
        VOut o;
        o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
        return o;
    }

    #define PI 3.14159265358979
    #define TAU 6.28318530717959

    static inline float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
    static inline float hash21(float2 p) {
        float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }
    static inline float2 hash22(float2 p) {
        float3 p3 = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973));
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.xx + p3.yz) * p3.zy);
    }
    // Smooth value noise, 0..1
    static inline float vnoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        float a = hash21(i), b = hash21(i + float2(1, 0)), c = hash21(i + float2(0, 1)), d = hash21(i + float2(1, 1));
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
    }
    // 5-octave fractal noise, roughly 0..1
    static inline float fbm(float2 p) {
        float v = 0.0, a = 0.5;
        for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.02 + float2(13.7, 7.1); a *= 0.5; }
        return v;
    }
    static inline float2x2 rot2(float a) { float s = sin(a), c = cos(a); return float2x2(float2(c, s), float2(-s, c)); }
    // GLSL-style mod (always positive for positive y)
    static inline float gmod(float x, float y) { return x - y * floor(x / y); }
    static inline float2 gmod(float2 x, float y) { return x - y * floor(x / y); }
    // Walks colorA -> colorB -> colorC -> colorD as t goes 0 -> 1
    static inline float3 palette(float t, Uniforms u) {
        t = saturate(t) * 3.0;
        float3 c = mix(u.colorA.rgb, u.colorB.rgb, saturate(t));
        c = mix(c, u.colorC.rgb, saturate(t - 1.0));
        c = mix(c, u.colorD.rgb, saturate(t - 2.0));
        return c;
    }
    """

    static let footer = """
    fragment float4 lumen_fragment(VOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 frag = float2(in.pos.x, u.resolution.y - in.pos.y);
        float2 uv = frag / u.resolution;
        float2 p = (frag - 0.5 * u.resolution) / u.resolution.y;
        float3 c = max(scene(uv, p, u.time, u), float3(0.0));
        // Film grain: fixed in place, two scales, so it reads as paper texture rather than video noise.
        float n = hash21(frag) * 0.65 + hash21(floor(frag * 0.5) + 19.0) * 0.35;
        c += (n - 0.5) * (1.5 / 255.0 + u.grain * 0.17);
        c *= u.dim;
        return float4(saturate(c), u.fade);
    }
    """
}

struct SceneUniforms {
    var colorA = SIMD4<Float>(0, 0, 0, 1)
    var colorB = SIMD4<Float>(0, 0, 0, 1)
    var colorC = SIMD4<Float>(0, 0, 0, 1)
    var colorD = SIMD4<Float>(0, 0, 0, 1)
    var resolution = SIMD2<Float>(1, 1)
    var time: Float = 0
    var intensity: Float = 0.7
    var fade: Float = 1
    var dim: Float = 1
    var seed: Float = 0
    var dayTime: Float = 0.5
    var vignette: Float = 1
    var grain: Float = 0
    var pad0: Float = 0
    var pad1: Float = 0

    mutating func apply(_ w: Colorway) {
        colorA = w.a; colorB = w.b; colorC = w.c; colorD = w.d
    }
}

/// Compiles scene shaders at runtime (no Metal toolchain needed at build time) and caches them.
final class ShaderCache {
    let device: MTLDevice
    private var states: [String: MTLRenderPipelineState] = [:]
    private let lock = NSLock()
    private let work = DispatchQueue(label: "lumen.shader-compile", qos: .userInitiated)

    init(device: MTLDevice) { self.device = device }

    func compile(_ scene: SceneDescriptor) throws -> MTLRenderPipelineState {
        lock.lock()
        if let s = states[scene.id] { lock.unlock(); return s }
        lock.unlock()

        let lib = try device.makeLibrary(source: SceneLibrary.fullSource(for: scene), options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name: "lumen_vertex")
        desc.fragmentFunction = lib.makeFunction(name: "lumen_fragment")
        let att = desc.colorAttachments[0]!
        att.pixelFormat = .bgra8Unorm
        att.isBlendingEnabled = true
        att.sourceRGBBlendFactor = .sourceAlpha
        att.destinationRGBBlendFactor = .oneMinusSourceAlpha
        att.sourceAlphaBlendFactor = .one
        att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        let state = try device.makeRenderPipelineState(descriptor: desc)

        lock.lock(); states[scene.id] = state; lock.unlock()
        return state
    }

    /// Compiles off the main thread; completion runs on main.
    func prepare(_ scene: SceneDescriptor, completion: @escaping (MTLRenderPipelineState?) -> Void) {
        work.async {
            let state: MTLRenderPipelineState?
            do { state = try self.compile(scene) } catch {
                NSLog("Lumen: scene '%@' failed to compile: %@", scene.id, "\(error)")
                state = nil
            }
            DispatchQueue.main.async { completion(state) }
        }
    }
}
