import ImageIO
import Metal
import MetalKit
import UIKit
import simd

/// Um quadro da cena, igual para os dois olhos.
struct SceneFrame {
    var arena: SceneArena
    var instances: MTLBuffer
    /// modelo, primeira cópia, quantas, transparente, faz sombra
    typealias Group = (model: Range<Int>, first: Int, count: Int, soft: Bool, shadow: Bool)
    typealias Piece = (buffer: MTLBuffer, count: Int, instance: Int, shadow: Bool, soft: Bool, hide: Bool)
    var groups: [Group] = []
    var solids: [Piece] = []
    var people: [Folk] = []
    var look: SceneLook
    /// Do lugar da cena para o mundo, e o contrário.
    var place: simd_float4x4
    var brightness: Float = 1
    /// Mistura com o quarto: quanto do mundo, botão de girar, quanto a pessoa andou.
    var veil = SIMD4<Float>(1, 0, 0, 0)
}

/// Desenha objetos 3D com luz, sombra e profundidade.
final class SceneRenderer {
    private let device: MTLDevice, source: String
    private var mesh: MTLRenderPipelineState?, soft: MTLRenderPipelineState?, back: MTLRenderPipelineState?, veil: MTLRenderPipelineState?, hide: MTLRenderPipelineState?, shadow: MTLRenderPipelineState?, room: MTLRenderPipelineState?, skin: MTLRenderPipelineState?, skinShadow: MTLRenderPipelineState?
    private var folk: [(v: MTLBuffer, i: MTLBuffer, count: Int)] = [], faces: MTLTexture?, dressing = false
    /// O elenco da dança já está na placa de vídeo?
    var dressed: Bool { faces != nil && !folk.isEmpty }
    private var write: MTLDepthStencilState?, read: MTLDepthStencilState?, none: MTLDepthStencilState?
    private var models: MTLBuffer?, textures: MTLTexture?, shadowMap: MTLTexture?
    private var color: MTLTexture?, depth: MTLTexture?
    private var cache: [String: (version: Int, buffer: MTLBuffer, count: Int)] = [:]
    private(set) var ready = false
    /// Foto da vez, para o Pegar foto.
    private(set) var photo: MTLTexture?
    func setPhoto(_ i: UIImage) {
        guard let c = i.cgImage else { return }
        photo = try? MTKTextureLoader(device: device).newTexture(cgImage: c, options: [.SRGB: false, .generateMipmaps: true, .textureUsage: MTLTextureUsage.shaderRead.rawValue, .textureStorageMode: MTLStorageMode.private.rawValue])
    }
    private var loading = false
    static let samples = 4
    /// Jogos que ficam na sala. Os que atravessam a parede (fantasmas, lanternas, banda) não entram.
    static let hidden: Set<Int> = [30, 31, 32, 33, 36, 37, 38, 39, 43, 44, 45, 46, 48]

    init(device: MTLDevice, source: String) { self.device = device; self.source = source }

