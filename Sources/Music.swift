import AVFoundation

/// Instrumentos feitos por conta, tocados na hora (sem atraso de arquivo).
final class Music {
    static let shared = Music()
    private let engine = AVAudioEngine(), queue = DispatchQueue(label: "musica")
    private var voices: [AVAudioPlayerNode] = [], turn = 0, buffers: [String: AVAudioPCMBuffer] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
    static let drums = ["caixa", "tom1", "tom2", "bumbo", "chimbal", "prato", "conducao"]

    /// Prepara os sons antes de tocar.
    func prepare() {
        queue.async {
            guard self.voices.isEmpty else { self.start(); return }
            for _ in 0..<14 { let v = AVAudioPlayerNode(); self.engine.attach(v); self.engine.connect(v, to: self.engine.mainMixerNode, format: self.format); self.voices.append(v) }
            for n in Self.drums + (60...76).map({ "n\($0)" }) { self.buffers[n] = self.buffer(Self.wave(n)) }
            self.start()
        }
    }
    private func start() {
        if watch == nil {
            // ligar o microfone para gravar desliga o som: liga de volta
            watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in self?.queue.async { if let self, self.wanted, !self.engine.isRunning { try? self.engine.start() } } }
        }
        wanted = true
        if !engine.isRunning { try? engine.start() }
    }
    private var watch: NSObjectProtocol?, wanted = false
    func stop() { queue.async { self.wanted = false; self.voices.forEach { $0.stop() }; self.engine.stop() } }
    /// "caixa:80" = som e volume.
    func play(_ s: String) {
        let p = s.split(separator: ":"), name = String(p[0]), v = Float(p.count > 1 ? Int(p[1]) ?? 80 : 80) / 100
        queue.async {
            self.start()
            guard self.engine.isRunning, let b = self.buffers[name], !self.voices.isEmpty else { return }
            let n = self.voices[self.turn % self.voices.count]; self.turn += 1
            n.stop(); n.volume = v; n.scheduleBuffer(b, at: nil, options: .interrupts); n.play()
        }
    }
    private func buffer(_ s: [Float]) -> AVAudioPCMBuffer? {
        guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)) else { return nil }
        b.frameLength = AVAudioFrameCount(s.count)
        for (i, x) in s.enumerated() { b.floatChannelData![0][i] = x }
        return b
    }
    static func wave(_ n: String) -> [Float] {
        let rate = 44100.0, two = 2 * Double.pi
        var low = 0.0, last = 0.0
        func make(_ sec: Double, _ f: (Double) -> Double) -> [Float] { (0..<Int(sec * rate)).map { i in let t = Double(i) / rate, end = min(1, (sec - t) * 60); return Float(max(-1, min(1, f(t) * end))) } }
        func hiss() -> Double { Double.random(in: -1...1) }
        /// chiado agudo
        func high() -> Double { let x = hiss(), y = x - last; last = x; return y * 0.6 }
        if n.hasPrefix("n"), let k = Int(n.dropFirst()) {
            let hz = 440 * pow(2, Double(k - 69) / 12)
            // piano: harmônicos um pouco desafinados que somem em tempos diferentes
            return make(2.2) { t in
                var v = 0.0
                for h in 1...7 {
                    let H = Double(h), f = hz * H * (1 + 0.00035 * H * H).squareRoot(), a = pow(0.52, H - 1), d = exp(-t * (1.5 + 0.9 * H))
                    v += sin(two * f * t) * a * d
                }
                low += (hiss() - low) * 0.2
                return (v * 0.42 + low * exp(-t * 90) * 0.5) * min(1, t * 500)
            }
        }
        switch n {
        case "bumbo": return make(0.5) { t in let f = 48 * t + 9 * (1 - exp(-t * 28)); return sin(two * f) * exp(-t * 8) * 0.95 + hiss() * exp(-t * 220) * 0.25 }
        case "caixa": return make(0.32) { t in let b = sin(two * 188 * t) * exp(-t * 26) * 0.5, c = sin(two * 331 * t) * exp(-t * 32) * 0.25; return b + c + high() * exp(-t * 15) * 0.75 }
        case "tom1": return make(0.5) { t in sin(two * (150 * t + 4 * (1 - exp(-t * 18)))) * exp(-t * 8) * 0.8 + hiss() * exp(-t * 150) * 0.15 }
        case "tom2": return make(0.6) { t in sin(two * (98 * t + 4 * (1 - exp(-t * 16)))) * exp(-t * 6.5) * 0.85 + hiss() * exp(-t * 150) * 0.15 }
        case "chimbal": return make(0.14) { t in high() * exp(-t * 38) * 0.8 }
        default:
            let slow = n == "prato" ? 2.6 : 4.2
            return make(n == "prato" ? 1.7 : 1.2) { t in
                var m = 0.0; for f in [2110.0, 3270, 4130, 5310, 6790, 8170] { m += sin(two * f * t + 3 * sin(two * f * 0.37 * t)) }
                return (high() * 0.55 + m * 0.045) * exp(-t * slow) * min(1, t * 800)
            }
        }
    }
}

/// Toca a música das lanternas e diz em que ponto ela está.
final class TunePlayer: Tape {
    private var player: AVAudioPlayer?, turn = 0
    private(set) var ready = false
    func load(_ t: Tune, _ s: [Tune.Sound]) {
        stop(); ready = false; turn += 1; let n = turn
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let p = try? AVAudioPlayer(data: Sound.wav(Tune.render(s, length: t.length))); p?.prepareToPlay()
            DispatchQueue.main.async { guard let self, self.turn == n else { return }; self.player = p; self.ready = true }
        }
    }
    func play() { player?.currentTime = 0; player?.play() }
    func stop() { player?.stop() }
    /// O fone sem fio atrasa o som: desconta, para a lanterna chegar junto com o que se ouve.
    var now: Double? { guard let p = player, p.isPlaying else { return nil }; return p.currentTime - min(0.4, AVAudioSession.sharedInstance().outputLatency) }
}
