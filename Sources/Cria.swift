import Foundation
import simd

/// Entende português simples sozinho, na hora. A inteligência do iPhone completa o que faltar.
enum Words {
    static func plain(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR")).lowercased().map { $0.isLetter || $0.isNumber || $0 == "-" ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ") }
    static func has(_ t: String, _ w: String) -> Bool { (" " + t + " ").contains(" " + w + " ") || (" " + t + " ").contains(" " + w + "s ") }
    static func any(_ t: String, _ l: [String]) -> Bool { l.contains { has(t, $0) } }
    /// palavra → corpo, detalhes, cores próprias, material
    static let things: [(w: [String], body: String, add: [String], colors: [String], stuff: String)] = [
        (["dragao"], "dinossauro", ["olhos", "asas de morcego", "chifres", "dentes"], ["3FA34D", "F2D16B", "1E2B20"], ""), (["dinossauro", "tiranossauro", "rex"], "dinossauro", ["olhos", "dentes"], ["58A84B", "F0C95A", "223322"], ""),
        (["gato", "gatinho", "gatinha", "gata"], "bicho", ["olhos", "orelhas de gato", "rabo", "boca"], ["F09A3E", "FFF1DC", "33251A"], "pelo"), (["cachorro", "cachorrinho", "cao"], "bicho", ["olhos", "orelhas de gato", "rabo", "boca"], ["B9793F", "FFF0DA", "33251A"], "pelo"), (["leao"], "bicho", ["olhos", "juba", "rabo", "boca"], ["E8A33D", "9C5A1E", "33251A"], "pelo"),
        (["urso", "ursinho"], "bicho", ["olhos", "boca"], ["7A4B2A", "D9B48A", "22160F"], "pelo"), (["elefante"], "bicho", ["olhos", "tromba", "rabo"], ["8E9BAE", "B9C3D1", "2A2F38"], ""), (["coelho", "coelhinho"], "bicho", ["olhos", "orelhas de coelho", "boca"], ["F4F1EC", "FFD9E0", "443A3A"], "pelo"), (["unicornio"], "bicho", ["olhos", "um chifre", "rabo", "boca"], ["F7F4FF", "F7A8D8", "7A4B9A"], ""), (["cavalo", "vaca", "porco", "raposa", "lobo", "tigre", "bicho", "bichinho", "animal", "pet"], "bicho", ["olhos", "rabo", "orelhas de gato", "boca"], [], ""),
        (["passaro", "passarinho", "pinguim", "pato", "galinha", "aguia", "papagaio", "coruja"], "passaro", ["olhos"], [], ""), (["peixe", "peixinho", "tubarao", "baleia", "golfinho"], "peixe", ["olhos", "boca"], [], "brilhante"), (["cobra", "minhoca", "serpente"], "cobra", ["olhos"], ["57B04B", "E8E05A", "1D2A1B"], ""),
        (["gosma", "slime", "meleca", "geleia"], "gosma", ["olhos", "boca"], ["55D06A", "FFFFFF", "143018"], "gelatina"), (["aranha", "escorpiao", "caranguejo"], "aranha", ["olhos", "dentes"], ["3A3340", "B0303A", "111111"], "pelo"), (["polvo", "lula", "agua-viva"], "polvo", ["olhos", "boca"], ["B04FC9", "F0A8E0", "2A1233"], ""),
        (["robo", "androide"], "robo", ["olhos"], ["C9D2DC", "2E86E8", "38404A"], "brilhante"), (["fantasma", "fantasminha"], "fantasma", ["olhos", "boca"], ["F4F6FF", "FFFFFF", "222233"], ""), (["monstro", "monstrinho", "alien", "alienigena", "et", "criatura", "duende", "boneco", "pessoa", "homem", "menino", "menina", "zumbi", "ninja", "astronauta", "personagem"], "monstro", ["olhos", "boca"], [], ""),
        (["carro", "carrinho", "caminhao", "onibus", "ferrari"], "carro", [], ["E0302E", "2B2B33", "111111"], "brilhante"), (["aviao", "aviaozinho", "jato"], "aviao", [], ["F2F4F8", "2E6FE0", "333A44"], "brilhante"), (["foguete", "nave", "espaconave"], "foguete", [], ["F4F4F6", "E03A2E", "444A55"], "brilhante"), (["barco", "navio", "barquinho"], "barco", [], ["A0522D", "FFFFFF", "2B2B38"], ""), (["disco voador", "ovni"], "disco voador", [], ["B8C2CC", "7FE8FF", "39414C"], ""),
        (["arvore"], "arvore", [], ["3E9B3A", "8BD05A", "3A2A1A"], ""), (["flor", "rosa", "margarida", "girassol"], "flor", [], ["FF5C93", "FFC928", "2B2B38"], ""), (["cacto"], "cacto", [], ["3F9A4A", "FF5C9A", "2B2B38"], ""), (["cogumelo"], "cogumelo", [], ["E0322E", "FFFFFF", "2B2B38"], ""), (["casa", "casinha"], "casa", [], ["F5E1B8", "C2452D", "2B2B38"], ""), (["castelo", "torre", "fortaleza"], "castelo", [], ["B9B4AA", "3B5FC0", "2B2B38"], "pedra"),
        (["relogio", "despertador"], "relogio", [], ["E23B3B", "F0C040", "2B2B38"], "brilhante"), (["abajur", "luminaria", "lampada", "luz"], "abajur", [], ["FFE2A0", "FFFFFF", "5A4632"], ""), (["planeta", "mundo", "saturno", "terra"], "planeta", [], ["E0A050", "F2DDB0", "2B2B38"], ""), (["estrela", "estrelinha"], "estrela", [], ["FFCB2E", "FFFFFF", "2B2B38"], "brilhante"), (["lua"], "lua", [], ["F2EBC8", "FFFFFF", "2B2B38"], ""), (["sol"], "sol", [], ["FFC21F", "FF8A1A", "2B2B38"], ""), (["nuvem"], "nuvem", [], ["F6F8FC", "FFFFFF", "2B2B38"], ""),
        (["coracao"], "coracao", [], ["F0304E", "FFFFFF", "2B2B38"], "brilhante"), (["espada", "faca", "sabre"], "espada", [], ["D5DCE4", "E8B23A", "4A2B1A"], ""), (["guarda-chuva", "guarda chuva", "sombrinha"], "guarda-chuva", [], ["E8433F", "7A4B2A", "8A8F98"], ""), (["bolo", "torta"], "bolo", [], ["F6B8CC", "FFFFFF", "2B2B38"], ""), (["sorvete", "picole"], "sorvete", [], ["FF9EBF", "FFF1D0", "2B2B38"], ""), (["xicara", "caneca", "copo", "cafe"], "xicara", [], ["3AA6D0", "FFFFFF", "2B2B38"], ""), (["livro", "caderno"], "livro", [], ["3558B8", "F0C040", "2B2B38"], ""), (["cadeira", "sofa", "banco"], "cadeira", [], ["B0793F", "8A5A2B", "2B2B38"], ""), (["guitarra", "violao"], "guitarra", [], ["D8322E", "E8EDF2", "2B2B38"], ""), (["presente"], "presente", [], ["D8263C", "FFD24A", "2B2B38"], ""), (["televisao", "tv", "televisor", "computador", "tela"], "televisao", [], ["C9763A", "F2E2C0", "39322B"], ""), (["geladeira", "armario", "porta"], "geladeira", [], ["DDE6EC", "9AA6B0", "77828C"], ""), (["diamante", "cristal", "joia"], "diamante", [], ["6FD8FF", "FFFFFF", "2B2B38"], ""), (["ovo"], "ovo", [], ["F6EFE0", "7FC8A0", "2B2B38"], ""), (["sapato", "tenis", "bota"], "sapato", [], ["E8433F", "FFFFFF", "2B2B38"], ""), (["vulcao"], "vulcao", [], ["6B4A3C", "FF7A1A", "2B2B38"], ""), (["fogueira", "fogo"], "fogueira", [], ["8A5A2B", "FFFFFF", "2B2B38"], ""), (["hamburguer", "sanduiche"], "hamburguer", [], [], ""), (["pizza"], "pizza", [], [], ""), (["caixa", "cubo", "bau"], "caixa", [], ["C08A4E", "7A4B2A", "2B2B38"], ""), (["bola", "esfera", "bolinha"], "bola", [], [], "brilhante"), (["chapeu", "cartola"], "chapeu", [], ["33333D", "C02A38", "2B2B38"], ""), (["coroa"], "coroa", [], ["FFC83A", "E03048", "2B2B38"], "ouro")
    ]
    static let hues: [(String, String)] = [("vermelh", "E3342F"), ("azul", "2F6FED"), ("verde", "3FB34F"), ("amarel", "FFCE2E"), ("laranja", "FF8A2A"), ("rox", "8A45D8"), ("lilas", "B58CF0"), ("rosa", "FF6FA8"), ("pret", "26262E"), ("branc", "F6F6F8"), ("cinza", "8E96A0"), ("marro", "7A4B2A"), ("dourad", "FFC83A"), ("pratead", "C9D2DC"), ("ciano", "2ED3E8"), ("bege", "E8D5B0")]
    static let parts: [(String, String)] = [("asas de morcego", "asas de morcego"), ("asa", "asas"), ("chifre", "chifres"), ("antena", "antenas"), ("perna", "pernas"), ("pe", "pernas"), ("braco", "bracos"), ("rabo", "rabo"), ("cauda", "rabo"), ("espinho", "espinhos"), ("tromba", "tromba"), ("bico", "bico"), ("dente", "dentes"), ("juba", "juba"), ("roda", "rodas"), ("helice", "helice"), ("cartola", "cartola"), ("chapeu", "cartola"), ("oculos", "oculos"), ("capa", "capa"), ("bigode", "bigode"), ("gravata", "gravata"), ("coroa", "coroa"), ("tres olhos", "tres olhos"), ("um olho", "um olho"), ("olho so", "um olho"), ("olho", "olhos"), ("olhinho", "olhos"), ("boca", "boca"), ("cara", "olhos"), ("orelha de coelho", "orelhas de coelho"), ("orelha", "orelhas de gato")]
    static let mats: [(String, String)] = [("ouro", "ouro"), ("metal", "metal"), ("ferro", "metal"), ("prata", "metal"), ("vidro", "vidro"), ("cristal", "vidro"), ("neon", "luz"), ("brilha no escuro", "luz"), ("peludo", "pelo"), ("peluda", "pelo"), ("fofinho", "pelo"), ("fofo", "pelo"), ("pelucia", "pelo"), ("pedra", "pedra"), ("gelatina", "gelatina"), ("gelatinoso", "gelatina"), ("madeira", "madeira"), ("brilhante", "brilhante"), ("plastico", "brilhante")]
    static let moves: [(String, String)] = [("derret", "derrete"), ("segu", "segue"), ("atras de mim", "segue"), ("me persegu", "segue"), ("persig", "segue"), ("fug", "foge"), ("foge", "foge"), ("foja", "foge"), ("em volta de mim", "orbita"), ("ao meu redor", "orbita"), ("voa", "voa"), ("voe", "voa"), ("danc", "danca"), ("pul", "pula"), ("gira", "gira"), ("gire", "gira"), ("rodand", "gira"), ("anda", "anda"), ("ande", "anda"), ("trem", "treme"), ("parad", "parado")]
    static let fx: [(String, String)] = [("pegando fogo", "fogo"), ("em chamas", "fogo"), ("de fogo", "fogo"), ("com fogo", "fogo"), ("solta fogo", "fogo"), ("solte fogo", "fogo"), ("fumaca", "fumaca"), ("faisca", "faiscas"), ("bolha", "bolhas"), ("coracoes", "coracoes"), ("neve", "neve"), ("nevando", "neve"), ("chuva", "chuva"), ("chovendo", "chuva"), ("arco-iris", "arco-iris"), ("arco iris", "arco-iris")]
    static let acts: [(String, String)] = [("grit", "grita"), ("berr", "grita"), ("explod", "explode"), ("multiplic", "multiplica"), ("duplic", "multiplica"), ("sum", "some"), ("desaparec", "some"), ("mud", "muda de cor"), ("troc", "muda de cor"), ("derret", "derrete"), ("cresc", "cresce"), ("aument", "cresce"), ("encolh", "encolhe"), ("diminu", "encolhe"), ("pul", "pula"), ("gir", "gira"), ("danc", "danca"), ("fug", "foge"), ("foge", "foge"), ("foja", "foge"), ("corr", "foge"), ("fogo", "fogo"), ("coracoes", "coracoes"), ("chuva", "chuva"), ("chov", "chuva"), ("brilh", "brilha"), ("acend", "brilha"), ("fal", "fala"), ("diz", "fala"), ("dig", "fala"), ("cant", "fala")]
    static let numbers = ["um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10, "quinze": 15, "vinte": 20, "trinta": 30, "quarenta": 40, "sessenta": 60]
    static func number(_ s: String) -> Float? { Float(s) ?? numbers[s].map { Float($0) } }

    struct Read { var inv: Invention, body = false, colors = false, size = false, features = Set<String>(), stuff = false, motion = false, effect = false, shows = false, place = false, count = false, rules = false
        /// Achou alguma coisa clara para fazer.
        var useful: Bool { body || colors || size || !features.isEmpty || stuff || motion || effect || shows || place || count || rules } }

    static func read(_ said: String, _ old: Invention?) -> Read {
        let t = plain(said); var r = Read(inv: old ?? Invention()), i = r.inv
        // regra: "quando eu ..., ..."
        var main = t
        if let (rule, rest) = rule(t, said) { if old == nil { i.rules = [rule] } else { i.rules.removeAll { $0.when == rule.when && $0.act == rule.act }; i.rules.append(rule) }; r.rules = true; main = rest }
        // o corpo que aparece primeiro na frase
        var best: (at: Int, len: Int, k: Int)?
        let pad = " " + main + " "
        for (k, e) in things.enumerated() { for w in e.w { for f in [w, w + "s"] { if let x = pad.range(of: " " + f + " ") { let at = pad.distance(from: pad.startIndex, to: x.lowerBound); if best == nil || at < best!.at || (at == best!.at && f.count > best!.len) { best = (at, f.count, k) } } } } }
        let part = old != nil && parts.contains { has(main, $0.0) } && !any(main, ["vira", "transforma", "virar"])
        var used = "" // a palavra do corpo não conta de novo como detalhe
        if let b = best, !part, old == nil || any(main, ["vira", "transforma", "virar", "troca por", "cria", "quero um", "quero uma", "faz um", "faz uma"]) {
            let e = things[b.k]; i.body = e.body; if !e.colors.isEmpty { i.colors = e.colors }; i.stuff = e.stuff.isEmpty ? i.stuff : e.stuff; i.features = e.add; r.body = true
            used = e.w.max { a, c in (pad.contains(" " + a) ? a.count : 0) < (pad.contains(" " + c) ? c.count : 0) } ?? ""; let own = said.split(whereSeparator: { !$0.isLetter && $0 != "-" }).map(String.init).first { [used, used + "s"].contains(plain($0)) }?.lowercased() ?? used; i.name = own.prefix(1).uppercased() + own.dropFirst()
            i.size = ["carro", "casa", "castelo", "arvore", "barco", "aviao"].contains(i.body) ? 40 : i.body == "geladeira" ? 60 : 35
            if ["lagarto"].contains(used) { i.features = ["olhos"] }
        }
        var rest = pad; if !used.isEmpty { rest = rest.replacingOccurrences(of: " " + used + "s ", with: " ").replacingOccurrences(of: " " + used + " ", with: " ") }
        let drop = any(main, ["tira", "tirar", "tire", "sem", "remove"])
        for (w, f) in parts where has(rest, w) || rest.contains(" " + w + "s ") { if r.features.contains(where: { $0.contains(f) || (f == "olhos" && $0.contains("olho")) }) { continue }
            if drop { i.features.removeAll { $0 == f || (w.hasPrefix("olh") && $0.contains("olho")) } } else { if f.contains("olho") { i.features.removeAll { $0.contains("olho") } }; if !i.features.contains(f) { i.features.append(f) } }; r.features.insert(f) }
        // cores na ordem em que aparecem
        let ws = rest.split(separator: " ").map(String.init); var found: [String] = []
        for w in ws { if let c = hues.first(where: { w.hasPrefix($0.0) && w.count <= $0.0.count + 3 && !(w == "rosas") }) { found.append(c.1) } }
        if !found.isEmpty { for (k, c) in found.prefix(3).enumerated() { i.colors[k] = c }; r.colors = true }
        if any(rest, ["colorido", "colorida", "arco-iris"]) { let l = hues.map(\.1).shuffled(); i.colors = Array(l.prefix(3)); r.colors = true }
        // sentimento vira carinha
        for (w, m) in [("triste", "boca brava"), ("brav", "dentes"), ("zangad", "dentes"), ("malvad", "dentes"), ("feliz", "boca"), ("sorri", "boca"), ("viv", "boca")] where ws.contains(where: { $0.hasPrefix(w) }) { i.features.removeAll { $0.hasPrefix("boca") || $0 == "dentes" }; i.features.append(m); if !i.features.contains(where: { $0.contains("olho") }) { i.features.append("olhos") }; r.features.insert(m); break }
        for (w, s) in mats where has(rest, w) { i.stuff = s; if s == "ouro" { i.colors[0] = "FFC83A" }; r.stuff = true; break }
        for (w, f) in fx where rest.contains(w) { i.effect = drop ? "nada" : f; r.effect = true; break }
        for (w, m) in moves where ws.contains(where: { $0.hasPrefix(w) }) || (w.contains(" ") && rest.contains(w)) { i.motion = m; r.motion = true; break }
        if any(rest, ["para", "pare", "quieto", "fica parado"]) && old != nil && !r.motion && ws.count <= 4 { i.motion = "parado"; r.motion = true }
        // tamanho
        if any(rest, ["gigante", "enorme", "gigantesco", "imenso"]) { i.size = old == nil ? 170 : i.size * 2.4; r.size = true } else if any(rest, ["maior", "aumenta", "cresce", "grande", "grandao"]) { i.size = old == nil ? 75 : i.size * (any(rest, ["muito", "bem"]) ? 2.2 : 1.5); r.size = true }
        else if any(rest, ["minusculo", "pequenininho"]) { i.size = old == nil ? 9 : i.size * 0.4; r.size = true } else if any(rest, ["menor", "diminui", "encolhe", "pequeno", "pequena", "pequenininha"]) { i.size = old == nil ? 16 : i.size * (any(rest, ["muito", "bem"]) ? 0.45 : 0.65); r.size = true }
        for (k, w) in ws.enumerated() where k > 0 && (w.hasPrefix("metro") || w.hasPrefix("centimetro")) { if let n = number(ws[k - 1]) { i.size = n * (w.hasPrefix("m") ? 100 : 1); r.size = true } }
        // lugar
        for (w, p) in [("na minha mao", "mao"), ("na mao", "mao"), ("na minha cabeca", "cabeca"), ("em cima de mim", "cabeca"), ("no chao", "chao"), ("na mesa", "mesa"), ("no ar", "ar"), ("flutuando", "ar")] where rest.contains(w) { i.place = p; r.place = true; break }
        if !r.place, old == nil { i.place = i.size > 60 || ["segue", "foge", "anda"].contains(i.motion) ? "chao" : "ar" }
        if any(rest, ["hora", "horas"]) || i.body == "relogio" && old == nil { i.shows = "hora"; r.shows = true }
        // contagem: "daqui a 5 minutos", "timer de 30 segundos"
        for (k, w) in ws.enumerated() where k > 0 && (w.hasPrefix("minuto") || w.hasPrefix("segundo")) { if let n = number(ws[k - 1]), !rest.contains(" a cada ") { i.timer = n * (w.hasPrefix("m") ? 60 : 1); i.shows = "contagem"; r.shows = true; if old == nil, !r.body { i.body = "relogio"; i.colors = ["E23B3B", "F0C040", "2B2B38"]; i.stuff = "brilhante"; i.name = "Despertador"; r.body = true }; if !i.rules.contains(where: { $0.when == "fim da contagem" }) { i.rules.append(.init(when: "fim da contagem", act: r.rules ? i.rules.last!.act : "grita", text: "Acabou o tempo!")) } } }
        for (k, w) in ws.enumerated() where k + 1 < ws.count && !["a", "com"].contains(k > 0 ? ws[k - 1] : "") { if let n = numbers[w], n > 1, !["olhos", "olho", "minutos", "segundos", "metros", "centimetros", "vezes"].contains(ws[k + 1]), !parts.contains(where: { ws[k + 1].hasPrefix($0.0) }) { i.count = n; r.count = true; break } }
        if let (_, words) = speech(said), !r.rules { i.rules.append(.init(when: "sempre", every: 12, act: "fala", text: words)); r.rules = true }
        if i.motion == "derrete" { i.stuff = i.stuff == "liso" ? "brilhante" : i.stuff }
        r.inv = i.tidy(); return r
    }
    /// O que ele deve dizer: depois de "fala", "dizendo", "escrito".
    static func speech(_ s: String) -> (Int, String)? {
        for w in [" dizendo ", " falando ", " fala ", " fale ", " diz ", " diga ", " gritando "] { if let r = (" " + s + " ").range(of: w, options: [.caseInsensitive, .diacriticInsensitive]) { var t = String((" " + s + " ")[r.upperBound...]).trimmingCharacters(in: .whitespaces); for p in ["que ", "assim ", ": ", "para mim ", "comigo "] where t.lowercased().hasPrefix(p) { t = String(t.dropFirst(p.count)) }
            if let c = t.range(of: " quando ", options: .caseInsensitive) { t = String(t[..<c.lowerBound]) }; if t.count > 1 { return (0, String(t.prefix(1)).uppercased() + String(t.dropFirst().prefix(58))) } } }
        return nil
    }
    private static func rule(_ t: String, _ said: String) -> (Invention.Rule, String)? {
        var when = "", every: Float = 0, cond = "", act = "", main = t
        if let r = t.range(of: " a cada ") ?? t.range(of: "a cada ") { let w = t[r.upperBound...].split(separator: " ").map(String.init); if w.count >= 2, let n = number(w[0]) { when = "sempre"; every = n * (w[1].hasPrefix("min") ? 60 : 1); cond = "a cada " + w[0] + " " + w[1]; act = w.dropFirst(2).joined(separator: " "); main = String(t[..<r.lowerBound]); if act.isEmpty { act = main } } }
        else if let r = t.range(of: "quando ") ?? t.range(of: "se eu ") ?? t.range(of: "toda vez que ") ?? t.range(of: "sempre que ") {
            let c = String(t[r.upperBound...]); main = String(t[..<r.lowerBound])
            for (w, k) in [("parar de olhar", "nao olha"), ("nao olhar", "nao olha"), ("nao estiver olhando", "nao olha"), ("olh", "olha"), ("toc", "toca"), ("toqu", "toca"), ("encost", "toca"), ("peg", "toca"), ("bat", "toca"), ("apert", "toca"), ("perto", "perto"), ("aproxim", "perto"), ("cheg", "perto"), ("long", "longe"), ("afast", "longe"), ("tempo", "fim da contagem"), ("acabar", "fim da contagem")] { if let x = c.range(of: w) { when = k; let after = c[x.upperBound...]; cond = c; act = String(after); break } }
            // a ação pode vir antes: "grita quando eu encostar"
            if !when.isEmpty, !acts.contains(where: { a in act.split(separator: " ").contains { $0.hasPrefix(a.0) } }) { let m = main.split(separator: " ").map(String.init); if let k = m.lastIndex(where: { x in acts.contains { x.hasPrefix($0.0) } }) { act = m[k...].joined(separator: " "); main = m[..<(k > 0 && ["que", "e", "ele", "ela"].contains(m[k - 1]) ? k - 1 : k)].joined(separator: " ") } }
        }
        guard !when.isEmpty, !cond.isEmpty else { return nil }
        let w = act.split(separator: " ").map(String.init), a = acts.first { a in w.contains { $0.hasPrefix(a.0) } }?.1 ?? (speech(said) != nil ? "fala" : nil)
        guard let a else { return nil }
        return (.init(when: when, every: every, act: a, text: a == "fala" ? speech(said)?.1 ?? "Oi!" : a == "grita" ? speech(said)?.1 ?? "" : ""), main)
    }
    enum Order { case none, erase, eraseAll, undo, keep, again }
    static func order(_ s: String) -> Order {
        let t = plain(s); let w = t.split(separator: " ")
        if any(t, ["apaga tudo", "limpa tudo", "tira tudo", "some com tudo"]) { return .eraseAll }
        guard w.count <= 5 else { return .none }
        if any(t, ["apaga", "apague", "deleta", "exclui", "joga fora"]) { return .erase }; if any(t, ["desfaz", "desfazer", "volta", "volte"]) { return .undo }; if any(t, ["guarda", "guarde", "salva", "salve", "guardar", "salvar"]) { return .keep }
        return .none
    }
    /// Está falando do que já existe, ou de uma coisa nova?
    static func edits(_ s: String) -> Bool {
        let t = plain(s); if any(t, ["cria", "crie", "quero um", "quero uma", "faz um", "faz uma", "outro", "outra", "inventa", "me da", "aparece um", "aparece uma"]) { return false }
        return any(t, ["ele", "ela", "dele", "dela", "agora", "muda", "deixa", "troca", "coloca", "bota", "poe", "tira", "mais", "maior", "menor", "vira", "transforma", "aumenta", "diminui", "esse", "essa", "isso", "pinta", "para", "faz ficar", "quero que", "nao gostei", "eles", "quando"]) || t.split(separator: " ").count <= 2 && !read(s, nil).body
    }
}

