import AppKit
import MetalKit

/// Values the renderer needs every frame, snapshotted from Settings.
struct RenderParams {
    var speed: Double = 1
    var intensity: Float = 0.7
    var grain: Float = 1
    var brightness: Float = 1
    var nightDim = false

    init() {}
    init(_ s: Settings) {
        speed = s.speed
        intensity = Float(s.intensity)
        grain = Float(s.grain)
        brightness = Float(s.brightness)
        nightDim = s.nightDim
    }
}

/// Draws the current artwork shader, cross-fading when it or its colourway changes.
final class SceneRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let cache: ShaderCache

    var params = RenderParams()
    /// Called on the main thread once per rendered frame.
    var onFrame: (() -> Void)?

    private struct Layer { let scene: SceneDescriptor; let colorway: Colorway; let state: MTLRenderPipelineState }
    private var current: Layer?
    private var previous: Layer?
    private var fadeStart: CFTimeInterval = 0
    private var fadeDuration: CFTimeInterval = 1.2
    private var pendingKey: String?
    private var time: Double
    private var last: CFTimeInterval = 0
    private let seed = Float.random(in: 0..<1)

    init?(device: MTLDevice) {
        guard let q = device.makeCommandQueue() else { return nil }
        self.device = device
        queue = q
        cache = ShaderCache(device: device)
        time = Double.random(in: 0..<900)
        super.init()
    }

    /// Cross-fades to `scene` in `colorway` once its shader is ready.
    func show(_ scene: SceneDescriptor, colorway: Colorway) {
        let key = scene.id + "/" + colorway.name
        if let c = current, pendingKey == nil, c.scene.id + "/" + c.colorway.name == key { return }
        if pendingKey == key { return }
        pendingKey = key
        cache.prepare(scene) { [weak self] state in
            guard let self, self.pendingKey == key else { return }
            self.pendingKey = nil
            guard let state else { return }
            self.fadeDuration = self.current == nil ? 1.2 : (self.current?.scene.id == scene.id ? 1.0 : 2.2)
            self.previous = self.current
            self.current = Layer(scene: scene, colorway: colorway, state: state)
            self.fadeStart = CACurrentMediaTime()
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = last == 0 ? 0 : min(now - last, 0.1)
        last = now
        time += dt * params.speed
        onFrame?()

        guard let rpd = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let cmd = queue.makeCommandBuffer() else { return }
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }

        var u = SceneUniforms()
        u.resolution = SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height))
        u.time = Float(time)
        u.intensity = params.intensity
        u.seed = seed
        let comps = Calendar.current.dateComponents([.hour, .minute, .second], from: Date())
        u.dayTime = Float((comps.hour ?? 12) * 3600 + (comps.minute ?? 0) * 60 + (comps.second ?? 0)) / 86400
        var dim = params.brightness
        if params.nightDim, let h = comps.hour, h >= 22 || h < 7 { dim *= 0.5 }
        u.dim = dim

        let fade = Float(min(max((now - fadeStart) / fadeDuration, 0), 1))
        let eased = fade * fade * (3 - 2 * fade)
        if let prev = previous {
            if fade < 1 { encode(prev, fade: 1, base: u, into: enc) } else { previous = nil }
        }
        if let cur = current { encode(cur, fade: eased, base: u, into: enc) }

        enc.endEncoding()
        cmd.present(drawable)
        cmd.commit()
    }

    private func encode(_ layer: Layer, fade: Float, base: SceneUniforms, into enc: MTLRenderCommandEncoder) {
        var u = base
        u.fade = fade
        u.grain = min(layer.scene.grain * params.grain, 1.5)
        u.apply(layer.colorway)
        enc.setRenderPipelineState(layer.state)
        enc.setFragmentBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}
