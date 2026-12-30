import AVFoundation
import Foundation
import Speech
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Ouve uma frase em português e devolve o texto. Para sozinho quando a pessoa se cala.
final class Listener {
    static let shared = Listener()
    private var engine: AVAudioEngine?, task: SFSpeechRecognitionTask?, request: SFSpeechAudioBufferRecognitionRequest?, best = "", last = 0.0, began = 0.0, timer: Timer?, done: ((String?, String?) -> Void)?, wanted = false
    var on: Bool { engine != nil }

    /// partial: o que já entendeu. end: a frase, ou o motivo de não ter conseguido.
    func start(partial: @escaping (String) -> Void, end: @escaping (String?, String?) -> Void) {
        guard !wanted, engine == nil else { return }
        wanted = true; done = end; best = ""
        SFSpeechRecognizer.requestAuthorization { s in AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { [weak self] in
            guard let self, self.wanted else { return }
            guard s == .authorized, ok else { self.finish(nil, "Libere o Microfone e o Reconhecimento de Fala nos Ajustes do iPhone, em Vision"); return }
            self.begin(partial)
        } } }
    }
    private func begin(_ partial: @escaping (String) -> Void) {
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "pt-BR")), r.isAvailable else { finish(nil, "O reconhecimento de fala não está disponível agora"); return }
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]); try? s.setActive(true)
        let e = AVAudioEngine(), f = e.inputNode.outputFormat(forBus: 0), q = SFSpeechAudioBufferRecognitionRequest()
        guard f.sampleRate > 8000, f.channelCount > 0 else { finish(nil, "Não consegui abrir o microfone"); return }
        q.shouldReportPartialResults = true; q.requiresOnDeviceRecognition = r.supportsOnDeviceRecognition; q.contextualStrings = Invention.bodies + Invention.details + ["derrete", "me segue", "foge de mim", "gosma", "quando eu tocar"]
        e.inputNode.installTap(onBus: 0, bufferSize: 2048, format: f) { b, _ in q.append(b) }
        do { try e.start() } catch { e.inputNode.removeTap(onBus: 0); finish(nil, "Não consegui abrir o microfone"); return }
        engine = e; request = q; began = CACurrentMediaTime(); last = began; Sound.shared.resume()
        task = r.recognitionTask(with: q) { [weak self] res, err in DispatchQueue.main.async {
            guard let self, self.request === q else { return }
            if let t = res?.bestTranscription.formattedString, !t.isEmpty, t != self.best { self.best = t; self.last = CACurrentMediaTime(); partial(t) }
            if res?.isFinal == true || err != nil { self.finish(self.best.isEmpty ? nil : self.best, nil) }
        } }
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in guard let self else { return }
            let n = CACurrentMediaTime(); if !self.best.isEmpty ? n - self.last > 1.3 || n - self.began > 22 : n - self.began > 7 { self.finish(self.best.isEmpty ? nil : self.best, nil) } }
    }
    /// A pessoa apertou de novo: vale o que já foi dito.
    func stop() { finish(best.isEmpty ? nil : best, nil) }
    func cancel() { done = nil; finish(nil, nil) }
    private func finish(_ t: String?, _ why: String?) {
        guard wanted else { return }
        wanted = false; timer?.invalidate(); timer = nil; let had = engine != nil
        engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; request?.endAudio(); request = nil; task?.cancel(); task = nil
        if had, Recorder.shared.state == .idle { try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback); try? AVAudioSession.sharedInstance().setActive(true); Sound.shared.resume() }
        let d = done; done = nil; d?(t, why)
    }
}

/// Voz das criações.
final class Voice {
    static let shared = Voice()
    private let s = AVSpeechSynthesizer()
    func say(_ t: String, loud: Bool) { s.stopSpeaking(at: .immediate); let u = AVSpeechUtterance(string: t); u.voice = AVSpeechSynthesisVoice(language: "pt-BR"); u.pitchMultiplier = loud ? 1.85 : 1.45; u.rate = loud ? 0.56 : 0.52; u.volume = 1; s.speak(u) }
    func stop() { s.stopSpeaking(at: .immediate) }
}