    static let main = """

    struct SV { float4 p; float4 n; float4 c; float4 u; };
    struct SI { float4 a; float4 b; float4 d; float4 ti; float4 ex; };
    struct SU { float4x4 m; float4 view; float4 lens; float4 veil; };
    struct SO { float4 pos [[position]]; float3 wp; float3 op; float3 wn; float4 c; float4 u [[flat]]; float2 uv; float4 ti [[flat]]; float4 ex [[flat]]; };
    static float3 bend(SV v, SI i, constant float4* S) {
        float4 q = float4(v.p.xyz, 1);
        if (v.u.z > 15.5 && v.u.z < 16.5) { float t = S[2].w; float k = q.y * q.y; q.x += k * 0.16 * sin(t * 0.9 + i.a.w * 1.7 + q.y * 2.2); q.z += k * 0.12 * cos(t * 0.7 + i.d.w * 1.3 + q.y * 1.8); }
        if (v.u.z > 27.5 && v.u.z < 28.5) { float t = S[2].w, m = i.ex.x, y = max(q.y, 0.0), a = atan2(q.z, q.x), d = 0.75 + 0.35 * sin(a * 3.0 + i.ex.z) + 0.2 * sin(a * 7.0 + i.ex.z * 2.0); q.xz *= 1.0 + m * (1.15 * d) * exp(-y * 2.2); q.y *= 1.0 - m * (0.80 - 0.10 * d); q.x += i.ex.y * y * y * sin(t * 6.0 + y * 3.0 + i.ex.z); q.z += i.ex.y * y * y * 0.6 * cos(t * 5.0 + y * 2.0 + i.ex.z); }
        if (v.u.z > 3.5 && v.u.z < 4.5) { float w = q.z + 0.5; q.x += 0.085 * w * w * sin(i.ti.w - w * 3.4); }
        return float3(dot(i.a, q), dot(i.b, q), dot(i.d, q));
    }
    vertex SO sceneVert(uint k [[vertex_id]], uint n [[instance_id]], device const SV* v [[buffer(0)]], device const SI* is [[buffer(1)]], constant SU& u [[buffer(2)]], constant float4* S [[buffer(3)]]) {
        SV a = v[k]; SI i = is[n]; SO o; o.wp = bend(a, i, S); o.op = a.p.xyz;
        float3 cx = float3(i.a.x, i.b.x, i.d.x), cy = float3(i.a.y, i.b.y, i.d.y), cz = float3(i.a.z, i.b.z, i.d.z);
        float3 m = a.n.xyz / max(float3(dot(cx, cx), dot(cy, cy), dot(cz, cz)), 1e-12);
        o.wn = cx * m.x + cy * m.y + cz * m.z; o.c = a.c; o.u = a.u; o.uv = float2(a.u.x, a.u.w); o.ti = i.ti; o.ex = i.ex;
        // uv de verdade só no peixe; nos outros, x = cor fixa e w = sombra de canto
        if ((a.u.z > 3.5 && a.u.z < 4.5) || (a.u.z > 17.5 && a.u.z < 18.5)) o.uv = a.u.xy;
        float3 q = (u.m * float4(o.wp, 1)).xyz; float w = -q.z;
        float2 uv = float2(u.lens.x * q.x + u.lens.z * w, -u.lens.y * q.y + u.lens.w * w);
        float2 p = (uv - u.view.xy * w) / u.view.zw;
        o.pos = float4(p.x * 2 - w, w - p.y * 2, w - 0.04, w);
        return o;
    }
    vertex float4 shadowVert(uint k [[vertex_id]], uint n [[instance_id]], device const SV* v [[buffer(0)]], device const SI* is [[buffer(1)]], constant float4* S [[buffer(3)]]) {
        float4 w = float4(bend(v[k], is[n], S), 1);
        return float4(dot(S[6], w) * 2 - 1, 1 - dot(S[7], w) * 2, dot(S[8], w), 1);
    }
    fragment float4 sceneFrag(SO in [[stage_in]], constant float4* S [[buffer(0)]], texture2d_array<float> tA [[texture(0)]], depth2d<float> tS [[texture(1)]], texture2d<float> tP [[texture(4)]]) {
        if (in.u.z > 24.5 && in.u.z < 25.5) { // foto viva: abre a partir de onde caiu
            if (in.ex.x > 0.5 && (in.c.x > 0.02 || in.c.y > 0.5)) discard_fragment();
            float n = ns3(in.wp * 5.0) * 0.55 + ns3(in.wp * 19.0) * 0.25, d = distance(in.wp, S[15].xyz) * (0.8 + n * 0.5), g = S[15].w - d; if (g < 0) discard_fragment();
            constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge); float3 c = tP.sample(s, in.uv, level(in.c.x * 5.5)).rgb;
            float e = S[15].w > 50 ? 0 : exp(-g * 9.0); return float4(mix(c, float3(0.85, 0.96, 1.0), e * (0.35 + 0.65 * step(0.55, ns3(in.wp * 42.0)))), 1);
        }
        bool fish = (in.u.z > 3.5 && in.u.z < 4.5) || (in.u.z > 17.5 && in.u.z < 18.5);
        float4 u = float4(fish ? in.uv.x : in.u.x, fish ? in.uv.y : in.u.y, in.u.z, fish ? 1.0 : in.uv.y);
        float4 c = scenePixel(in.wp, in.op, normalize(in.wn), in.c, u, in.ti, in.ex, S, tA, tS);
        if (c.a < 0.003) discard_fragment();
        return c;
    }
    struct BO { float4 pos [[position]]; float2 uv; };
    vertex BO backVert(uint i [[vertex_id]], constant SU& u [[buffer(2)]]) { float2 p = float2(float((i << 1) & 2), float(i & 2)); BO o; o.pos = float4(p.x * 2 - 1, 1 - p.y * 2, 1, 1); o.uv = u.view.xy + p * u.view.zw; return o; }
    static float3 rayDir(float2 uv, constant SU& u) { float3 c = float3((uv.x - u.lens.z) / u.lens.x, -(uv.y - u.lens.w) / u.lens.y, -1); return normalize(float3(dot(u.m[0].xyz, c), dot(u.m[1].xyz, c), dot(u.m[2].xyz, c))); }
    fragment float4 backFrag(BO in [[stage_in]], constant float4* S [[buffer(0)]], constant SU& u [[buffer(2)]], texture2d_array<float> tA [[texture(0)]], depth2d<float> tS [[texture(1)]], texture2d<float> y [[texture(2)]], texture2d<float> c [[texture(3)]]) {
        float3 d = rayDir(in.uv, u);
        if (S[1].w > 1.5) return float4(backdrop(d, S[2].w, S, tA, tS), 1);
        if (outside(in.uv)) return float4(0, 0, 0, 1);
        float3 k = rgb(y, c, in.uv);
        if (S[9].w > 0) { float a = dot(d, S[9].xyz); k *= mix(1.0, 0.035 + 1.15 * smoothstep(0.90, 0.985, a), S[9].w); k = mix(k, float3(0.55, 0.0, 0.02), S[10].x * 0.55); }
        return float4(k, 1);
    }
    // a sala medida pelo LiDAR entra só na profundidade: o que está atrás do sofá some
    struct RO { float4 c [[color(0)]]; float z [[depth(any)]]; };
    fragment RO roomFrag(BO in [[stage_in]], texture2d<float> D [[texture(5)]]) {
        RO o; o.c = float4(0); o.z = 1; if (outside(in.uv)) return o;
        float2 s = float2(D.get_width(), D.get_height()), q = in.uv * s - 0.5, f = fract(q); int2 b = int2(floor(q)), m = int2(s) - 1;
        float A = D.read(uint2(clamp(b, int2(0), m))).r, B = D.read(uint2(clamp(b + int2(1, 0), int2(0), m))).r, C = D.read(uint2(clamp(b + int2(0, 1), int2(0), m))).r, E = D.read(uint2(clamp(b + int2(1, 1), int2(0), m))).r;
        float lo = min(min(A, B), min(C, E)), hi = max(max(A, B), max(C, E)); if (lo < 0.05) return o;
        // na beira de um móvel escolhe um lado; no meio, mistura liso
        float d = hi - lo < 0.12 * lo ? mix(mix(A, B, f.x), mix(C, E, f.x), f.y) : (f.y < 0.5 ? (f.x < 0.5 ? A : B) : (f.x < 0.5 ? C : E));
        o.z = 1.0 - 0.04 / (d * 1.02 + 0.05); return o;
    }
    // gente: cada ponto segue até quatro ossos
    struct GV { packed_float3 p; packed_float3 n; float2 u; float l; float g; uchar4 b; uchar4 w; };
    struct GO { float4 pos [[position]]; float3 wp; float3 wn; float2 uv; float l [[flat]]; float g [[flat]]; };
    static float3 bone(GV v, constant float4* B, float4 q) { float3 o = float3(0); float4 w = float4(v.w) / 255.0; for (int i = 0; i < 4; i++) { if (w[i] < 0.001) continue; uint k = uint(v.b[i]) * 3; o += float3(dot(B[k], q), dot(B[k + 1], q), dot(B[k + 2], q)) * w[i]; } return o; }
    vertex GO skinVert(uint k [[vertex_id]], device const GV* v [[buffer(0)]], constant float4* B [[buffer(1)]], constant SU& u [[buffer(2)]]) {
        GV a = v[k]; GO o; o.wp = bone(a, B, float4(float3(a.p), 1)); o.wn = bone(a, B, float4(float3(a.n), 0)); o.uv = a.u; o.l = a.l; o.g = a.g;
        float3 q = (u.m * float4(o.wp, 1)).xyz; float w = -q.z; float2 uv = float2(u.lens.x * q.x + u.lens.z * w, -u.lens.y * q.y + u.lens.w * w); float2 p = (uv - u.view.xy * w) / u.view.zw;
        o.pos = float4(p.x * 2 - w, w - p.y * 2, w - 0.04, w); return o;
    }
    vertex float4 skinShadowVert(uint k [[vertex_id]], device const GV* v [[buffer(0)]], constant float4* B [[buffer(1)]], constant float4* S [[buffer(3)]]) {
        GV a = v[k]; float4 w = float4(bone(a, B, float4(float3(a.p), 1)), 1); return float4(dot(S[6], w) * 2 - 1, 1 - dot(S[7], w) * 2, dot(S[8], w), 1);
    }
    fragment float4 skinFrag(GO in [[stage_in]], constant float4* S [[buffer(0)]], constant float4& gh [[buffer(4)]], texture2d_array<float> tA [[texture(0)]], depth2d<float> tS [[texture(1)]], texture2d_array<float> tG [[texture(6)]]) {
        constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge); float4 c = tG.sample(s, in.uv, uint(in.l + 0.5)); if (c.a < 0.45) discard_fragment();
        return dancerPixel(in.wp, normalize(in.wn), c.rgb / c.a, floor(in.g + 0.5), gh, S, tA, tS);
    }
    fragment float4 veilFrag(BO in [[stage_in]], constant float4* S [[buffer(0)]], constant SU& u [[buffer(2)]], texture2d<float> y [[texture(2)]], texture2d<float> c [[texture(3)]]) {
        float3 d = rayDir(in.uv, u); float a = veil(d, d, u.veil);
        return outside(in.uv) ? float4(0) : float4(rgb(y, c, in.uv) * a, a);
    }
    """

