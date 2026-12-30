import AVFoundation
import CoreImage
import Photos
import ReplayKit
import UIKit

/// Formato do vídeo gravado.
enum RecShape: Int, CaseIterable {
    case wide, square, tall
    var name: String { ["Deitado", "Quadrado", "Em pé"][rawValue] }
    var size: CGSize { [CGSize(width: 1920, height: 1080), CGSize(width: 1080, height: 1080), CGSize(width: 1080, height: 1920)][rawValue] }
    /// Pedaço da tela que vira vídeo. No óculos, só o olho esquerdo; na mão, a tela sem as beiradas.
    func crop(_ s: CGSize, vr: Bool) -> CGRect {
        let w = vr ? s.width / 2 : s.width, a = size.width / size.height
        let c = w / s.height > a ? CGSize(width: s.height * a, height: s.height) : CGSize(width: w, height: w / a)
        return CGRect(x: (w - c.width) / 2, y: (s.height - c.height) / 2, width: c.width, height: c.height)
    }
}

/// Escreve o vídeo: recorta cada quadro e guarda o som do app e a voz.
final class ClipWriter {
    private let queue = DispatchQueue(label: "gravar", qos: .userInitiated), ci = CIContext(options: [.cacheIntermediates: false])
    private let writer: AVAssetWriter, video: AVAssetWriterInput, pool: AVAssetWriterInputPixelBufferAdaptor, app: AVAssetWriterInput, mic: AVAssetWriterInput?
    private let shape: RecShape, raw: URL
    private var start: CMTime?, last = CMTime.zero, closed = false, busy = 0
    private let lock = NSLock()
    private var inGlasses = false
    var vr: Bool { get { lock.lock(); defer { lock.unlock() }; return inGlasses } set { lock.lock(); inGlasses = newValue; lock.unlock() } }
    private(set) var frames = 0

