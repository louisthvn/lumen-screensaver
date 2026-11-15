import AppKit
import Metal

// lumen-render — renders a scene with the real glass clock overlay to PNG files, offscreen.
// Also the quickest way to check that a scene shader compiles.
//
//   lumen-render <sceneID|all> [--scenes DIR] [--out DIR] [--name NAME] [--time S] [--size WxH] [--scale N]
//       [--palette ID] [--intensity 0..1] [--clock FACE_ID|all|none] [--clock-size 0..1]
//       [--position center|top|bottomLeft|…] [--material clear|frosted] [--tint white|palette|warm]
//       [--12h] [--no-seconds] [--font rounded|thin|system|mono|serif] [--at HH:MM:SS[.fff]]
//       [--widgets date,battery,quote,world] [--message TEXT] [--no-panel]

var args = Array(CommandLine.arguments.dropFirst())
func opt(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]
    args.removeSubrange(i...i + 1)
    return v
}
func flag(_ name: String) -> Bool {
    guard let i = args.firstIndex(of: name) else { return false }
    args.remove(at: i)
    return true
}
func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(1)
}

let scenesDir = opt("--scenes") ?? "Resources/Scenes"
let outDir = opt("--out") ?? "."
let nameOverride = opt("--name")
let time = Float(opt("--time") ?? "20") ?? 20
let sizeStr = opt("--size") ?? "1280x720"
let scale = CGFloat(Double(opt("--scale") ?? "1") ?? 1)
let paletteID = opt("--palette")
let intensity = Float(opt("--intensity") ?? "0.7") ?? 0.7
let clockArg = opt("--clock") ?? "none"
let atArg = opt("--at")

let suite = "lumen.render.\(getpid())"
let defaults = UserDefaults(suiteName: suite)!
defaults.removePersistentDomain(forName: suite)
let settings = Settings(defaults: defaults)
settings.clockSize = Double(opt("--clock-size") ?? "0.5") ?? 0.5
if let p = opt("--position"), let v = Settings.ClockPosition(rawValue: p) { settings.clockPosition = v }
if let m = opt("--material"), let v = Settings.Material(rawValue: m) { settings.clockMaterial = v }
if let m = opt("--tint"), let v = Settings.ClockTint(rawValue: m) { settings.clockTint = v }
if let f = opt("--font"), let v = Settings.FontStyle(rawValue: f) { settings.fontStyle = v }
settings.use24h = !flag("--12h")
settings.showSeconds = !flag("--no-seconds")
settings.widgetPanel = !flag("--no-panel")
let widgets = Set((opt("--widgets") ?? "").split(separator: ",").map(String.init))
settings.showDate = widgets.contains("date")
settings.showBattery = widgets.contains("battery")
settings.showQuote = widgets.contains("quote")
settings.showWorldClocks = widgets.contains("world")
settings.message = opt("--message") ?? ""
if let paletteID { settings.paletteID = paletteID }

guard let target = args.first else {
    fail("usage: lumen-render <sceneID|all> [--scenes DIR] [--out DIR] [--name NAME] [--time S] [--size WxH] [--scale N] [--palette ID] [--intensity X] [--clock FACE|all|none] [--clock-size X] [--position P] [--material clear|frosted] [--tint T] [--12h] [--no-seconds] [--font STYLE] [--at HH:MM:SS[.fff]] [--widgets date,battery,quote,world] [--message TEXT] [--no-panel]")
}
let dims = sizeStr.split(separator: "x").compactMap { Int($0) }
guard dims.count == 2 else { fail("bad --size") }
let W = Int(CGFloat(dims[0]) * scale), H = Int(CGFloat(dims[1]) * scale)

SceneLibrary.directoryOverride = URL(fileURLWithPath: scenesDir)
let scenes = target == "all" ? SceneLibrary.all : SceneLibrary.all.filter { $0.id == target }
guard !scenes.isEmpty else {
    fail("no scene '\(target)' in \(scenesDir). Available: \(SceneLibrary.all.map(\.id).joined(separator: ", "))")
}
guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { fail("no Metal device") }
let cache = ShaderCache(device: device)
let compositor: GlassCompositor
do { compositor = try GlassCompositor(device: device) } catch { fail("COMPOSITOR SHADER ERROR:\n\(error)") }
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