/// Decide a criação com a inteligência que já vem no iPhone: sem chave, sem conta e sem internet.
enum Genius {
    /// Vazio = pronta. Senão, o que falta.
    static var missing: String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.appleIntelligenceNotEnabled): return "Para eu criar melhor, ligue a Apple Intelligence nos Ajustes do iPhone"
            case .unavailable(.modelNotReady): return "A Apple Intelligence ainda está baixando. Enquanto isso, já crio do meu jeito"
            default: return "Este iPhone não tem a Apple Intelligence. Crio do meu jeito"
            }
        }
        #endif
        return "Para eu criar melhor, atualize o iPhone para o iOS 26 ou mais novo"
    }
    static func warm() {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), missing == nil { Task { LanguageModelSession(instructions: Idea.rules).prewarm() } }
        #endif
    }
    static func think(_ said: String, _ old: Invention?, _ done: @escaping (Invention?) -> Void) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), missing == nil {
            let hint = Words.read(said, old).inv
            var over = false; func end(_ i: Invention?) { DispatchQueue.main.async { if !over { over = true; done(i) } } }
            let work = Task { let i = await Idea.make(said, old, hint); end(i) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 14) { if !over { work.cancel(); over = true; done(nil) } }
            return
        }
        #endif
        done(nil)
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable struct Idea {
    @Guide(description: "Nome curto e divertido em português") var nome: String
    @Guide(description: "O corpo da lista que mais parece com o pedido", .anyOf(Invention.bodies)) var corpo: String
    @Guide(description: "Detalhes presos no corpo. Olhos e boca se estiver vivo", .maximumCount(6), .element(.anyOf(Invention.details))) var detalhes: [String]
    @Guide(description: "Formas extras para o que o corpo e os detalhes não cobrem", .maximumCount(3)) var extras: [Piece]
    @Guide(description: "Cor principal em hexadecimal, como E3342F") var cor1: String
    @Guide(description: "Segunda cor em hexadecimal") var cor2: String
    @Guide(description: "Cor de detalhe em hexadecimal") var cor3: String
    @Guide(description: "Do que é feito", .anyOf(Invention.stuffs)) var material: String
    @Guide(description: "Altura em centímetros. Normal é 35, gigante é 170", .range(8...240)) var altura: Int
    @Guide(description: "Onde fica", .anyOf(Invention.places)) var lugar: String
    @Guide(description: "Como se mexe", .anyOf(Invention.motions)) var movimento: String
    @Guide(description: "Efeito que sai dele o tempo todo", .anyOf(Invention.effects)) var efeito: String
    @Guide(description: "O que mostra escrito", .anyOf(Invention.displays)) var mostra: String
    @Guide(description: "O que acontece com ele. Invente 1 ou 2 reações engraçadas que combinem", .maximumCount(3)) var regras: [Law]
    @Generable struct Piece {
        @Guide(description: "Forma", .anyOf(["bola", "caixa", "cilindro", "cone", "anel", "coracao", "estrela"])) var forma: String
        @Guide(description: "Lugar no corpo", .anyOf(["cima", "baixo", "frente", "atras", "lados", "volta"])) var onde: String
        @Guide(description: "Tamanho em porcentagem do corpo", .range(8...80)) var tamanho: Int
        @Guide(description: "Cor em hexadecimal") var cor: String
    }
    @Generable struct Law {
        @Guide(description: "Quando acontece", .anyOf(Invention.triggers)) var quando: String
        @Guide(description: "O que faz", .anyOf(Invention.acts)) var faz: String
        @Guide(description: "Frase curta em português que ele diz, ou vazio") var fala: String
        @Guide(description: "Só para sempre: de quantos em quantos segundos", .range(0...600)) var segundos: Int
    }
    static let rules = """
    Você inventa coisas para um óculos de realidade mista. A pessoa pede em português e você monta UMA criação escolhendo das listas.
    Siga o pedido ao pé da letra primeiro: corpo, cores, tamanho e comportamento que a pessoa falou. Depois complete com criatividade o que ela não falou, sem contrariar.
    Coisas sem vida só ganham olhos, boca, braços ou pernas se a pessoa pedir ou se tiverem personalidade no pedido.
    Quando receber uma criação atual, mude só o que foi pedido e repita todo o resto igual.
    """
    static func make(_ said: String, _ old: Invention?, _ hint: Invention) async -> Invention? {
        let s = LanguageModelSession(instructions: rules)
        func line(_ i: Invention) -> String { "corpo=\(i.body); detalhes=\(i.features.joined(separator: ", ")); cores=\(i.colors.joined(separator: ", ")); material=\(i.stuff); altura=\(Int(i.size)); lugar=\(i.place); movimento=\(i.motion); efeito=\(i.effect); mostra=\(i.shows); regras=\(i.rules.map { "\($0.when) → \($0.act) \($0.text)" }.joined(separator: ", "))" }
        let ask = old.map { "Criação atual (\($0.name)): \(line($0)).\nA pessoa pediu para mudar: \"\(said)\"" } ?? "A pessoa pediu: \"\(said)\"\nPista de um leitor simples, que pode estar errada: \(line(hint))"
        do {
            let r = try await s.respond(to: ask, generating: Idea.self, options: GenerationOptions(temperature: old == nil ? 0.9 : 0.4)).content
            var i = old ?? Invention(); i.name = r.nome; i.body = r.corpo; i.features = r.detalhes; i.colors = [r.cor1, r.cor2, r.cor3]; i.stuff = r.material; i.size = Float(r.altura); i.place = r.lugar; i.motion = r.movimento; i.effect = r.efeito; i.shows = r.mostra == "contagem" || r.mostra == "texto" ? (old?.shows ?? "nada") : r.mostra
            i.extras = r.extras.map { .init(shape: $0.forma, at: $0.onde, scale: Float($0.tamanho) / 100, color: $0.cor) }; i.rules = r.regras.map { .init(when: $0.quando, every: Float($0.segundos), act: $0.faz, text: $0.fala) }
            return i.tidy()
        } catch { print("inteligência: \(error)"); return nil }
    }
}
#endif
