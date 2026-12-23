import ARKit
import Metal
import QuartzCore
import UIKit

final class MetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metal: CAMetalLayer { layer as! CAMetalLayer }
}

/// Desenha a câmera no fundo e, por cima das janelas, o recorte da mão de verdade.
final class CameraRenderer {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let background: MTLRenderPipelineState
    private let cutout: MTLRenderPipelineState
    private var cache: CVMetalTextureCache?
    #if !targetEnvironment(simulator)
    private let matte: ARMatteGenerator
    #endif

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct V { float4 pos [[position]]; float2 uv; };
    struct U { float4 rect; };
    vertex V vert(uint i [[vertex_id]], constant U& u [[buffer(0)]]) {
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
    fragment float4 bg(V in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]]) {
        if (outside(in.uv)) return float4(0, 0, 0, 1);
        return float4(rgb(y, c, in.uv), 1);
    }
    fragment float4 hand(V in [[stage_in]], texture2d<float> y [[texture(0)]], texture2d<float> c [[texture(1)]],
                         texture2d<float> a [[texture(2)]], texture2d<float> z [[texture(3)]]) {
        if (outside(in.uv)) return float4(0);
        constexpr sampler l(filter::linear, address::clamp_to_edge);
        constexpr sampler n(filter::nearest, address::clamp_to_edge);
        float d = z.sample(n, in.uv).r;
        // só o que está perto (a mão); gente mais longe no quarto fica atrás das janelas
        float k = a.sample(l, in.uv).r * (1 - smoothstep(0.95, 1.15, d));
        return float4(rgb(y, c, in.uv) * k, k);
    }
    """

    init?() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(),
              let lib = try? d.makeLibrary(source: Self.shader, options: nil) else { return nil }
        device = d; queue = q
        func pipeline(_ f: String) -> MTLRenderPipelineState? {
            let p = MTLRenderPipelineDescriptor()
            p.vertexFunction = lib.makeFunction(name: "vert")
            p.fragmentFunction = lib.makeFunction(name: f)
            p.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try? d.makeRenderPipelineState(descriptor: p)
        }
        guard let b = pipeline("bg"), let c = pipeline("hand") else { return nil }
        background = b; cutout = c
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

    /// views: fundo, camada da mão e o retângulo da imagem dentro de cada vista (em pontos).
    func draw(_ frame: ARFrame, views: [(bg: MetalView, hand: MetalView, image: CGRect)], showHand: Bool) {
        let img = frame.capturedImage
        guard let ty = texture(img, 0, .r8Unorm), let tc = texture(img, 1, .rg8Unorm),
              let y = CVMetalTextureGetTexture(ty), let c = CVMetalTextureGetTexture(tc),
              let cmd = queue.makeCommandBuffer() else { return }
        var alpha: MTLTexture?, depth: MTLTexture?
        #if !targetEnvironment(simulator)
        if showHand, frame.segmentationBuffer != nil, frame.estimatedDepthData != nil {
            alpha = matte.generateMatte(from: frame, commandBuffer: cmd)
            depth = matte.generateDilatedDepth(from: frame, commandBuffer: cmd)
        }
        #endif
        var drawables: [CAMetalDrawable] = []
        func pass(_ v: MetalView, _ p: MTLRenderPipelineState, _ r: CGRect, _ tex: [MTLTexture]) {
            let b = v.bounds.size
            guard b.width > 0, b.height > 0, r.width > 0, r.height > 0, let dr = v.metal.nextDrawable() else { return }
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = dr.texture
            d.colorAttachments[0].loadAction = .clear
            d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            d.colorAttachments[0].storeAction = .store
            guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
            var u = SIMD4<Float>(Float(-r.minX / r.width), Float(-r.minY / r.height), Float(b.width / r.width), Float(b.height / r.height))
            e.setRenderPipelineState(p)
            e.setVertexBytes(&u, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
            for (i, t) in tex.enumerated() { e.setFragmentTexture(t, index: i) }
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
            drawables.append(dr)
        }
        for v in views {
            pass(v.bg, background, v.image, [y, c])
            if let alpha, let depth {
                v.hand.isHidden = false
                pass(v.hand, cutout, v.image, [y, c, alpha, depth])
            } else { v.hand.isHidden = true }
        }
        // segura as texturas até a placa de vídeo terminar
        cmd.addCompletedHandler { _ in _ = (ty, tc) }
        cmd.commit()
        cmd.waitUntilScheduled()
        drawables.forEach { $0.present() }
    }
}