/// Uma criação viva no quarto.
final class Thing {
    struct Part { var kind: Limb.Kind?; var pivot: P3; var mesh: [SceneVertex] }
    private static var serial = 0
    let id: Int
    var inv: Invention { didSet { target = inv.size / 100 } }
    private(set) var mold = Mold(), parts: [Part] = [], version = 0
    var p = P3(0, 0, -1.1), v = P3(0, 0, 0), yaw: Float = 0, home = P3(0, 0, -1.1), k: Float = 0.001, target: Float
    var roll = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), spinV: Float = 0, turn: Float = 0, hop: Float = 0, hopV: Float = 0, melt: Float = 0, age: Float = 0, glow: Float = 0, red: Float = 0, gone: Float = 0, walk: Float = 0, shake: Float = 0, dance: Float = 0, scare: Float = 0, meltGoal: Float = 0, born: Float = 0
    var tint = P3(1, 1, 1), says = "", saysTime: Float = 0, left: Float = 0, rang = false, cool: [Float] = [], armed: [Bool] = [], since: [Float] = [], held = false, look: Float = 0, blink: Float = 2, seed = uni(0, 9), goal = P3(0, 0, -1.2), rest: Float = 0, fxAt: Float = 0
    init(_ i: Invention) { Self.serial += 1; id = Self.serial; inv = i; target = i.size / 100; left = i.timer; reset() }
    func reset() { cool = inv.rules.map { _ in 0 }; since = cool; armed = inv.rules.map { _ in true }; left = inv.timer; rang = false; meltGoal = inv.motion == "derrete" ? 0.92 : 0 }
    var ready: Bool { !parts.isEmpty }
    static func make(_ i: Invention) -> (Mold, [Part]) {
        let m = Mold.build(i); var l = [Part(kind: nil, pivot: P3(0, 0, 0), mesh: Skin.mesh(m.prims, stuff: m.stuff, detail: 66))]
        for b in m.limbs { var n = 26; if case .mouth = b.kind { n = 44 }; if case .wing = b.kind { n = 44 }; l.append(Part(kind: b.kind, pivot: b.pivot, mesh: Skin.mesh(b.prims, stuff: m.stuff, detail: n, origin: b.pivot))) }
        return (m, l)
    }
    func wear(_ x: (Mold, [Part])) { mold = x.0; parts = x.1; version += 1 }
    var radius: Float { k * max(0.28, mold.side.x) }
    var middle: P3 { p + P3(0, k * 0.5 * (1 - melt * 0.6) + hop, 0) }
    var root: Root { Root(p: p + P3(0, hop, 0) + (shake > 0 ? rnd3(0.006 * k / 0.35) : P3(0, 0, 0)), k: k, tilt: turnY(yaw + turn) * roll) }
    func solids() -> [Solid] {
        guard ready, gone <= 0 else { return [] }
        let r = root, t = SIMD4(tint, 1); var o: [Solid] = []
        for (n, x) in parts.enumerated() where !x.mesh.isEmpty {
            let m = x.mesh; var pl = r, wob: Float = 0.012 + min(0.12, abs(spinV) * 0.004); if inv.stuff == "gelatina" || inv.body == "gosma" { wob = 0.07 }
            if let kind = x.kind {
                var q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1); let w = sin(walk * 9 + { if case let .leg(f) = kind { return f }; return 0 }())
                switch kind {
                case .leg: q = simd_quatf(angle: w * 0.55 * min(1, simd_length(SIMD2(v.x, v.z)) * 5 + dance), axis: P3(1, 0, 0))
                case .arm(let s): q = simd_quatf(angle: (0.10 + 0.08 * sin(age * 2.1) + (dance > 0 || scare > 0 ? 2.1 + 0.4 * sin(age * 11 + s) : 0)) * s, axis: P3(0, 0, 1)) * simd_quatf(angle: -s * w * 0.4 * min(1, simd_length(SIMD2(v.x, v.z)) * 5), axis: P3(1, 0, 0))
                case .wing(let s): let f = inv.motion == "voa" || inv.motion == "orbita" || hop > 0.01 || scare > 0; q = simd_quatf(angle: s * (f ? 0.15 + 0.62 * sin(age * 15) : 0.06 + 0.07 * sin(age * 1.8)), axis: P3(0, 0, 1))
                case .tail: q = simd_quatf(angle: sin(age * (scare > 0 || dance > 0 ? 14 : 4)) * 0.32, axis: P3(0, 1, 0))
                case .wheel: q = simd_quatf(angle: walk * 6, axis: P3(1, 0, 0))
                case .rotor: q = x.pivot.z > 0.4 ? simd_quatf(angle: age * 26, axis: P3(0, 0, 1)) : simd_quatf(angle: age * 26, axis: P3(0, 1, 0))
                case .mouth: break
                }
                var c = x.pivot; c.y *= 1 - melt * 0.76; let sp = 1 + melt * 0.7 * exp(-x.pivot.y * 2.2); c.x *= sp; c.z *= sp
                pl = Root(p: r.out(c), k: k * (1 - melt * 0.25), tilt: r.q * q); wob = 0
            }
            o.append(Solid(key: "cria\(id)-\(n)", version: version, vertices: { m }, tint: t, place: pl, ext: SIMD4(x.kind == nil ? melt : melt * 0.8, wob, seed, red > 0 ? -red : glow)))
        }
        return o
    }
    func items(eye: P3, clock: (Float, Float, Float)) -> [Item] {
        guard ready, gone <= 0 else { return [] }
        let r = root; var o: [Item] = []
        func at(_ q: P3) -> P3 { var c = q; c.y *= 1 - melt * 0.76; let s = 1 + melt * 0.75 * exp(-q.y * 2.2); return r.out(P3(c.x * s, c.y, c.z * s)) }
        let shut = blink < 0.12 && blink > 0
        for e in mold.eyes {
            let c = at(e.p), R = 2 * e.r * k * (scare > 0 ? 1.18 : 1), d = r.q.inverse.act(eye - c), f = simd_normalize(P3(max(-0.55, min(0.55, d.x / max(0.05, simd_length(d)))), max(-0.5, min(0.5, d.y / max(0.05, simd_length(d)))), 0.9)), u = r.q.act(f)
            if shut { o.append(Item(shape: .ball, p: c, q: r.q, s: P3(repeating: R * 1.03), tint: SIMD4(mold.a * tint, 1), ext: SIMD4(0, 0, 0, 0))); continue }
            o.append(Item(shape: .ball, p: c, q: r.q, s: P3(repeating: R), tint: SIMD4(0.98, 0.98, 1, 1), ext: SIMD4(0, 0, 0.08, 0)))
            o.append(Item(shape: .ball, p: c + u * R * 0.235, q: r.q, s: P3(repeating: R * (scare > 0 ? 0.44 : 0.62)), tint: SIMD4(0.03, 0.03, 0.05, 1), shadow: false))
            o.append(Item(shape: .ball, p: c + u * R * 0.47 + r.q.act(P3(-0.13, 0.16, 0.02)) * R, q: r.q, s: P3(repeating: R * 0.15), tint: SIMD4(1, 1, 1, 1), ext: SIMD4(0, 0, 1.2, 0), shadow: false))
        }
        if let d = mold.dial { // ponteiros de verdade
            for (a, l, w, col) in [(clock.0, Float(0.55), Float(0.022), P3(0.07, 0.07, 0.09)), (clock.1, 0.82, 0.015, P3(0.07, 0.07, 0.09)), (clock.2, 0.88, 0.006, P3(0.9, 0.1, 0.1))] {
                let q = simd_quatf(angle: -a, axis: P3(0, 0, 1)), z = P3(0, 0, w < 0.01 ? 0.012 : w < 0.02 ? 0.006 : 0); let droop = 1 - melt * 0.55
                o.append(Item(shape: .box, p: at(d.p + z + q.act(P3(0, d.r * l * 0.42 * droop, 0))), q: r.q * q, s: P3(w * 2, d.r * l * droop, 0.008) * k, tint: SIMD4(col, 1), shadow: false)) }
            o.append(Item(shape: .ball, p: at(d.p + P3(0, 0, 0.012)), s: P3(repeating: 0.02 * k), tint: SIMD4(0.07, 0.07, 0.09, 1), shadow: false))
        }
        return o
    }
}