    init(shape: RecShape, mic hasMic: Bool, vr: Bool) throws {
        self.shape = shape; inGlasses = vr
        raw = FileManager.default.temporaryDirectory.appendingPathComponent("bruto-\(UUID().uuidString).mov")
        writer = try AVAssetWriter(outputURL: raw, fileType: .mov)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: shape.size.width, AVVideoHeightKey: shape.size.height,
                                                                      AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000, AVVideoExpectedSourceFrameRateKey: 30, AVVideoMaxKeyFrameIntervalKey: 60]])
        video.expectsMediaDataInRealTime = true
        pool = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: shape.size.width, kCVPixelBufferHeightKey as String: shape.size.height, kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]])
        func sound(_ n: Int) -> AVAssetWriterInput { let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: n, AVEncoderBitRateKey: n * 96000]); i.expectsMediaDataInRealTime = true; return i }
        app = sound(2); mic = hasMic ? sound(1) : nil
        writer.add(video); writer.add(app); if let m = mic { writer.add(m) }
        // se o app cair no meio, o que já foi gravado ainda abre
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }

    func frame(_ s: CMSampleBuffer) {
        guard CMSampleBufferDataIsReady(s), let b = CMSampleBufferGetImageBuffer(s) else { return }
        let t = CMSampleBufferGetPresentationTimeStamp(s), turn = (CMGetAttachment(s, key: RPVideoSampleOrientationKey as CFString, attachmentModeOut: nil) as? NSNumber).flatMap { CGImagePropertyOrientation(rawValue: $0.uint32Value) }
        // se a gravação não der conta, pula quadro em vez de juntar memória
        lock.lock(); let full = busy > 2; if !full { busy += 1 }; lock.unlock()
        if full { return }
        queue.async { [weak self] in
            guard let self else { return }
            defer { self.lock.lock(); self.busy -= 1; self.lock.unlock() }
            self.put(b, t, turn)
        }
    }
    private func put(_ b: CVPixelBuffer, _ t: CMTime, _ turn: CGImagePropertyOrientation?) {
        guard !closed, writer.status == .writing else { return }
        if start == nil { writer.startSession(atSourceTime: t); start = t } else if (t - last).seconds < 1 / 31.0 { return }
        guard video.isReadyForMoreMediaData, let p = pool.pixelBufferPool else { return }
        var o: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, p, &o)
        guard let o else { return }
        var i = CIImage(cvPixelBuffer: b)
        // o app está sempre deitado; se a imagem vier em pé, vira
        if i.extent.width < i.extent.height { i = i.oriented(turn ?? .left) }
        i = i.transformed(by: CGAffineTransform(translationX: -i.extent.minX, y: -i.extent.minY))
        let c = shape.crop(i.extent.size, vr: vr), k = shape.size.width / c.width
        i = i.clampedToExtent().transformed(by: CGAffineTransform(translationX: -c.minX, y: -c.minY).concatenating(CGAffineTransform(scaleX: k, y: shape.size.height / c.height)))
        ci.render(i, to: o, bounds: CGRect(origin: .zero, size: shape.size), colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        if pool.append(o, withPresentationTime: t) { last = t; frames += 1 }
    }
    func sound(_ s: CMSampleBuffer, voice: Bool) {
        guard CMSampleBufferDataIsReady(s), CMSampleBufferGetNumSamples(s) > 0 else { return }
        queue.async { [weak self] in
            guard let self, !self.closed, self.writer.status == .writing, let a = self.start, CMSampleBufferGetPresentationTimeStamp(s) >= a, let i = voice ? self.mic : self.app, i.isReadyForMoreMediaData else { return }
            i.append(s)
        }
    }
    /// Fecha, junta os dois sons em um só e devolve o arquivo pronto.
    func finish(_ done: @escaping (URL?) -> Void) {
        queue.async { [self] in
            guard !closed else { return }
            closed = true
            guard start != nil, frames > 0 else { writer.cancelWriting(); done(nil); return }
            video.markAsFinished(); app.markAsFinished(); mic?.markAsFinished()
            writer.finishWriting { [self] in
                guard writer.status == .completed else { done(nil); return }
                Self.join(raw) { u in
                    if let u { try? FileManager.default.removeItem(at: self.raw); done(u) } else { done(self.raw) }
                }
            }
        }
    }
    /// Uma faixa de som só: WhatsApp e Instagram tocam apenas a primeira.
    static func join(_ u: URL, _ done: @escaping (URL?) -> Void) {
        let a = AVURLAsset(url: u), out = FileManager.default.temporaryDirectory.appendingPathComponent("visao-\(UUID().uuidString).mp4")
        Task.detached {
            guard let v = try? await a.loadTracks(withMediaType: .video).first, let all = try? await a.loadTracks(withMediaType: .audio), let f = try? await v.load(.formatDescriptions).first,
                  let r = try? AVAssetReader(asset: a), let w = try? AVAssetWriter(outputURL: out, fileType: .mp4) else { done(nil); return }
            var sounds: [AVAssetTrack] = []
            for t in all { if let d = try? await t.load(.timeRange), d.duration.seconds > 0.05 { sounds.append(t) } }
            let vo = AVAssetReaderTrackOutput(track: v, outputSettings: nil), vi = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: f)
            r.add(vo); w.add(vi); w.shouldOptimizeForNetworkUse = true
            var pairs: [(AVAssetReaderOutput, AVAssetWriterInput)] = [(vo, vi)]
            if !sounds.isEmpty {
                let ao = AVAssetReaderAudioMixOutput(audioTracks: sounds, audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false])
                let m = AVMutableAudioMix()
                // a voz fica na frente do som do app
                m.inputParameters = sounds.enumerated().map { n, t in let p = AVMutableAudioMixInputParameters(track: t); p.setVolume(sounds.count > 1 && n == 0 ? 0.6 : 1, at: .zero); return p }
                ao.audioMix = m
                let ai = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 160000])
                r.add(ao); w.add(ai); pairs.append((ao, ai))
            }
            guard r.startReading(), w.startWriting() else { done(nil); return }
            w.startSession(atSourceTime: .zero)
            let g = DispatchGroup()
            for (n, (o, i)) in pairs.enumerated() {
                g.enter()
                var over = false
                i.requestMediaDataWhenReady(on: DispatchQueue(label: "juntar\(n)")) {
                    while !over, i.isReadyForMoreMediaData {
                        if let s = o.copyNextSampleBuffer(), i.append(s) { continue }
                        over = true; i.markAsFinished(); g.leave()
                    }
                }
            }
            g.notify(queue: .global()) {
                guard r.status == .completed else { w.cancelWriting(); done(nil); return }
                w.finishWriting { done(w.status == .completed ? out : nil) }
            }
        }
    }
}