    /// Monta tudo sem travar a tela.
    func prepare(_ done: (() -> Void)? = nil) {
        guard !ready, !loading else { if ready { done?() }; return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let ok = self.build()
            DispatchQueue.main.async { self.loading = false; self.ready = ok; done?() }
        }
    }
    /// Para os testes e as fotos.
    func buildNow() -> Bool { ready = build(); return ready }

    private func build() -> Bool {
        do {
            let lib = try device.makeLibrary(source: source, options: nil)
            func make(_ v: String, _ f: String?, blend: Bool, shadow: Bool = false, hide: Bool = false) throws -> MTLRenderPipelineState {
                let p = MTLRenderPipelineDescriptor()
                p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = f.flatMap { lib.makeFunction(name: $0) }
                p.depthAttachmentPixelFormat = .depth32Float
                if shadow { return try device.makeRenderPipelineState(descriptor: p) }
                p.rasterSampleCount = Self.samples
                let a = p.colorAttachments[0]!
                a.pixelFormat = .bgra8Unorm
                if hide { a.writeMask = [] }
                if blend { a.isBlendingEnabled = true; a.sourceRGBBlendFactor = .one; a.sourceAlphaBlendFactor = .one; a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
                return try device.makeRenderPipelineState(descriptor: p)
            }
            mesh = try make("sceneVert", "sceneFrag", blend: false); soft = try make("sceneVert", "sceneFrag", blend: true)
            back = try make("backVert", "backFrag", blend: false); veil = try make("backVert", "veilFrag", blend: true)
            hide = try make("sceneVert", "sceneFrag", blend: false, hide: true)
            room = try make("backVert", "roomFrag", blend: false, hide: true)
            shadow = try make("shadowVert", nil, blend: false, shadow: true)
            skin = try make("skinVert", "skinFrag", blend: false); skinShadow = try make("skinShadowVert", nil, blend: false, shadow: true)
        } catch { print("ERRO NA CENA: \(error)"); return false }
        func state(_ c: MTLCompareFunction, _ w: Bool) -> MTLDepthStencilState? { let d = MTLDepthStencilDescriptor(); d.depthCompareFunction = c; d.isDepthWriteEnabled = w; return device.makeDepthStencilState(descriptor: d) }
        write = state(.less, true); read = state(.less, false); none = state(.always, false)
        let v = Models.all.vertices
        models = device.makeBuffer(bytes: v, length: v.count * MemoryLayout<SceneVertex>.stride)
        let s = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 1024, height: 1024, mipmapped: false)
        s.usage = [.renderTarget, .shaderRead]; s.storageMode = .private
        shadowMap = device.makeTexture(descriptor: s)
        textures = photos()
        return models != nil && shadowMap != nil && textures != nil
    }
    /// Fotos de areia, grama, pedra, peixe, Terra e a luz da água.
    private func photos() -> MTLTexture? {
        let n = 512, count = 11, d = MTLTextureDescriptor()
        d.textureType = .type2DArray; d.pixelFormat = .rgba8Unorm; d.width = n; d.height = n; d.arrayLength = count; d.mipmapLevelCount = 10; d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d), let q = device.makeCommandQueue(), let c = q.makeCommandBuffer(), let b = c.makeBlitCommandEncoder(),
              let g = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        for i in 0..<count {
            guard let u = Bundle(for: SceneRenderer.self).url(forResource: "tex\(i)", withExtension: "jpg"), let s = CGImageSourceCreateWithURL(u as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("ERRO: falta a imagem \(i)"); return nil }
            g.draw(im, in: CGRect(x: 0, y: 0, width: n, height: n))
            t.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, slice: i, withBytes: g.data!, bytesPerRow: n * 4, bytesPerImage: n * n * 4)
        }
        b.generateMipmaps(for: t); b.endEncoding(); c.commit(); c.waitUntilCompleted()
        return t
    }

    /// Leva os dançarinos para a placa de vídeo, sem travar a tela.
    func dress(now: Bool = false) {
        guard !dressed, !dressing, let c = Cast.shared else { return }
        dressing = true
        func work() {
            let n = 1024, count = c.avatars.count * 3, d = MTLTextureDescriptor()
            d.textureType = .type2DArray; d.pixelFormat = .rgba8Unorm; d.width = n; d.height = n; d.arrayLength = count; d.mipmapLevelCount = 11; d.usage = .shaderRead
            var out: [(v: MTLBuffer, i: MTLBuffer, count: Int)] = []
            for a in c.avatars { let v = a.vertices.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }, i = a.index.withUnsafeBytes { device.makeBuffer(bytes: $0.baseAddress!, length: $0.count) }; if let v, let i { out.append((v, i, a.triangles * 3)) } }
            guard out.count == c.avatars.count, let t = device.makeTexture(descriptor: d), let q = device.makeCommandQueue(), let m = q.makeCommandBuffer(), let b = m.makeBlitCommandEncoder(),
                  let g = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { DispatchQueue.main.async { self.dressing = false }; return }
            g.interpolationQuality = .high
            for k in 0..<count {
                guard let u = Bundle(for: SceneRenderer.self).url(forResource: "gente\(k)", withExtension: k % 3 == 2 ? "png" : "jpg"), let s = CGImageSourceCreateWithURL(u as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(s, 0, nil) else { print("ERRO: falta a roupa \(k)"); continue }
                let r = CGRect(x: 0, y: 0, width: n, height: n); g.clear(r); g.draw(im, in: r)
                t.replace(region: MTLRegionMake2D(0, 0, n, n), mipmapLevel: 0, slice: k, withBytes: g.data!, bytesPerRow: n * 4, bytesPerImage: n * n * 4)
            }
            b.generateMipmaps(for: t); b.endEncoding(); m.commit(); m.waitUntilCompleted()
            if now { folk = out; faces = t; dressing = false } else { DispatchQueue.main.async { self.folk = out; self.faces = t; self.dressing = false } }
        }
        if now { work() } else { DispatchQueue.global(qos: .userInitiated).async { work() } }
    }
    /// Tira da placa de vídeo quando a dança fecha.
    func undress() { folk = []; faces = nil }

    /// Junta as coisas do quadro. eye = olho no lugar da cena.
    func frame(_ g: SceneArena, eye: P3, place: simd_float4x4) -> SceneFrame? {
        let root = g.root, all = g.items(eye: eye), e = root.into(eye)
        var list: [Inst] = [], groups: [SceneFrame.Group] = []
        list.reserveCapacity(all.count + 4)
        var by = [[Item]](repeating: [], count: Shape.allCases.count * 2), late: [(Float, Item)] = []
        for i in all { if i.soft { late.append((simd_length_squared(i.p - e), i)) } else { by[i.shape.rawValue * 2 + (i.shadow ? 0 : 1)].append(i) } }
        for (k, part) in by.enumerated() where !part.isEmpty { groups.append((Models.all.ranges[k / 2], list.count, part.count, false, k % 2 == 0)); for i in part { list.append(Inst(i, root)) } }
        late.sort { $0.0 > $1.0 }
        for (_, i) in late {
            let r = Models.all.ranges[i.shape.rawValue]
            if let l = groups.last, l.3, l.0 == r { groups[groups.count - 1].2 += 1 } else { groups.append((r, list.count, 1, true, false)) }
            list.append(Inst(i, root))
        }
        var solids: [SceneFrame.Piece] = []
        var fresh = 0
        for s in g.solids {
            // o chão da faxina entra aos poucos: fazer tudo num quadro só travava a tela
            if s.key.hasPrefix("sujo"), cache[s.key]?.version != s.version { fresh += 1 }
            let late = s.key.hasPrefix("sujo") && fresh > 5
            if !late, cache[s.key]?.version != s.version { let v = s.vertices(); guard !v.isEmpty, let b = device.makeBuffer(bytes: v, length: v.count * MemoryLayout<SceneVertex>.stride) else { continue }; cache[s.key] = (s.version, b, v.count) }
            guard let c = cache[s.key] else { continue }
            solids.append((c.buffer, c.count, list.count, s.shadow, s.soft, s.hide)); list.append(Inst(Item(shape: .box, p: P3(0, 0, 0), tint: s.tint, ext: s.ext), s.place ?? root))
        }
        // criação apagada não fica ocupando memória
        if g is CreatorGame, cache.count > 80 { let live = Set(g.solids.map(\.key)); for k in cache.keys where k.hasPrefix("cria") && !live.contains(k) { cache[k] = nil } }
        if list.isEmpty { list.append(Inst(Item(shape: .box, p: P3(0, -99, 0)), Root())) }
        guard let b = device.makeBuffer(bytes: list, length: list.count * MemoryLayout<Inst>.stride) else { return nil }
        return SceneFrame(arena: g, instances: b, groups: groups, solids: solids, people: dressed ? g.people : [], look: g.look, place: place)
    }

    private func draw(_ e: MTLRenderCommandEncoder, _ f: SceneFrame, soft s: Bool, shadow: Bool) {
        let size = MemoryLayout<Inst>.stride
        e.setVertexBuffer(f.instances, offset: 0, index: 1)
        for x in f.solids where x.soft == s && !x.hide && (!shadow || x.shadow) { e.setVertexBuffer(x.buffer, offset: 0, index: 0); e.setVertexBufferOffset(x.instance * size, index: 1); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: x.count) }
        e.setVertexBuffer(models, offset: 0, index: 0)
        for g in f.groups where g.soft == s && (!shadow || g.shadow) && !g.model.isEmpty { e.setVertexBufferOffset(g.first * size, index: 1); e.drawPrimitives(type: .triangle, vertexStart: g.model.lowerBound, vertexCount: g.model.count, instanceCount: g.count) }
    }
    private func drawPeople(_ e: MTLRenderCommandEncoder, _ f: SceneFrame, shadow: Bool) {
        guard !f.people.isEmpty, let p = shadow ? skinShadow : skin, let faces else { return }
        e.setRenderPipelineState(p); e.setDepthStencilState(write); if !shadow { e.setFragmentTexture(faces, index: 6) }
        for q in f.people where q.avatar < folk.count && (!shadow || q.ghost.w == 0) {
            let m = folk[q.avatar]; var gh = q.ghost
            e.setVertexBuffer(m.v, offset: 0, index: 0); e.setVertexBytes(q.bones, length: MemoryLayout<SIMD4<Float>>.stride * q.bones.count, index: 1)
            if !shadow { e.setFragmentBytes(&gh, length: 16, index: 4) }
            e.drawIndexedPrimitives(type: .triangle, indexCount: m.count, indexType: .uint16, indexBuffer: m.i, indexBufferOffset: 0)
        }
    }
    /// Sombra: uma vez por quadro, serve para os dois olhos.
    func shadows(_ cmd: MTLCommandBuffer, _ f: SceneFrame) {
        guard ready, f.look.shadow > 0, let shadow, let shadowMap else { return }
        let d = MTLRenderPassDescriptor()
        d.depthAttachment.texture = shadowMap; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .store
        guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
        let S = f.look.pack(eye: P3(0, 0, 0), time: f.arena.time, forward: P3(0, 0, -1))
        e.setRenderPipelineState(shadow); e.setDepthStencilState(write); e.setDepthClipMode(.clamp)
        e.setVertexBytes(S, length: MemoryLayout<SIMD4<Float>>.stride * S.count, index: 3)
        draw(e, f, soft: false, shadow: true); drawPeople(e, f, shadow: true)
        e.endEncoding()
    }
    /// camera = eixos e lugar deste olho no mundo; data = retângulo da vista e lente.
    func render(_ cmd: MTLCommandBuffer, to target: MTLTexture, _ f: SceneFrame, view m: simd_float4x4, data: [SIMD4<Float>], y: MTLTexture, c: MTLTexture, room far: MTLTexture? = nil) {
        guard ready, let mesh, let soft, let back, let veil, let textures, let shadowMap else { return }
        if color?.width != target.width || color?.height != target.height {
            func make(_ p: MTLPixelFormat) -> MTLTexture? {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: p, width: target.width, height: target.height, mipmapped: false)
                d.textureType = .type2DMultisample; d.sampleCount = Self.samples; d.usage = .renderTarget
                #if targetEnvironment(simulator)
                d.storageMode = .private
                #else
                d.storageMode = .memoryless
                #endif
                return device.makeTexture(descriptor: d)
            }
            color = make(.bgra8Unorm); depth = make(.depth32Float)
        }
        let d = MTLRenderPassDescriptor()
        d.colorAttachments[0].texture = color; d.colorAttachments[0].resolveTexture = target; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].storeAction = .multisampleResolve
        d.depthAttachment.texture = depth; d.depthAttachment.loadAction = .clear; d.depthAttachment.clearDepth = 1; d.depthAttachment.storeAction = .dontCare
        guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
        // olho no lugar da cena: -Rᵀt
        let r = simd_float3x3(P3(m.columns.0.x, m.columns.0.y, m.columns.0.z), P3(m.columns.1.x, m.columns.1.y, m.columns.1.z), P3(m.columns.2.x, m.columns.2.y, m.columns.2.z)).transpose
        let t = P3(m.columns.3.x, m.columns.3.y, m.columns.3.z), eye = -(r * t), forward = -(r * P3(0, 0, 1))
        let S = f.look.pack(eye: eye, time: f.arena.time, forward: forward, brightness: f.brightness), stride = MemoryLayout<SIMD4<Float>>.stride
        let u: [SIMD4<Float>] = [m.columns.0, m.columns.1, m.columns.2, m.columns.3, data[0], data[1], f.veil]
        e.setVertexBytes(u, length: stride * u.count, index: 2); e.setFragmentBytes(u, length: stride * u.count, index: 2)
        e.setVertexBytes(S, length: stride * S.count, index: 3); e.setFragmentBytes(S, length: stride * S.count, index: 0)
        e.setFragmentTexture(textures, index: 0); e.setFragmentTexture(shadowMap, index: 1); e.setFragmentTexture(y, index: 2); e.setFragmentTexture(c, index: 3); e.setFragmentTexture(photo ?? y, index: 4)
        e.setRenderPipelineState(back); e.setDepthStencilState(none)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let room, let far, f.look.kind < 1.5, Self.hidden.contains(Int(f.arena.id)) {
            e.setRenderPipelineState(room); e.setDepthStencilState(write); e.setFragmentTexture(far, index: 5)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        // os móveis lidos só entram na profundidade: escondem, mas não aparecem
        if let hide, f.solids.contains(where: \.hide) {
            e.setRenderPipelineState(hide); e.setDepthStencilState(write); e.setVertexBuffer(f.instances, offset: 0, index: 1)
            for x in f.solids where x.hide { e.setVertexBuffer(x.buffer, offset: 0, index: 0); e.setVertexBufferOffset(x.instance * MemoryLayout<Inst>.stride, index: 1); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: x.count) }
        }
        e.setRenderPipelineState(mesh); e.setDepthStencilState(write); draw(e, f, soft: false, shadow: false); drawPeople(e, f, shadow: false)
        e.setRenderPipelineState(soft); e.setDepthStencilState(read); draw(e, f, soft: true, shadow: false)
        if f.look.kind > 1.5, f.veil.x < 0.999 || f.veil.y > 0.001 || f.veil.z > 1.1 {
            e.setRenderPipelineState(veil); e.setDepthStencilState(none)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        e.endEncoding()
    }
}