/// Invente: a pessoa fala, a coisa nasce na frente dela e obedece.
final class CreatorGame: SceneArena, Buttoned {
    let id: Float = 48
    var floor: Float = 1.3, wall: Float = 2.4, events: [String] = []
    private(set) var time: Float = 0
    enum Ear { case off, on, thinking }
    var ear = Ear.off, heard = ""
    /// Ligados pelo aparelho: microfone, inteligência, voz e relógio.
    var onTalk: ((Bool) -> Void)?, think: ((String, Invention?, @escaping (Invention?) -> Void) -> Void)?, speak: ((String, Bool) -> Void)?
    var clock: () -> (h: Int, m: Int, s: Float) = { let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: Date()); return (c.hour ?? 0, c.minute ?? 0, Float(c.second ?? 0) + Float(c.nanosecond ?? 0) / 1e9) }
    var forward = P3(0, 0, -1), sync = false
    private(set) var things: [Thing] = [], chosen: Thing?
    private var past: [[Invention]] = [], smoke = Smoke(), rubble: [Chunk] = [], hands = HandPair(), text = "Aperte Falar e diga o que você quer", textTime: Float = 9, eye = P3(0, 0, 0), swirl: Float = -1, spot = P3(0, -0.1, -1.0), grab: (Thing, P3)?, stretch: (Float, Float)?, ask = 0, album = 0
    static let store = "invente.guardados"
    static var kept: [Invention] { get { (UserDefaults.standard.data(forKey: store)).flatMap { try? JSONDecoder().decode([Invention].self, from: $0) } ?? [] } set { UserDefaults.standard.set(try? JSONEncoder().encode(Array(newValue.suffix(60))), forKey: store) } }
    private let shop = DispatchQueue(label: "molde", qos: .userInitiated)

    func say(_ s: String, _ t: Float = 4) { text = s; textTime = t }
    var buttons: [ArenaButton] {
        [ArenaButton(symbol: "mic.fill", title: { [weak self] in switch self?.ear { case .on: return "Ouvindo… fale agora"; case .thinking: return "Criando…"; default: return "Falar" } }, big: true) { [weak self] in guard let g = self, g.ear != .thinking else { return }; g.onTalk?(g.ear == .off) },
         ArenaButton(symbol: "arrow.uturn.backward", title: { "Desfazer" }) { [weak self] in self?.undo() },
         ArenaButton(symbol: "trash", title: { "Apagar" }) { [weak self] in self?.erase() },
         ArenaButton(symbol: "square.and.arrow.down", title: { "Guardar" }) { [weak self] in self?.keep() },
         ArenaButton(symbol: "archivebox", title: { let n = Self.kept.count; return n == 0 ? "Guardados" : "Guardados (\(n))" }) { [weak self] in self?.bring() }]
    }
    var panelRows: Int { 1 }
    var detail: String? { "Exemplos: “um relógio que derrete”, “um gato com asas que me segue”, “uma geladeira com pernas que foge de mim”. Depois mande mudar: “maior e azul”, “quando eu tocar, ele explode”. Com a pinça você pega; com as duas mãos, estica." }
    var score: (left: String, right: String, message: String) { ("", things.isEmpty ? "" : "\(things.count) \(things.count == 1 ? "criação" : "criações")", ear == .on ? (heard.isEmpty ? "Estou ouvindo…" : "“\(heard)”") : text) }
    var look: SceneLook { var l = SceneLook(); l.center = P3(0, -floor + 0.7, -1.2); l.radius = 2.2; l.shadow = 0.5; return l }

    private func save() { past.append(things.map { var i = $0.inv; i.count = 1; return i }); if past.count > 20 { past.removeFirst() } }
    func undo() { guard let b = past.popLast() else { say("Não tem nada para desfazer", 2); return }
        let old = things; things = []; chosen = nil
        for (n, i) in b.enumerated() { if n < old.count { let t = old[n]; if t.inv.shapeKey != i.shapeKey { shape(t, i) }; t.inv = i; t.reset(); things.append(t) } else { birth(i, at: nil) } }
        chosen = things.last; events.append("sopro"); say("Desfeito", 2) }
    func erase(_ all: Bool = false) { guard !things.isEmpty else { return }; save(); for t in all ? things : [chosen ?? things.last!] { smoke.burst(t.middle, 16, speed: 0.6, size: 0.10 * t.k / 0.35, life: 0.8, tint: P3(0.85, 0.85, 0.95)); things.removeAll { $0 === t } }; chosen = things.last; events.append("sopro"); say(all ? "Apaguei tudo" : "Apaguei", 2) }
    func keep() { guard let t = chosen ?? things.last else { say("Crie alguma coisa primeiro", 2); return }; var k = Self.kept; k.removeAll { $0.name == t.inv.name && $0.shapeKey == t.inv.shapeKey }; k.append(t.inv); Self.kept = k; events.append("sino"); say("\(t.inv.name) está guardado", 3) }
    /// Cada toque traz o próximo guardado.
    func bring() { let k = Self.kept; guard !k.isEmpty else { say("Nada guardado ainda. Crie algo e aperte Guardar", 3); return }; let i = k[(k.count - 1 - album % k.count)]; album += 1; save(); create(i); say(i.name, 3) }

    /// O que a pessoa falou.
    func hear(_ s: String) {
        let s = s.trimmingCharacters(in: .whitespacesAndNewlines); guard s.count > 1 else { ear = .off; say("Não ouvi nada. Aperte Falar de novo", 3); return }
        heard = s; ear = .off
        switch Words.order(s) { case .eraseAll: erase(true); return; case .erase: erase(); return; case .undo: undo(); return; case .keep: keep(); return; default: break }
        let old = Words.edits(s) ? chosen ?? things.last : nil, q = Words.read(s, old?.inv)
        // mudança simples e clara: na hora, sem pensar
        if let t = old, q.useful, Words.plain(s).split(separator: " ").count <= 5, !q.body { save(); change(t, q.inv); return }
        ask += 1; let n = ask; swirl = 0; ear = .thinking; say("“\(s)”", 20); events.append("sopro")
        if old == nil { let d = simd_normalize(P3(forward.x, 0, forward.z) + P3(0, 0, -0.001)); spot = P3(eye.x, 0, eye.z) + d * 1.15 }
        let end: (Invention?) -> Void = { [weak self] r in guard let g = self, g.ask == n, g.ear == .thinking else { return }
            g.ear = .off; g.save(); let i = r.map { Self.blend($0, q, old?.inv) } ?? q.inv
            if r == nil, !q.useful { g.swirl = -1; g.past.removeLast(); g.say("Não entendi. Tente de outro jeito", 4); g.events.append("dor"); return }
            if let t = old { g.swirl = -1; g.change(t, i) } else { g.create(i) } }
        if let think { think(s, old?.inv, end) } else { end(nil) }
    }
    /// O que a pessoa disse com todas as letras vale mais que a imaginação da máquina.
    static func blend(_ a: Invention, _ q: Words.Read, _ old: Invention?) -> Invention {
        var i = a; let k = q.inv
        if q.body { i.body = k.body; for f in k.features where !i.features.contains(f) && !(f.contains("olho") && i.features.contains { $0.contains("olho") }) { i.features.append(f) }; if !q.colors, !k.colors.isEmpty, old == nil, a.colors == Invention().colors { i.colors = k.colors }; if a.stuff == "liso" { i.stuff = k.stuff } }
        if q.colors { i.colors = k.colors }; if q.size { i.size = k.size }; if q.stuff { i.stuff = k.stuff }; if q.motion { i.motion = k.motion }; if q.effect { i.effect = k.effect }; if q.place { i.place = k.place }; if q.count { i.count = k.count } else { i.count = 1 }
        if q.shows { i.shows = k.shows; i.timer = k.timer }
        for f in q.features { if k.features.contains(f) { if !i.features.contains(f) { i.features.append(f) } } else { i.features.removeAll { $0 == f } } }
        if q.rules { for r in k.rules where !i.rules.contains(where: { $0.when == r.when && $0.act == r.act }) { i.rules.insert(r, at: 0) } }
        return i.tidy()
    }
    func create(_ i: Invention) { let n = i.count; var one = i.tidy(); one.count = 1; for j in 0..<n { birth(one, at: n == 1 ? spot : spot + P3((Float(j) - Float(n - 1) / 2) * max(0.28, one.size / 100 * 0.9), 0, Float(j % 2) * -0.2)) }
        swirl = -1; let extra = one.rules.isEmpty ? "" : ". Experimente"; say(one.name + extra, 5) }
    private func birth(_ i: Invention, at q: P3?) {
        if things.count >= 14 { things.removeFirst() }
        let t = Thing(i); var p = q ?? spot; p.y = ground(i, p); t.p = p; t.home = p; t.goal = p; let d = eye - p; t.yaw = atan2(d.x, d.z); things.append(t); chosen = t; shape(t, i)
    }
    private func ground(_ i: Invention, _ p: P3) -> Float { let h = i.size / 100; switch i.place { case "chao": return -floor; case "mesa": return max(-floor, -0.55); case "cabeca": return eye.y + 0.35; default: return max(-floor, eye.y - 0.10 - h * 0.5) } }
    private func shape(_ t: Thing, _ i: Invention) {
        let done: ((Mold, [Thing.Part])) -> Void = { [weak self, weak t] m in guard let g = self, let t else { return }; let first = !t.ready; t.wear(m); if first { t.k = 0.001; t.born = 1; g.events.append("portal") }
            for _ in 0..<26 { let a = uni(0, 6.28), r = t.target * uni(0.2, 0.6); g.smoke.add(t.p + P3(cos(a) * r, uni(0, 1) * t.target, sin(a) * r), P3(cos(a), uni(0.2, 1.2), sin(a)) * 0.5, size: 0.022, grow: 0, life: uni(0.5, 1.1), heat: 0, tint: g.party(), alpha: 1) } }
        if sync { done(Thing.make(i)) } else { shop.async { let m = Thing.make(i); DispatchQueue.main.async { done(m) } } }
    }
    func change(_ t: Thing, _ n: Invention) {
        let i = n.tidy(), o = t.inv; if i.shapeKey != o.shapeKey { shape(t, i); events.append("portal") } else { events.append("ponto") }
        t.inv = i; t.reset(); t.tint = P3(1, 1, 1); if i.place != o.place { t.home.y = ground(i, t.home); t.p.y = t.home.y }; if o.motion == "derrete", i.motion != "derrete" { t.meltGoal = 0 }
        if i.count > 1 { var c = i; c.count = 1; for j in 1..<i.count { birth(c, at: t.p + P3(Float((j + 1) / 2) * (j % 2 == 0 ? -1 : 1) * max(0.28, i.size / 100 * 0.9), 0, 0)) }; t.inv.count = 1 }
        chosen = t; swirl = -1; say(i == o ? "Não achei o que mudar" : "Pronto", 3)
    }
    private func party() -> P3 { [P3(1, 0.45, 0.75), P3(0.4, 0.85, 1), P3(1, 0.85, 0.35), P3(0.6, 1, 0.6), P3(0.75, 0.6, 1)][Int(uni(0, 4.99))] }

    func act(_ t: Thing, _ a: String, _ words: String) {
        switch a {
        case "fala": let c = clock(), s = Words.plain(words).contains("horas") ? "São \(c.h) e \(c.m)" : words.isEmpty ? "Oi!" : words; t.says = s; t.saysTime = 1.6 + Float(s.count) * 0.07; speak?(s, false); t.hopV = max(t.hopV, 0.8)
        case "grita": t.says = words.isEmpty ? "AAAAAAH!" : words.uppercased(); t.saysTime = 2.2; t.scare = 1.6; t.shake = 1.2; t.red = 1; if words.isEmpty { events.append("rugido") } else { speak?(words, true) }
        case "pula": t.hopV = 2.4; events.append("bola")
        case "cresce": t.target = min(2.6, t.target * 1.4); events.append("sopro")
        case "encolhe": t.target = max(0.06, t.target * 0.7); events.append("sopro")
        case "explode": events.append("explode"); let c = t.middle; smoke.burst(c, 22, speed: 1.6, size: 0.16 * t.k / 0.35, life: 0.9, heat: 1); smoke.burst(c, 14, speed: 0.8, size: 0.2 * t.k / 0.35, life: 1.5)
            for n in 0..<26 { rubble.append(Chunk(p: c + rnd3(0.3) * t.k, v: rnd3(1) * 2.2 + P3(0, 1.4, 0), q: turnY(Float(n)), w: rnd3(9), s: P3(uni(0.04, 0.11), uni(0.03, 0.09), uni(0.03, 0.08)) * t.k, tint: n % 3 == 0 ? t.mold.b : t.mold.a, life: uni(1.4, 2.6), shape: n % 2 == 0 ? .box : .ball)) }; t.gone = 2.4
        case "multiplica": if things.count < 12 { var c = t.inv; c.count = 1; let n = Thing(c); n.wear((t.mold, t.parts)); n.p = t.p + P3(uni(-1, 1), 0, uni(-0.3, 0.3)) * (0.2 + t.k); n.home = n.p; n.goal = n.p; n.yaw = t.yaw; n.k = 0.001; n.born = 1; n.target = t.target; things.append(n); events.append("ponto") }
        case "some": smoke.burst(t.middle, 18, speed: 0.6, size: 0.12 * t.k / 0.35, life: 0.8, tint: P3(0.85, 0.85, 0.95)); t.gone = 3; events.append("sopro")
        case "muda de cor": let h = uni(0, 6.28); t.tint = P3(0.65 + 0.6 * cos(h), 0.65 + 0.6 * cos(h + 2.1), 0.65 + 0.6 * cos(h + 4.2)); events.append("ponto")
        case "derrete": t.meltGoal = t.meltGoal > 0.5 ? 0 : 0.92; events.append("splash")
        case "gira": t.spinV = 16; events.append("sopro")
        case "danca": t.dance = 5; events.append("sino")
        case "foge": t.scare = 2.5; t.hopV = 1.2; events.append("susto")
        case "fogo": t.fxAt = 0; burst(t, "fogo", 26); events.append("fogo")
        case "coracoes": burst(t, "coracoes", 14); events.append("sino")
        case "chuva": burst(t, "chuva", 30); events.append("splash")
        case "brilha": t.glow = 1.6; events.append("sino")
        default: break
        }
    }
    private func burst(_ t: Thing, _ fx: String, _ n: Int) { for _ in 0..<n { puff(t, fx) } }
    private struct Bit { var p: P3, v: P3, life: Float, kind: Int, s: Float, c: P3 }
    private var bits: [Bit] = []
    private func puff(_ t: Thing, _ fx: String) {
        let k = t.k, r = t.root, top = r.out(t.mold.top), c = t.middle, w = t.radius
        switch fx {
        case "fogo": let q = t.mold.fire.map { r.out($0) } ?? P3(c.x + uni(-w, w) * 0.7, t.p.y + uni(0.1, 0.9) * k, c.z + uni(-w, w) * 0.7), down = t.inv.body == "foguete"; smoke.add(q + rnd3(0.03) * k, P3(0, (down ? -1 : 1) * uni(0.4, 1.1) * k, 0) + rnd3(0.12) * k, size: uni(0.16, 0.30) * k, grow: -0.12 * k, life: uni(0.35, 0.7), heat: 1, alpha: 0.9, lift: down ? 0 : 0.5 * k)
        case "fumaca": smoke.add(top + rnd3(0.03) * k, P3(0, 0.35 * k, 0) + rnd3(0.05), size: 0.14 * k, grow: 0.22 * k, life: 1.8, tint: P3(0.62, 0.62, 0.66), alpha: 0.4, lift: 0.1)
        case "faiscas": smoke.add(c + rnd3(w), rnd3(0.5) * k, size: 0.03 * max(0.5, k / 0.35), grow: 0, life: 0.6, tint: P3(1, 0.9, 0.5), alpha: 1)
        case "bolhas": bits.append(Bit(p: top + rnd3(0.12) * k, v: P3(uni(-0.05, 0.05), uni(0.10, 0.22), uni(-0.05, 0.05)), life: 3, kind: 1, s: uni(0.03, 0.09) * k, c: P3(0.75, 0.92, 1)))
        case "coracoes": bits.append(Bit(p: top + rnd3(0.15) * k, v: P3(uni(-0.1, 0.1), uni(0.15, 0.3), uni(-0.05, 0.05)), life: 2.2, kind: 2, s: uni(0.06, 0.12) * k, c: P3(1, 0.2, 0.4)))
        case "neve": bits.append(Bit(p: top + P3(uni(-1, 1) * w * 1.6, 0.35 * k, uni(-1, 1) * w * 1.6), v: P3(0, -0.22, 0), life: 3, kind: 3, s: 0.012 * max(0.6, k / 0.35), c: P3(1, 1, 1)))
        case "chuva": bits.append(Bit(p: top + P3(uni(-1, 1) * w * 1.5, 0.35 * k, uni(-1, 1) * w * 1.5), v: P3(0, -1.6, 0), life: 1.2, kind: 4, s: 0.006 * max(0.6, k / 0.35), c: P3(0.55, 0.8, 1)))
        case "arco-iris": let g = t.age * 2.2; for (n, q) in [P3(1, 0.2, 0.2), P3(1, 0.6, 0.1), P3(1, 0.95, 0.2), P3(0.3, 0.9, 0.4), P3(0.2, 0.5, 1), P3(0.6, 0.3, 0.9)].enumerated() { smoke.add(c + P3(cos(g) * (w * 1.5 + Float(n) * 0.018 * k / 0.35), sin(t.age * 1.3) * 0.2 * k, sin(g) * (w * 1.5 + Float(n) * 0.018)), P3(0, 0, 0), size: 0.035 * k / 0.35, grow: 0, life: 1.0, tint: q, alpha: 0.8) }
        default: break
        }
    }

    func update(dt: Float, eye e: P3, hands g: [GameHand]) {
        time += dt; textTime -= dt; eye = e; if textTime < 0, ear == .off { text = things.isEmpty ? "Aperte Falar e diga o que você quer" : "" }
        hands.update(g, eye: e, dt: dt); smoke.update(dt)
        for i in rubble.indices { rubble[i].life -= dt; rubble[i].v.y -= 9 * dt; rubble[i].p += rubble[i].v * dt; rubble[i].q = spin(rubble[i].q, rubble[i].w, dt); if rubble[i].p.y < -floor + 0.02 { rubble[i].p.y = -floor + 0.02; rubble[i].v *= P3(0.6, -0.4, 0.6); rubble[i].w *= 0.6 } }; rubble.removeAll { $0.life <= 0 }
        for i in bits.indices { bits[i].life -= dt; bits[i].p += bits[i].v * dt; if bits[i].kind == 1 || bits[i].kind == 2 { bits[i].p.x += sin(time * 3 + bits[i].s * 900) * 0.05 * dt } }; bits.removeAll { $0.life <= 0 || $0.p.y < -floor }; if bits.count > 160 { bits.removeFirst(bits.count - 160) }
        if swirl >= 0 { swirl += dt; let c = P3(spot.x, eye.y - 0.2, spot.z); for n in 0..<2 { let a = swirl * 5 + Float(n) * .pi, r: Float = 0.20 + 0.05 * sin(swirl * 3); smoke.add(c + P3(cos(a) * r, sin(swirl * 2.3 + Float(n)) * 0.16, sin(a) * r), P3(-sin(a), 0.2, cos(a)) * 0.15, size: 0.024, grow: 0, life: 0.8, tint: party(), alpha: 1) } }
        grabs(dt)
        let look = simd_normalize(forward)
        for t in things { live(t, dt, look) }
    }
    private func grabs(_ dt: Float) {
        for h in hands.h where h.began && grab == nil { if let t = things.filter({ $0.ready && $0.gone <= 0 }).min(by: { simd_length($0.middle - h.pinch) < simd_length($1.middle - h.pinch) }), simd_length(t.middle - h.pinch) < max(0.13, t.k * 0.62) { grab = (t, t.p - h.pinch); t.held = true; chosen = t; events.append("toque") } }
        guard let (t, off) = grab else { return }
        let on = hands.h.filter { $0.pinching }
        if on.count == 2 { let d = max(0.03, simd_length(on[0].pinch - on[1].pinch)); if let s = stretch { t.target = max(0.06, min(2.6, s.1 * d / s.0)); t.inv.size = t.target * 100; t.k += (t.target - t.k) * min(1, dt * 14) } else { stretch = (d, t.target) } } else { stretch = nil }
        if let h = on.first { let goal = h.pinch + off; t.v = (goal - t.p) * min(1, dt * 16) / max(dt, 0.001); t.p += (goal - t.p) * min(1, dt * 16) } else { t.held = false; grab = nil; t.home = t.p; t.goal = t.p; t.v = P3(0, 0, 0); events.append("ponto") }
    }
    private func live(_ t: Thing, _ dt: Float, _ look: P3) {
        guard t.ready else { return }
        t.age += dt; if t.gone > 0 { t.gone -= dt; if t.gone <= 0 { t.k = 0.001; t.born = 1; events.append("portal") }; return }
        // nasce com um pulinho de tamanho
        t.born = max(0, t.born - dt * 1.4); let over = 1 + 0.25 * sin((1 - t.born) * .pi * 3) * t.born; t.k += (t.target * over - t.k) * min(1, dt * 9)
        t.melt += (t.meltGoal - t.melt) * min(1, dt * (t.meltGoal > t.melt ? 0.35 : 2)); if t.inv.motion == "derrete", t.melt > 0.86 { t.meltGoal = 0.02 } else if t.inv.motion == "derrete", t.melt < 0.05 { t.meltGoal = 0.92 }
        t.saysTime -= dt; t.scare = max(0, t.scare - dt); t.shake = max(0, t.shake - dt); t.red = max(0, t.red - dt * 0.8); t.glow = max(0, t.glow - dt * 0.7); t.dance = max(0, t.dance - dt); t.blink -= dt; if t.blink < 0 { t.blink = uni(1.6, 4.5) }
        t.spinV *= max(0, 1 - dt * 1.6); t.turn += t.spinV * dt; if abs(t.spinV) < 0.2, t.inv.motion != "gira" { t.turn -= t.turn * min(1, dt * 3) }
        if t.hop > 0 || t.hopV > 0 { t.hop += t.hopV * dt * max(0.5, t.k * 1.6); t.hopV -= 7.5 * dt; if t.hop <= 0 { t.hop = 0; t.hopV = 0 } }
        if t.inv.shows == "contagem", t.left > 0 { t.left -= dt; if t.left <= 0 { t.left = 0; t.rang = true } }
        if !t.held { move(t, dt) }
        if t.inv.effect != "nada" || t.mold.fire != nil { t.fxAt -= dt; if t.fxAt < 0 { let f = t.inv.effect != "nada" ? t.inv.effect : "fogo"; if f != "fogo" || t.inv.body != "foguete" || true { puff(t, f) }; t.fxAt = ["fogo": 0.035, "fumaca": 0.11, "faiscas": 0.05, "bolhas": 0.22, "coracoes": 0.35, "neve": 0.06, "chuva": 0.03, "arco-iris": 0.06][f] ?? 0.1 } }
        // regras
        let c = t.middle, d = simd_length(c - eye), seen = simd_dot(simd_normalize(c - eye), look) > 0.94, touch = hands.h.contains { $0.on && min(simd_length($0.tip - c), simd_length($0.palm - c)) < max(0.07, t.k * 0.48) }
        if touch { chosen = t }
        for (n, r) in t.inv.rules.enumerated() where n < t.cool.count {
            t.cool[n] -= dt; t.since[n] += dt; var on = false
            switch r.when { case "toca": on = touch; case "perto": on = d < 0.65; case "longe": on = d > 2.0; case "olha": on = seen; case "nao olha": on = !seen; case "fim da contagem": on = t.rang; default: on = t.since[n] > max(2, r.every > 0 ? r.every : 8); if on { t.since[n] = 0; t.armed[n] = true } }
            // o olhar precisa durar um pouco
            if r.when == "olha" || r.when == "nao olha" { if on { if t.since[n] < 0.7 { on = false } } else { t.since[n] = 0; t.armed[n] = true; continue } }
            if on, t.armed[n], t.cool[n] <= 0 { t.armed[n] = false; t.cool[n] = r.act == "explode" || r.act == "some" ? 4 : 1.1; act(t, r.act, r.text); if r.when == "fim da contagem" { t.rang = false; t.left = 0 } } else if !on { t.armed[n] = true }
        }
    }
    private func move(_ t: Thing, _ dt: Float) {
        let air = t.inv.place == "ar", flat = P3(t.p.x - eye.x, 0, t.p.z - eye.z), d = max(0.01, simd_length(flat)), away = flat / d, was = t.p; var want = t.p, speed: Float = 0.7, face: Float?
        let m = t.scare > 0 && t.inv.rules.contains(where: { $0.act == "foge" }) ? "foge" : t.dance > 0 ? "danca" : t.inv.motion
        t.roll = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        if t.inv.place == "mao", let h = hands.h.first(where: { $0.on }) { want = h.palm + P3(0, 0.05, 0); speed = 4 } else if t.inv.place == "cabeca" { want = eye + P3(0, 0.28, 0) + simd_normalize(P3(forward.x, 0, forward.z)) * 0.55; speed = 1.5 } else {
            switch m {
            case "segue": if d > 0.95 { want = P3(eye.x, t.p.y, eye.z) + away * 0.9 }; speed = 0.8
            case "foge": if d < (t.scare > 0 ? 2.6 : 1.6) { let side = P3(-away.z, 0, away.x) * (sin(t.age * 0.7 + t.seed) > 0 ? 1 : -1); want = t.p + (away + side * 0.6) * 0.5; if simd_length(want) > 2.6 { want = t.p + side * 0.6 - away * 0.1 }; speed = t.scare > 0 ? 1.6 : 1.0 }
            case "anda": t.rest -= dt; if t.rest < 0 { t.rest = uni(2, 5); let a = uni(-1.1, 1.1), r = uni(0.9, 2.0); t.goal = P3(sin(a) * r, t.home.y, -cos(a) * r) }; want = t.goal; speed = 0.35
            case "orbita": let a = t.age * 0.9; want = eye + P3(sin(a) * 1.05, -0.12 - t.k * 0.5 + 0.1 * sin(t.age * 1.7), -cos(a) * 1.05); speed = 2.5
            case "voa": let a = t.age * 0.55 + t.seed; want = P3(sin(a) * 1.2, eye.y - t.k * 0.3 + 0.28 * sin(a * 2.3), -1.55 + cos(a * 1.4) * 0.6); speed = 1.2
            case "gira": t.turn += dt * 1.6; want = t.home
            case "pula": if t.hop <= 0 { t.hopV = 1.9 }; want = t.home
            case "danca": want = t.home; let b = t.age * 7.2; t.roll = simd_quatf(angle: 0.20 * sin(b), axis: P3(0, 0, 1)); if t.hop <= 0 { t.hopV = 0.9 }; face = atan2(-away.x, -away.z) + 0.5 * sin(b * 0.5)
            case "treme": t.shake = 0.1; want = t.home
            default: want = t.home
            }
            if air, !["orbita", "voa"].contains(m) { want.y = t.home.y + 0.018 * sin(t.age * 1.6 + t.seed) } else if !air { want.y = t.home.y }
        }
        let q = want - t.p, l = simd_length(q), s = min(l * 4, speed); if l > 1e-4 { let g = q / l * s; t.v += (g - t.v) * min(1, dt * 7) } else { t.v *= max(0, 1 - dt * 7) }
        t.p += t.v * dt; if t.p.y < -floor { t.p.y = -floor }
        let go = P3(t.p.x - was.x, 0, t.p.z - was.z), dist = simd_length(go); t.walk += dist / max(0.06, t.k)
        // vira para onde anda; parado, olha para a pessoa
        let a = face ?? (dist / max(dt, 0.001) > 0.10 ? atan2(go.x, go.z) : atan2(-away.x, -away.z)); var da = (a - t.yaw).truncatingRemainder(dividingBy: 2 * .pi); if da > .pi { da -= 2 * .pi }; if da < -.pi { da += 2 * .pi }; t.yaw += da * min(1, dt * 5)
        if t.inv.motion == "voa" || t.inv.motion == "orbita" { t.roll = simd_quatf(angle: max(-0.4, min(0.4, -da * 0.5)), axis: P3(0, 0, 1)) }
        if t.inv.motion == "segue" || m == "foge" || m == "anda", !air, t.hop <= 0, dist / max(dt, 0.001) > 0.2, !t.mold.limbs.contains(where: { switch $0.kind { case .leg, .wheel: return true; default: return false } }) { t.hopV = 0.9 } // sem pernas, vai aos pulinhos
    }
    var solids: [Solid] { things.flatMap { $0.solids() } }
    func items(eye: P3) -> [Item] {
        let c = clock(), s = c.s / 60, m = (Float(c.m) + s) / 60, h = (Float(c.h % 12) + m) / 12, w = (h * 2 * Float.pi, m * 2 * Float.pi, (c.s.rounded(.down)) / 60 * 2 * Float.pi)
        var o = things.flatMap { $0.items(eye: eye, clock: w) }
        for r in rubble { o.append(Item(shape: r.shape, p: r.p, q: r.q, s: r.s * min(1, r.life * 2), tint: SIMD4(r.tint, 1))) }
        for b in bits { let k = min(1, b.life * 2)
            switch b.kind { case 1: o.append(Item(shape: .ball, p: b.p, s: P3(repeating: b.s * k), tint: SIMD4(b.c, 0.35), ext: SIMD4(0, 0, 0, 0), soft: true, shadow: false))
            case 2: let f = eye - b.p, q = turnY(atan2(f.x, f.z)); for x: Float in [1, -1] { o.append(Item(shape: .ball, p: b.p + q.act(P3(0.24 * x, 0.12, 0)) * b.s, q: q * simd_quatf(angle: 0.7 * x, axis: P3(0, 0, 1)), s: P3(0.34, 0.58, 0.28) * b.s * k, tint: SIMD4(b.c, 1), ext: SIMD4(0, 0, 0.3, 0), shadow: false)) }
            case 4: o.append(Item(shape: .ball, p: b.p, s: P3(b.s * 0.6, b.s * 5, b.s * 0.6), tint: SIMD4(b.c, 1), ext: SIMD4(0, 0, 0.4, 0), shadow: false))
            default: o.append(Item(shape: .ball, p: b.p, s: P3(repeating: b.s * k), tint: SIMD4(b.c, 1), ext: SIMD4(0, 0, 0.6, 0), shadow: false)) } }
        return o + smoke.items(eye: eye)
    }
    /// O que aparece escrito em cima: fala, contagem, hora ou texto.
    var sign: (text: String, at: P3)? {
        let l = things.filter { $0.ready && $0.gone <= 0 }
        func up(_ t: Thing) -> P3 { t.p + P3(0, t.k * (t.mold.top.y * (1 - t.melt * 0.7)) + t.hop + 0.09 + t.k * 0.08, 0) }
        if let t = l.last(where: { $0.saysTime > 0 }) { return (t.says, up(t)) }
        for t in ([chosen].compactMap { $0 } + l).filter({ x in l.contains { $0 === x } }) {
            if t.inv.shows == "contagem", t.left > 0 { let n = Int(t.left.rounded(.up)); return (n >= 60 ? String(format: "%d:%02d", n / 60, n % 60) : "\(n)", up(t)) }
            if t.inv.shows == "hora", t.mold.dial == nil { let c = clock(); return (String(format: "%d:%02d", c.h, c.m), up(t)) }
            if t.inv.shows == "texto", !t.inv.text.isEmpty { return (t.inv.text, up(t)) } }
        return nil
    }
    func put(_ t: Thing, _ p: P3) { t.p = p; t.home = p; t.goal = p; let d = eye - p; t.yaw = atan2(d.x, d.z); things.append(t); chosen = t }
    func demo(_ s: [String]) { sync = true; think = nil; floor = 1.3; for (n, x) in s.enumerated() { spot = P3((Float(n) - Float(s.count - 1) / 2) * 0.55, 0, -1.25); let q = Words.read(x, nil); create(q.inv) } }
}