/// Grava o que a pessoa vê, com a voz dela, e guarda no app Fotos.
final class Recorder: NSObject, RPScreenRecorderDelegate {
    static let shared = Recorder()
    enum State { case idle, asking, count, on, saving }
    private(set) var state = State.idle { didSet { if state != oldValue { onChange?() } } }
    var onChange: (() -> Void)?, onSay: ((String, Double) -> Void)?
    var shape: RecShape { get { RecShape(rawValue: UserDefaults.standard.integer(forKey: "gravar.formato")) ?? .wide } set { UserDefaults.standard.set(newValue.rawValue, forKey: "gravar.formato") } }
    var voice: Bool { get { UserDefaults.standard.object(forKey: "gravar.voz") as? Bool ?? true } set { UserDefaults.standard.set(newValue, forKey: "gravar.voz") } }
    var vr = false { didSet { writer?.vr = vr } }
    /// Vídeo pronto que as Fotos ainda não aceitaram.
    private(set) var pending: URL?
    private var writer: ClipWriter?, began = 0.0, timer: Timer?, guardTask = UIBackgroundTaskIdentifier.invalid
    private let gate = NSLock()
    private var open: ClipWriter?
    var busy: Bool { state != .idle }
    var seconds: Int { state == .on ? Int(CACurrentMediaTime() - began) : 0 }
    static func clock(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            // os avisos de permissão também passam por aqui: só vale se já estava gravando
            if self?.state == .on || self?.state == .count { self?.stop() }
        }
    }
    func toggle() { switch state { case .idle: if let u = pending { state = .saving; save(u) } else { start() }; case .on, .count: stop(); default: break } }

    private static var free: Int64 { (try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max }
    func start() {
        guard state == .idle else { return }
        guard RPScreenRecorder.shared().isAvailable else { onSay?("O iPhone não deixou gravar agora. Desligue o espelhamento de tela e tente de novo", 6); return }
        guard Self.free > 700_000_000 else { onSay?("Pouco espaço no iPhone. Apague alguma coisa e tente de novo", 6); return }
        state = .asking
        onSay?("Se o iPhone perguntar, permita gravar a tela e o microfone", 6)
        if voice { AVAudioApplication.requestRecordPermission { [weak self] ok in DispatchQueue.main.async { self?.begin(mic: ok) } } } else { begin(mic: false) }
    }
    private func begin(mic: Bool) {
        if voice, !mic { onSay?("Sem permissão do microfone: vai gravar só o som do app", 5) }
        if mic { sound(record: true) }
        guard let w = try? ClipWriter(shape: shape, mic: mic, vr: vr) else { fail("Não consegui criar o vídeo"); return }
        writer = w
        let r = RPScreenRecorder.shared()
        r.delegate = self; r.isMicrophoneEnabled = mic; r.isCameraEnabled = false
        r.startCapture(handler: { [weak self] s, k, e in
            guard let self, e == nil else { return }
            self.gate.lock(); let w = self.open; self.gate.unlock()
            guard let w else { return }
            switch k {
            case .video: w.frame(s)
            case .audioApp: w.sound(s, voice: false)
            case .audioMic: w.sound(s, voice: true)
            @unknown default: break
            }
        }, completionHandler: { [weak self] e in
            DispatchQueue.main.async {
                guard let self, self.state == .asking else { return }
                if e != nil { self.fail("A gravação não foi permitida. Tente de novo e toque em Gravar"); return }
                self.countdown(3)
            }
        })
    }
    private func countdown(_ n: Int) {
        state = .count
        guard n > 0 else {
            gate.lock(); open = writer; gate.unlock()
            began = CACurrentMediaTime(); state = .on
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.onChange?()
                if self.seconds % 10 == 9, Self.free < 400_000_000 { self.onSay?("Acabou o espaço: a gravação parou", 5); self.stop() }
            }
            return
        }
        onSay?("Gravando em \(n)…", 0.95); Sound.shared.play("toque")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in if self?.state == .count { self?.countdown(n - 1) } }
    }
    func stop() {
        guard state == .on || state == .count else { return }
        let had = state == .on
        timer?.invalidate(); timer = nil
        gate.lock(); open = nil; gate.unlock()
        state = .saving
        guardTask = UIApplication.shared.beginBackgroundTask { [weak self] in self?.release() }
        if RPScreenRecorder.shared().isRecording { RPScreenRecorder.shared().stopCapture { _ in } }
        let w = writer; writer = nil
        guard had, let w else { over(); return }
        w.finish { [weak self] u in
            guard let u else { DispatchQueue.main.async { self?.fail("O vídeo não saiu. Grave por mais tempo") }; return }
            DispatchQueue.main.async { self?.save(u) }
        }
    }
    private func save(_ u: URL) {
        pending = u
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] s in
            guard s == .authorized || s == .limited else { DispatchQueue.main.async { self?.fail("Permita as Fotos nos Ajustes do iPhone > Vision. Depois abra o Gravar e toque em Guardar de novo") }; return }
            PHPhotoLibrary.shared().performChanges({ PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: u, options: nil) }) { ok, _ in
                DispatchQueue.main.async {
                    guard ok else { self?.fail("Não consegui guardar. Abra o Gravar e toque em Guardar de novo"); return }
                    try? FileManager.default.removeItem(at: u)
                    self?.pending = nil; Sound.shared.play("sino"); self?.onSay?("Vídeo guardado no app Fotos", 4); self?.over()
                }
            }
        }
    }
    private func over() { sound(record: false); state = .idle; release() }
    private func fail(_ s: String) {
        gate.lock(); open = nil; gate.unlock()
        writer = nil
        if RPScreenRecorder.shared().isRecording { RPScreenRecorder.shared().stopCapture { _ in } }
        onSay?(s, 6); over()
    }
    private func release() { if guardTask != .invalid { UIApplication.shared.endBackgroundTask(guardTask); guardTask = .invalid } }
    /// O microfone só fica ligado durante a gravação.
    private func sound(record: Bool) {
        let s = AVAudioSession.sharedInstance()
        if record { try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP]) } else if s.category != .playback { try? s.setCategory(.playback, mode: .moviePlayback) }
        try? s.setActive(true)
        Sound.shared.resume()
    }
    func screenRecorder(_ r: RPScreenRecorder, didStopRecordingWith p: RPPreviewViewController?, error: Error?) { DispatchQueue.main.async { [weak self] in if self?.state == .on { self?.stop() } } }
}