/// A montanha-russa do fundo do mar, com o mar de verdade.
struct RideSea: SceneArena {
    let id: Float = 40
    let ride: RideGame
    var floor: Float { get { ride.floor } set {} }
    var wall: Float { get { 2.4 } set {} }
    var events: [String] { get { [] } set {} }
    var time: Float { ride.time }
    var score: (left: String, right: String, message: String) { ("", "", "") }
    mutating func update(dt: Float, eye: P3, hands: [GameHand]) {}
    private static func convert(_ m: [MeshVertex]) -> [SceneVertex] {
        var o: [SceneVertex] = []; o.reserveCapacity(m.count)
        for i in stride(from: 0, to: m.count - 2, by: 3) {
            let p = (0..<3).map { P3(m[i + $0].position.x, m[i + $0].position.y, m[i + $0].position.z) }, n = simd_cross(p[1] - p[0], p[2] - p[0]), l = simd_length(n)
            for k in 0..<3 { o.append(SceneVertex(p: SIMD4(p[k], 1), n: SIMD4(l > 1e-9 ? n / l : P3(0, 1, 0), 0), c: SIMD4(P3(m[i + k].color.x, m[i + k].color.y, m[i + k].color.z), 0.3), u: SIMD4(1, 0, 0, 1))) }
        }
        return o
    }
    /// O trilho é o chão da conta: a pessoa é que anda.
    var solids: [Solid] {
        let r = ride
        return SeaScene.ride.solids + [Solid(key: "trilhomar", version: 1, vertices: { Self.convert(r.track.mesh(kind: 5, floor: 0).vertices) }), Solid(key: "carromar", version: 1, vertices: { Self.convert(Track.cart(kind: 5, seat: RideGame.seat)) }, place: Root(p: r.place - r.axes.y * 0.17, tilt: simd_quatf(simd_float3x3(r.axes.x, r.axes.y, r.axes.z)).normalized))]
    }
    func items(eye: P3) -> [Item] { SeaScene.ride.items(eye: eye, time: ride.time) }
    var look: SceneLook { SeaScene.ride.look(center: ride.place - ride.axes.z * 9 - P3(0, 3, 0)) }
}
