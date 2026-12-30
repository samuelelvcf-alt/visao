import ARKit
import Metal
import QuartzCore
import UIKit

final class MetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metal: CAMetalLayer { layer as! CAMetalLayer }
}

/// Desenha a câmera no fundo e, por cima das janelas, o recorte da mão de verdade.
/// Malha desenhada por cima do cenário (trilho, riscos de luz).
struct MeshDraw {
    var buffer: MTLBuffer
    var range: Range<Int>
    /// Do lugar da malha para a câmera.
    var matrix: simd_float4x4
    /// Olho no lugar da malha.
    var eye: SIMD3<Float>
    var fog = SIMD4<Float>(0, 0, 0, 0)
    /// Cenário que pode esconder a malha (-1 = nenhum) e altura do chão.
    var land: Float = -1
    var ground: Float = 0
}

final class CameraRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let background: MTLRenderPipelineState
    private let cutout: MTLRenderPipelineState
    private let bones: MTLRenderPipelineState
    private let world: MTLRenderPipelineState
    /// Uma experiência por vez, montada só quando é aberta.
    private var arenas: [Int: (full: MTLRenderPipelineState, mesh: MTLRenderPipelineState)] = [:]
    private var building = Set<Int>()
    private let source: String
    let scene: SceneRenderer
    private let demo: (y: MTLTexture, c: MTLTexture)?
    /// Nitidez dos mundos: baixa sozinha se a placa de vídeo não der conta.
    private(set) var quality: CGFloat = 1
    private static let levels: [CGFloat] = [0.5, 0.62, 0.78, 1, 1.25]
    private var level = 3
    /// Dormindo, poupa a placa de vídeo para o iPhone esquentar menos.
    var saving = false { didSet { if saving, level > 2 { level = 2; quality = Self.levels[2]; counted = 0 } } }
    private var average = 0.0, counted = 0, changedAt = 0.0
    private var inFlight = 0
    /// Falso quando a placa de vídeo ainda está ocupada: melhor pular um quadro do que travar.
    var isReady: Bool { inFlight < 2 }

    private func measured(_ ms: Double) {
        average = counted == 0 ? ms : average + (ms - average) * 0.08
        counted += 1
        let now = CACurrentMediaTime()
        guard counted > 30, now - changedAt > 1.5 else { return }
        let old = level
        if average > 13, level > 0 { level -= 1 } else if level < (saving ? 2 : Self.levels.count - 1), now - changedAt > 6 {
            let r = Double(Self.levels[level + 1] / Self.levels[level])
            if average * r * r < 9.5 { level += 1 }
        }
        if level != old { quality = Self.levels[level]; changedAt = now; counted = 0 }
    }
    private var cache: CVMetalTextureCache?
    #if !targetEnvironment(simulator)
    private let matte: ARMatteGenerator
    #endif

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct V { float4 pos [[position]]; float2 uv; };
    struct Rect { float4 rect; };
    vertex V vert(uint i [[vertex_id]], constant Rect& u [[buffer(0)]]) {
        float2 p = float2(float((i << 1) & 2), float(i & 2));
        V o; o.pos = float4(p.x * 2 - 1, 1 - p.y * 2, 0, 1);
        o.uv = u.rect.xy + p * u.rect.zw;
        return o;
    }
    static float3 rgb(texture2d<float> y, texture2d<float> c, float2 uv) {
        constexpr sampler s(filter::linear, address::clamp_to_edge);
        float Y = y.sample(s, uv).r; float2 C = c.sample(s, uv).rg - 0.5;
        return saturate(float3(Y + 1.402 * C.y, Y - 0.3441 * C.x - 0.7141 * C.y, Y + 1.772 * C.x));
    }
    static bool outside(float2 uv) { return any(uv < 0) || any(uv > 1); }
    fragment float4 bg(V in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]], constant float& dim [[buffer(1)]]) {
        if (outside(in.uv)) return float4(0, 0, 0, 1);
        return float4(rgb(y, c, in.uv) * dim, 1);
    }
    fragment float4 hand(V in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]],
                         texture2d<float> a [[texture(2)]], texture2d<float> z [[texture(3)]], constant float4* H [[buffer(1)]]) {
        if (outside(in.uv)) return float4(0);
        constexpr sampler l(filter::linear, address::clamp_to_edge);
        constexpr sampler n(filter::nearest, address::clamp_to_edge);
        float d = z.sample(n, in.uv).r;
        // só o que está perto (a mão); gente mais longe no quarto fica atrás das janelas
        // alisa a borda e acha a distância até ela, para o contorno sair fino e inteiro
        float k = 0, all = 0; float2 st = float2(H[4].y, 1) * 0.0042;
        for (int r = 0; r < 3; r++) for (int i = 0; i < (r == 0 ? 1 : 8); i++) {
            float t = 0.7853982 * float(i) + 0.39 * float(r), w = r == 0 ? 1.0 : (r == 1 ? 0.8 : 0.45);
            k += w * a.sample(l, in.uv + float2(cos(t), sin(t)) * st * float(r)).r; all += w;
        }
        k /= all;
        float slope = length(float2(dfdx(k), dfdy(k)));
        float line = H[4].x * step(0.006, slope) * (1 - smoothstep(0.8, 1.9, abs((k - 0.5) / max(slope, 0.006) - 0.6)));
        k = smoothstep(0.35, 0.60, k);
        // e só em volta das mãos que o app encontrou, para não entrar pedaço do quarto
        float near = 0;
        for (int i = 0; i < 2; i++) {
            float4 s = H[i * 2]; float4 q = H[i * 2 + 1];
            if (q.y < 0.01) continue;
            float2 pa = (in.uv - s.xy) * float2(q.z, 1); float2 ba = (s.zw - s.xy) * float2(q.z, 1);
            float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
            near = max(near, q.y * (1 - smoothstep(abs(q.w), abs(q.w) + 0.2, d)) * (1 - smoothstep(q.x * 0.85, q.x * 1.15, length(pa - ba * h))));
        }
        k *= near; line *= near * 0.90;
        return float4(mix(rgb(y, c, in.uv) * k, float3(0.97, 0.98, 1.0), line), max(k, line));
    }
    // recorte pelos ossos da mão: bem mais barato que o recorte da Apple
    fragment float4 bones(V in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]], constant float4* B [[buffer(1)]]) {
        if (outside(in.uv)) return float4(0);
        // B[0]: 1 = fora do quarto (mão escura e transparente), 1 = com contorno, proporção
        float2 s = float2(B[0].z, 1); int at = 1; float3 sum = 0; float all = 0; float px = max(fwidth(in.uv.y), 1e-5);
        float3 real = rgb(y, c, in.uv);
        for (int h = 0; h < 2; h++) {
            float4 box = B[at]; int n = int(B[at + 1].x); float force = B[at + 1].y; at += 2;
            float sd = 9, arm = 0;
            if (metal::all(in.uv > box.xy) && metal::all(in.uv < box.zw)) for (int i = 0; i < n; i++) {
                float4 q = B[at + i * 2]; float4 g = B[at + i * 2 + 1];
                float2 pa = (in.uv - q.xy) * s, ba = (q.zw - q.xy) * s;
                float h2 = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-7), 0.0, 1.0);
                float r = mix(g.x, g.y, h2), d = length(pa - ba * h2) - r;
                if (d < sd) arm = g.z * h2;
                // junta os pedaços sem quina
                float w = r * 0.45, m = clamp(0.5 + 0.5 * (sd - d) / w, 0.0, 1.0);
                sd = mix(sd, d, m) - w * m * (1 - m);
            }
            float k = force * (1 - smoothstep(-px, px, sd)), fade = 1 - smoothstep(0.25, 0.95, arm);
            float3 col = real; float a = k;
            if (B[0].x > 0.5) { float in2 = saturate(-sd / (px * 26.0)); col = mix(float3(0.30, 0.33, 0.38), float3(0.085, 0.095, 0.12), sqrt(in2)); a = k * 0.72 * fade; }
            float line = B[0].y * force * fade * (1 - smoothstep(px * 0.7, px * 1.7, abs(sd + px * 0.6)));
            float glow = B[0].y * force * fade * 0.22 * exp(-abs(sd) / (px * 6.0)) * step(sd, 0.0);
            col = mix(col * a, float3(0.96, 0.98, 1.0), saturate(line * 0.92 + glow)); a = max(a, saturate(line * 0.92 + glow));
            sum = sum * (1 - a) + col; all = all * (1 - a) + a;
            at += n * 2;
        }
        return float4(sum, all);
    }
    typedef float2 vec2; typedef float3 vec3; typedef float4 vec4;
    #define UA , constant vec4* U
    #define UP , U
    #define CA , texture2d<float> yT, texture2d<float> cT
    #define CP , yT, cT
    #define CAM(p) rgb(yT, cT, p)
    #define atan2_ atan2
    static float mod_(float a, float b) { return a - b * floor(a / b); }
    """
    /// Fotos e sombra, para as cenas com objetos.
    private static let sceneHead = """

    constexpr sampler ws(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(4));
    constexpr sampler cs(filter::linear, address::clamp_to_edge, compare_func::less_equal);
    #define TA , constant vec4* S, texture2d_array<float> tA, depth2d<float> tS
    #define TP , S, tA, tS
    #define TEX(p, l) tA.sample(ws, p, uint(l))
    #define TEXL(p, l) tA.sample(ws, p, uint(l), level(0))
    #define SHD(p) tS.sample_compare(cs, (p).xy, (p).z)
    """
    private static let worldMain = """

    fragment float4 worldFrag(V in [[stage_in]], constant vec4* U [[buffer(0)]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]]) {
        return worldPixel(in.uv, U, y, c);
    }
    """

    private static let arenaMain = """

    fragment vec4 arenaFrag(V in [[stage_in]], constant vec4* U [[buffer(0)]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]]) {
        return arenaPixel(in.uv, U, y, c);
    }
    struct MV { float4 p; float4 t; float4 c; };
    struct MU { float4x4 m; float4 eye; float4 view; float4 lens; float4 fog; float4 land; };
    struct MO { float4 pos [[position]]; float4 c; float side; float kind; };
    vertex MO meshVert(uint i [[vertex_id]], device const MV* v [[buffer(0)]], constant MU& u [[buffer(1)]]) {
        MV a = v[i]; float3 p = a.p.xyz; MO o; o.side = 0; o.kind = a.t.w; o.c = a.c;
        if (a.t.w > 0.5) { float3 s = cross(a.t.xyz, p - u.eye.xyz); p += s / max(length(s), 1e-5) * a.p.w; o.side = sign(a.p.w); }
        float3 q = (u.m * float4(p, 1)).xyz; float w = -q.z;
        float2 uv = float2(u.lens.x * q.x + u.lens.z * w, -u.lens.y * q.y + u.lens.w * w);
        float2 n = (uv - u.view.xy * w) / u.view.zw;
        o.pos = float4(n.x * 2 - w, w - n.y * 2, w - 0.05, w);
        float d = length(p - u.eye.xyz);
        o.c.rgb = mix(o.c.rgb, u.fog.rgb, 1 - exp(-d * u.fog.w));
    #if ARENA == 19
        // atrás de uma montanha, o trilho some
        if (u.land.x > -0.5 && a.t.w < 0.5 && d > 14) { float hide = 0; float3 b = p + float3(0, 1.0, 0); for (int k = 1; k < 14; k++) { float3 e = mix(u.eye.xyz, b, float(k) / 14.0); hide = max(hide, smoothstep(0.2, 1.4, landH(e.xz, u.land.x) - e.y - u.land.y)); } o.c.a *= 1 - hide; }
    #endif
        return o;
    }
    fragment float4 meshFrag(MO in [[stage_in]]) {
        if (in.kind < 0.5) return float4(in.c.rgb * in.c.a, in.c.a);
        float e = abs(in.side), core = smoothstep(0.62, 0.25, e), glow = (1 - e) * (1 - e);
        float3 c = in.c.rgb * (0.9 * glow + 0.9 * core) + float3(0.55) * core * core;
        return float4(c * in.c.a, saturate(core + glow * 0.5) * in.c.a * 0.75);
    }
    """

    /// Monta a experiência sem travar a tela.
    func prepare(_ id: Int, done: (() -> Void)? = nil) {
        guard arenas[id] == nil, !building.contains(id) else { if arenas[id] != nil { done?() }; return }
        building.insert(id)
        let d = device, code = source
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let o = Self.arena(d, code, id)
            DispatchQueue.main.async { self?.building.remove(id); if let o { self?.arenas[id] = o }; done?() }
        }
    }
    static func arena(_ d: MTLDevice, _ code: String, _ id: Int) -> (full: MTLRenderPipelineState, mesh: MTLRenderPipelineState)? {
        do {
            let o = MTLCompileOptions()
            o.preprocessorMacros = ["ARENA": NSNumber(value: id)]
            let lib = try d.makeLibrary(source: code, options: o)
            func make(_ v: String, _ f: String, blend: Bool) throws -> MTLRenderPipelineState {
                let p = MTLRenderPipelineDescriptor()
                p.vertexFunction = lib.makeFunction(name: v)
                p.fragmentFunction = lib.makeFunction(name: f)
                let a = p.colorAttachments[0]!
                a.pixelFormat = .bgra8Unorm
                if blend {
                    a.isBlendingEnabled = true
                    a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one
                    a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                }
                return try d.makeRenderPipelineState(descriptor: p)
            }
            return (try make("vert", "arenaFrag", blend: false), try make("meshVert", "meshFrag", blend: true))
        } catch { print("ERRO NA EXPERIENCIA \(id): \(error)"); return nil }
    }
    func has(_ id: Int) -> Bool { arenas[id] != nil }
    /// Só para os testes.
    func build(_ id: Int) -> Bool { arenas[id] = Self.arena(device, source, id); return arenas[id] != nil }

    init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(),
              let file = Bundle(for: CameraRenderer.self).url(forResource: "World", withExtension: "txt"),
              let code = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        let lib: MTLLibrary
        do { lib = try d.makeLibrary(source: Self.shader + "\n" + code + Self.worldMain, options: nil) } catch {
            print("ERRO NO DESENHO: \(error)")
            return nil
        }
        device = d; queue = q
        let extra = Bundle(for: CameraRenderer.self).url(forResource: "Arena", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        source = Self.shader + "\n" + code + "\n" + extra + Self.arenaMain
        let real = Bundle(for: CameraRenderer.self).url(forResource: "Scene", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        scene = SceneRenderer(device: d, source: Self.shader + "\n" + code + Self.sceneHead + "\n" + real + SceneRenderer.main)
        func pipeline(_ f: String) -> MTLRenderPipelineState? {
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: "vert")
            p.fragmentFunction = lib.makeFunction(name: f)
            p.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try? d.makeRenderPipelineState(descriptor: p)
        }
        guard let b = pipeline("bg"), let c = pipeline("hand"), let o = pipeline("bones"), let w = pipeline("worldFrag") else { return nil }
        background = b; cutout = c; bones = o; world = w
        demo = Self.fakeRoom(d)
        CVMetalTextureCacheCreate(nil, nil, d, nil, &cache)
        #if !targetEnvironment(simulator)
        matte = ARMatteGenerator(device: d, matteResolution: .half)
        #endif
    }

    func configure(_ v: MetalView, opaque: Bool) {
        v.metal.device = device
        v.metal.pixelFormat = .bgra8Unorm
        v.metal.isOpaque = opaque
        v.metal.presentsWithTransaction = true
        v.metal.framebufferOnly = true
        v.isOpaque = opaque
        v.isUserInteractionEnabled = false
    }

    private func texture(_ b: CVPixelBuffer, _ plane: Int, _ f: MTLPixelFormat) -> CVMetalTexture? {
        guard let cache else { return nil }
        var t: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, b, nil, f, CVPixelBufferGetWidthOfPlane(b, plane),
                                                  CVPixelBufferGetHeightOfPlane(b, plane), plane, &t)
        return t
    }

    /// Quarto de mentira para o simulador, que não tem câmera.
    private static func fakeRoom(_ d: MTLDevice) -> (y: MTLTexture, c: MTLTexture)? {
        let w = 1024, h = 768
        guard let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
        for (r, v) in [(CGRect(x: 0, y: 0, width: 1024, height: 768), 0.68), (CGRect(x: 0, y: 0, width: 1024, height: 210), 0.45), (CGRect(x: 90, y: 190, width: 190, height: 400), 0.28),
                       (CGRect(x: 408, y: 418, width: 284, height: 224), 1.0), (CGRect(x: 420, y: 430, width: 260, height: 200), 0.86), (CGRect(x: 640, y: 130, width: 340, height: 170), 0.32)] {
            g.setFillColor(gray: v, alpha: 1); g.fill(r)
        }
        func tex(_ f: MTLPixelFormat, _ w: Int, _ h: Int, _ p: UnsafeRawPointer, _ row: Int) -> MTLTexture? {
            let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            guard let x = d.makeTexture(descriptor: t) else { return nil }
            x.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: p, bytesPerRow: row)
            return x
        }
        guard let p = g.data, let y = tex(.r8Unorm, w, h, p, w), let c = tex(.rg8Unorm, 1, 1, [UInt8(118), 136], 2) else { return nil }
        return (y, c)
    }

    struct Eye {
        var arena = 0
        var meshes: [MeshDraw] = []
        var bg: MetalView
        var hand: MetalView
        /// Onde cai a imagem da câmera e onde cai o recorte da mão, em pontos.
        var camera: CGRect
        var cutout: CGRect
        /// Dados do mundo para este olho; vazio = só a câmera.
        var world: [SIMD4<Float>]
        /// Cena com objetos, e do lugar dela para este olho.
        var scene: (frame: SceneFrame, view: simd_float4x4)?
    }

    /// hands = até duas mãos: [ponta e braço na imagem, (raio, força, proporção, 0)] para cada uma.
    func draw(_ frame: ARFrame?, eyes: [Eye], hands: [SIMD4<Float>], pieces: [SIMD4<Float>] = [], outline: Bool = false, dim: Float = 1) {
        let showHand = hands.count == 4 && (hands[1].y > 0.01 || hands[3].y > 0.01)
        guard let cmd = queue.makeCommandBuffer() else { return }
        let y: MTLTexture, c: MTLTexture
        var keep: [CVMetalTexture] = [], far: MTLTexture?
        if let img = frame?.capturedImage {
            guard let ty = texture(img, 0, .r8Unorm), let tc = texture(img, 1, .rg8Unorm),
                  let a = CVMetalTextureGetTexture(ty), let b = CVMetalTextureGetTexture(tc) else { return }
            y = a; c = b; keep = [ty, tc]
            if eyes.first?.scene != nil, let m = frame?.sceneDepth?.depthMap, let t = texture(m, 0, .r32Float) { far = CVMetalTextureGetTexture(t); keep.append(t) }
        } else {
            guard let demo else { return }
            y = demo.y; c = demo.c
        }
        var alpha: MTLTexture?, depth: MTLTexture?
        #if !targetEnvironment(simulator)
        if pieces.isEmpty, showHand, let frame, frame.segmentationBuffer != nil, frame.estimatedDepthData != nil {
            alpha = matte.generateMatte(from: frame, commandBuffer: cmd)
            depth = matte.generateDilatedDepth(from: frame, commandBuffer: cmd)
        }
        #endif
        var drawables: [CAMetalDrawable] = []
        func pass(_ v: MetalView, _ p: MTLRenderPipelineState, _ r: CGRect, _ tex: [MTLTexture], _ data: [SIMD4<Float>], _ scale: CGFloat, meshes: [MeshDraw] = [], line: MTLRenderPipelineState? = nil) {
            let b = v.bounds.size
            guard b.width > 0, b.height > 0, r.width > 0, r.height > 0 else { return }
            let want = CGSize(width: (b.width * scale).rounded(), height: (b.height * scale).rounded())
            if v.metal.drawableSize != want { v.metal.drawableSize = want }
            guard let dr = v.metal.nextDrawable() else { return }
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = dr.texture
            d.colorAttachments[0].loadAction = .clear
            d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            d.colorAttachments[0].storeAction = .store
            guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
            var u = SIMD4<Float>(Float(-r.minX / r.width), Float(-r.minY / r.height), Float(b.width / r.width), Float(b.height / r.height))
            if !data.isEmpty { u = SIMD4(0, 0, 1, 1) }
            e.setRenderPipelineState(p)
            e.setVertexBytes(&u, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            if !data.isEmpty { e.setFragmentBytes(data, length: MemoryLayout<SIMD4<Float>>.stride * data.count, index: 0) }
            var light = dim
            if p === background { e.setFragmentBytes(&light, length: 4, index: 1) }
            if p === bones { e.setFragmentBytes(pieces, length: MemoryLayout<SIMD4<Float>>.stride * pieces.count, index: 1) }
            if p === cutout { let h = hands + [SIMD4(outline ? 1 : 0, Float(y.height) / Float(max(1, y.width)), 0, 0)]; e.setFragmentBytes(h, length: MemoryLayout<SIMD4<Float>>.stride * h.count, index: 1) }
            for (i, t) in tex.enumerated() { e.setFragmentTexture(t, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if let line, !meshes.isEmpty {
                e.setRenderPipelineState(line)
                for m in meshes where !m.range.isEmpty {
                    let u: [SIMD4<Float>] = [m.matrix.columns.0, m.matrix.columns.1, m.matrix.columns.2, m.matrix.columns.3, SIMD4(m.eye, 0), data[0], data[1], m.fog, SIMD4(m.land, m.ground, 0, 0)]
                    e.setVertexBytes(u, length: MemoryLayout<SIMD4<Float>>.stride * u.count, index: 1)
                    e.setVertexBuffer(m.buffer, offset: 0, index: 0)
                    e.drawPrimitives(type: .triangle, vertexStart: m.range.lowerBound, vertexCount: m.range.count)
                }
            }
            e.endEncoding()
            drawables.append(dr)
        }
        let sharp: CGFloat = Settings.shared.economy ? 1.5 : 2
        let heavy = eyes.contains { !$0.world.isEmpty }
        if let s = eyes.first?.scene { scene.shadows(cmd, s.frame) }
        for v in eyes {
            let show = arenas[v.arena]
            if let s = v.scene {
                let b = v.bg.bounds.size, k = min(sharp, (Lidar.here && !Settings.shared.economy ? 1.9 : 1.5) * min(1, quality)), want = CGSize(width: (b.width * k).rounded(), height: (b.height * k).rounded())
                if b.width > 0, b.height > 0 {
                    if v.bg.metal.drawableSize != want { v.bg.metal.drawableSize = want }
                    if let dr = v.bg.metal.nextDrawable() { scene.render(cmd, to: dr.texture, s.frame, view: s.view, data: v.world, y: y, c: c, room: far); drawables.append(dr) }
                }
            } else { pass(v.bg, v.world.isEmpty ? background : (show?.full ?? world), v.camera, [y, c], v.world, v.world.isEmpty ? sharp : quality, meshes: v.meshes, line: show?.mesh) }
            if !pieces.isEmpty {
                v.hand.isHidden = false
                pass(v.hand, bones, v.cutout, [y, c], [], sharp)
            } else if let alpha, let depth {
                v.hand.isHidden = false
                pass(v.hand, cutout, v.cutout, [y, c, alpha, depth], [], sharp)
            } else { v.hand.isHidden = true }
        }
        cmd.addCompletedHandler { [weak self] b in
            _ = keep // segura as texturas até a placa de vídeo terminar
            let ms = (b.gpuEndTime - b.gpuStartTime) * 1000
            DispatchQueue.main.async {
                guard let self else { return }
                self.inFlight -= 1
                if heavy && ms > 0 { self.measured(ms) }
            }
        }
        inFlight += 1
        cmd.commit()
        cmd.waitUntilScheduled()
        drawables.forEach { $0.present() }
    }
}