/// Janela do gravador: formato, voz e o botão vermelho.
final class RecPanel: Panel {
    private var shapes: [VButton] = [], mic: VButton!, go: VButton!
    init(_ start: @escaping () -> Void) {
        super.init(appID: "gravar", title: "Gravar vídeo", size: CGSize(width: 760, height: 560), width: 0.42)
        let w = content.bounds.width, r = Recorder.shared
        for (i, s) in RecShape.allCases.enumerated() {
            let b = VButton(symbol: ["rectangle.fill", "square.fill", "rectangle.portrait.fill"][i], text: s.name, size: 25) { [weak self] in r.shape = s; self?.draw() }
            b.frame = CGRect(x: 10 + CGFloat(i) * ((w - 40) / 3 + 10), y: 4, width: (w - 40) / 3, height: 76); content.addSubview(b); shapes.append(b)
        }
        mic = VButton(symbol: "mic.fill", text: "", size: 26) { [weak self] in r.voice.toggle(); self?.draw() }
        mic.frame = CGRect(x: 10, y: 94, width: w - 20, height: 76); content.addSubview(mic)
        go = VButton(symbol: "record.circle", text: "", size: 32, base: UIColor(red: 0.85, green: 0.12, blue: 0.14, alpha: 1), action: start)
        go.frame = CGRect(x: 10, y: 184, width: w - 20, height: 96); content.addSubview(go)
        let l = UILabel(frame: CGRect(x: 14, y: 290, width: w - 28, height: 150))
        l.numberOfLines = 0; l.font = Style.font(22, .medium); l.textColor = UIColor(white: 1, alpha: 0.7); l.adjustsFontSizeToFitWidth = true; l.minimumScaleFactor = 0.7
        l.text = "No óculos, grava um olho só. Para parar: abra o Gravar de novo, ou aperte o quadradinho do Joy-Con esquerdo. O vídeo vai para o app Fotos.\nFilmes da Netflix e parecidos saem pretos."
        content.addSubview(l)
        draw()
    }
    required init?(coder: NSCoder) { fatalError() }
    private func draw() {
        let r = Recorder.shared
        for (i, b) in shapes.enumerated() { b.base = i == r.shape.rawValue ? Style.accent : Style.chip }
        mic.label.text = r.voice ? "Minha voz: ligada" : "Minha voz: desligada"; mic.base = r.voice ? Style.accent : Style.chip
        go.label.text = r.state == .on ? "PARAR E GUARDAR" : r.state == .saving ? "Guardando…" : r.pending != nil ? "GUARDAR DE NOVO" : "GRAVAR"
    }
}
