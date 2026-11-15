import AppKit
import Metal

// lumen-render — renders an artwork shader to a PNG, offscreen. The quickest way to check a shader.
//   lumen-render <sceneID|all> [--scenes DIR] [--out DIR] [--name NAME] [--time S] [--size WxH]
//                [--colorway N] [--intensity 0..1] [--grain 0..1]
var args = Array(CommandLine.arguments.dropFirst())
func opt(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...i + 1); return v
}
func fail(_ msg: String) -> Never { FileHandle.standardError.write((msg + "\n").data(using: .utf8)!); exit(1) }

let scenesDir = opt("--scenes") ?? "Resources/Scenes"
let outDir = opt("--out") ?? "."
let nameOverride = opt("--name")
let time = Float(opt("--time") ?? "20") ?? 20
let sizeStr = opt("--size") ?? "1280x720"
let colorway = Int(opt("--colorway") ?? "0") ?? 0
let intensity = Float(opt("--intensity") ?? "0.7") ?? 0.7
let grainArg = opt("--grain").flatMap { Float($0) }
guard let target = args.first else {
    fail("usage: lumen-render <sceneID|all> [--scenes DIR] [--out DIR] [--name NAME] [--time S] [--size WxH] [--colorway N] [--intensity X] [--grain X]")
}
let dims = sizeStr.split(separator: "x").compactMap { Int($0) }
guard dims.count == 2 else { fail("bad --size") }
let W = dims[0], H = dims[1]

SceneLibrary.directoryOverride = URL(fileURLWithPath: scenesDir)
let scenes = target == "all" ? SceneLibrary.all : SceneLibrary.all.filter { $0.id == target }
guard !scenes.isEmpty else { fail("no scene '\(target)' in \(scenesDir). Available: \(SceneLibrary.all.map(\.id).joined(separator: ", "))") }
guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { fail("no Metal device") }
let cache = ShaderCache(device: device)
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

var failed = false
for scene in scenes {
    do {
        if scene.colorways.isEmpty { FileHandle.standardError.write("warning: \(scene.id).msl has no valid '// colorway:' line\n".data(using: .utf8)!) }
        let state = try cache.compile(scene)
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
        let tex = device.makeTexture(descriptor: td)!
        let rpd = MTLRenderPassDescriptor()
        rpd.colorAttachments[0].texture = tex
        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].storeAction = .store
        let cmd = queue.makeCommandBuffer()!
        let enc = cmd.makeRenderCommandEncoder(descriptor: rpd)!
        var u = SceneUniforms()
        u.resolution = SIMD2(Float(W), Float(H))
        u.time = time; u.intensity = intensity; u.seed = 0.37
        u.grain = grainArg ?? scene.grain
        u.apply(scene.colorway(colorway))
        enc.setRenderPipelineState(state)
        enc.setFragmentBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding(); cmd.commit(); cmd.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: W * H * 4)
        tex.getBytes(&bytes, bytesPerRow: W * 4, from: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0)
        let info = CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)
        let img = CGImage(width: W, height: H, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: W * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info,
                          provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
                          shouldInterpolate: false, intent: .defaultIntent)!
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(((scenes.count == 1 ? nameOverride : nil) ?? scene.id) + ".png")
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: url)
        print("wrote \(url.path)  [colorway: \(scene.colorway(colorway).name)]")
    } catch {
        failed = true
        FileHandle.standardError.write("SHADER ERROR in \(scene.id).msl:\n\(error)\n".data(using: .utf8)!)
    }
}
exit(failed ? 1 : 0)