var clockDate = Date()
if let atArg {
    let parts = atArg.split(separator: ":").compactMap { Double($0) }
    if parts.count >= 2 {
        let s = parts.count > 2 ? parts[2] : 0
        let base = Calendar.current.date(bySettingHour: Int(parts[0]), minute: Int(parts[1]), second: Int(s), of: Date()) ?? Date()
        clockDate = base.addingTimeInterval(s - s.rounded(.down))
    }
}

func makeTarget() -> MTLTexture {
    let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
    td.usage = [.renderTarget, .shaderRead]
    td.storageMode = .shared
    return device.makeTexture(descriptor: td)!
}
func pass(_ tex: MTLTexture) -> MTLRenderPassDescriptor {
    let rpd = MTLRenderPassDescriptor()
    rpd.colorAttachments[0].texture = tex
    rpd.colorAttachments[0].loadAction = .clear
    rpd.colorAttachments[0].storeAction = .store
    rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    return rpd
}

func render(_ scene: SceneDescriptor, faceID: String) throws -> CGImage {
    let state = try cache.compile(scene)
    let palette = Palette.named(paletteID ?? scene.palette)
    let sceneTex = makeTarget(), outTex = makeTarget()
    let cmd = queue.makeCommandBuffer()!
    let enc = cmd.makeRenderCommandEncoder(descriptor: pass(sceneTex))!
    var u = SceneUniforms()
    u.resolution = SIMD2(Float(W), Float(H))
    u.time = time
    u.intensity = intensity
    u.seed = 0.37
    u.apply(palette)
    enc.setRenderPipelineState(state)
    enc.setFragmentBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    enc.endEncoding()

    settings.clockFaceID = faceID
    let overlay = OverlayRenderer(settings: settings, device: device)
    overlay.now = { clockDate }
    overlay.allowDrift = false
    overlay.scenePalette = palette
    overlay.viewSize = CGSize(width: CGFloat(W) / scale, height: CGFloat(H) / scale)
    overlay.scale = scale
    overlay.reload()
    let frame = overlay.tick(drawableScale: scale)
    if let frame, let blit = cmd.makeBlitCommandEncoder() {
        blit.generateMipmaps(for: frame.glass)
        blit.endEncoding()
    }
    let fin = cmd.makeRenderCommandEncoder(descriptor: pass(outTex))!
    compositor.encode(into: fin, scene: sceneTex, overlay: frame, resolution: SIMD2(Float(W), Float(H)))
    fin.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()

    var bytes = [UInt8](repeating: 0, count: W * H * 4)
    outTex.getBytes(&bytes, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
    let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
    let provider = CGDataProvider(data: Data(bytes) as CFData)!
    return CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: provider,
                   decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
}

func save(_ image: CGImage, _ name: String) {
    let rep = NSBitmapImageRep(cgImage: image)
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name + ".png")
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
    print("wrote \(url.path)")
}

var faceIDs = [clockArg]
if clockArg == "all" { faceIDs = ClockRegistry.all.map(\.id) }
else if clockArg != "none", !ClockRegistry.all.contains(where: { $0.id == clockArg }) {
    fail("no clock face '\(clockArg)'. Available: \(ClockRegistry.all.map(\.id).joined(separator: ", "))")
}

var failed = false
for scene in scenes {
    for id in faceIDs {
        do {
            let img = try render(scene, faceID: id)
            let auto = id == "none" ? scene.id : "\(scene.id)-\(id)"
            save(img, (scenes.count == 1 && faceIDs.count == 1 ? nameOverride : nil) ?? auto)
        } catch {
            failed = true
            FileHandle.standardError.write("SHADER ERROR in \(scene.id).msl:\n\(error)\n".data(using: .utf8)!)
        }
    }
}
defaults.removePersistentDomain(forName: suite)
exit(failed ? 1 : 0)
