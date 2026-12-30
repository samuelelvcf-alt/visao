import Foundation

/// Melodias de compositores antigos (domínio público), tocadas pelos instrumentos do app com batida de dança.
struct Classic {
    var name: String, by: String, bpm: Double
    /// nota (MIDI, 0 = silêncio) e quantas batidas dura.
    var tune: [(Int, Double)]
    /// baixo de cada duas batidas.
    var bass: [Int], minor: [Bool]
    static let all: [Classic] = [
        Classic(name: "Ode à Alegria", by: "Beethoven", bpm: 116,
                tune: n("66 66 67 69 69 67 66 64 62 62 64 66 66:1.5 64:.5 64:2 66 66 67 69 69 67 66 64 62 62 64 66 64:1.5 62:.5 62:2 64 64 66 62 64 66:.5 67:.5 66 62 64 66:.5 67:.5 66 64 62 64 57:2 66 66 67 69 69 67 66 64 62 62 64 66 64:1.5 62:.5 62:2"),
                bass: [50, 50, 45, 45, 50, 50, 45, 45, 50, 50, 45, 45, 50, 45, 50, 50, 45, 50, 45, 50, 45, 50, 40, 45, 50, 50, 45, 45, 50, 45, 50, 50], minor: []),
        Classic(name: "Can-Can", by: "Offenbach", bpm: 126,
                tune: n("72:2 74:.5 77:.5 76:.5 74:.5 79 79 79:.5 81:.5 76:.5 77:.5 74 74 74:.5 77:.5 76:.5 74:.5 72:.5 84:.5 83:.5 81:.5 79:.5 77:.5 76:.5 74:.5 72:2 74:.5 77:.5 76:.5 74:.5 79 79 79:.5 81:.5 76:.5 77:.5 74 74 74:.5 77:.5 76:.5 74:.5 72:.5 79:.5 74:.5 76:.5 72:2"),
                bass: [48, 43, 48, 48, 43, 43, 48, 43, 48, 43, 48, 48, 43, 43, 48, 48], minor: []),
        Classic(name: "O Rei da Montanha", by: "Grieg", bpm: 128,
                tune: n("59:.5 61:.5 62:.5 64:.5 66:.5 62:.5 66 65:.5 61:.5 65 64:.5 60:.5 64 59:.5 61:.5 62:.5 64:.5 66:.5 62:.5 66:.5 71:.5 69:.5 66:.5 62:.5 66:.5 69:2 66:.5 68:.5 70:.5 71:.5 73:.5 70:.5 73 74:.5 70:.5 74 73:.5 70:.5 73 66:.5 68:.5 70:.5 71:.5 73:.5 70:.5 73 74:.5 70:.5 74 73:2"),
                bass: [47, 47, 49, 48, 47, 47, 50, 50, 42, 42, 46, 42, 42, 42, 46, 42], minor: [true, true, false, false, true, true, false, false, false, false, false, false, false, false, false, false]),
        Classic(name: "Marcha Turca", by: "Mozart", bpm: 120,
                tune: n("71:.25 69:.25 68:.25 69:.25 72 74:.25 72:.25 71:.25 72:.25 76 77:.25 76:.25 75:.25 76:.25 83:.25 81:.25 80:.25 81:.25 83:.25 81:.25 80:.25 81:.25 84 81:.5 84:.5 83:.5 81:.5 79:.5 81:.5 83:.5 81:.5 79:.5 81:.5 83:.5 81:.5 79:.5 78:.5 76:2 0"),
                bass: [45, 45, 45, 45, 40, 45, 40, 40], minor: [true, true, true, true, true, true, true, true]),
        Classic(name: "Pequena Serenata", by: "Mozart", bpm: 122,
                tune: n("67 0:.5 62:.5 67 0:.5 62:.5 67:.5 62:.5 67:.5 71:.5 74 0 72 0:.5 69:.5 72 0:.5 69:.5 72:.5 69:.5 66:.5 69:.5 62 0 67 0:.5 62:.5 67 0:.5 62:.5 67:.5 71:.5 74:.5 79:.5 78 0 76 0:.5 72:.5 74 0:.5 71:.5 72:.5 69:.5 66:.5 69:.5 67 0"),
                bass: [43, 43, 43, 43, 50, 50, 50, 50, 43, 43, 43, 50, 48, 43, 50, 43], minor: []),
        Classic(name: "Primavera", by: "Vivaldi", bpm: 108,
                tune: n("64 68 68 68 66:.5 64:.5 71:2 71:.5 69:.5 68 68 68 66:.5 64:.5 71:2 71:.5 69:.5 68:.5 69:.5 71 69 68 66:2 0"),
                bass: [40, 40, 40, 40, 40, 40, 40, 40, 40, 45, 47, 47], minor: [])
    ]
    private static func n(_ s: String) -> [(Int, Double)] { s.split(separator: " ").map { let p = $0.split(separator: ":"); return (Int(p[0])!, p.count > 1 ? Double(p[1])! : 1) } }
    var beats: Double { tune.reduce(0) { $0 + $1.1 } }
    /// Volta a melodia até passar de um minuto e meio, trocando de instrumento.
    func sounds() -> (list: [Tune.Sound], length: Double) {
        let b = 60 / bpm, one = (beats / 4).rounded(.up) * 4, laps = max(2, Int((95 / b / one).rounded(.up))), intro = 8.0
        var o: [Tune.Sound] = []
        let total = intro + Double(laps) * one
        for i in 0..<Int(total) {
            let t = Double(i) * b, soft = Double(i) < intro / 2
            o.append(.init(t: t, voice: .kick, level: 0.60)); if i % 2 == 1, !soft { o.append(.init(t: t, voice: .clap, level: 0.30)) }
            o.append(.init(t: t + b / 2, voice: .shaker, level: 0.11))
        }
        for lap in 0..<laps {
            var t = intro + Double(lap) * one; let start = t, voice: Tune.Voice = lap % 2 == 0 ? .pluck : .bell
            for (k, d) in tune { if k > 0 { o.append(.init(t: t * b, voice: voice, key: k, level: voice == .bell ? 0.28 : 0.36, long: max(0.3, d * b))); if lap % 3 == 2 { o.append(.init(t: t * b, voice: .pluck, key: k - 12, level: 0.16, long: d * b)) } }; t += d }
            for i in 0..<Int(one / 2) {
                let r = bass[i % bass.count], m = minor.isEmpty ? false : minor[i % minor.count], at = (start + Double(i) * 2) * b
                o.append(.init(t: at, voice: .bass, key: r - 12, level: 0.36, long: b * 0.8)); o.append(.init(t: at + b * 1.5, voice: .bass, key: r - 12, level: 0.28, long: b * 0.4))
                for x in [0, m ? 3 : 4, 7] { o.append(.init(t: at, voice: .pad, key: r + 12 + x, level: 0.07, long: b * 2)) }
            }
        }
        return (o.sorted { $0.t < $1.t }, total * b + 2)
    }
}

/// As músicas para dançar. As gravações tocam no YouTube; aqui só ficam o nome e a velocidade.
struct SongShelf {
    var name: String, songs: [Song]
    /// O catálogo grande fica no arquivo Musicas.txt: "#aba|cenário" e depois "música|artista|batidas|cenário".
    static let web: [SongShelf] = {
        final class Marker {}
        guard let u = Bundle(for: Marker.self).url(forResource: "Musicas", withExtension: "txt"), let t = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return read(t)
    }()
    static func read(_ t: String) -> [SongShelf] {
        var o: [SongShelf] = [], place = 0
        for l in t.split(separator: "\n") {
            let p = l.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            if l.hasPrefix("#") { place = p.count > 1 ? Int(p[1]) ?? 0 : 0; o.append(SongShelf(name: String(p[0].dropFirst()), songs: [])) } else if p.count > 2, !o.isEmpty { o[o.count - 1].songs.append(Song(name: p[0], by: p[1], bpm: Double(p[2]) ?? 0, scene: p.count > 3 ? Int(p[3]) ?? place : place)) }
        }
        return o
    }
    static var home: [Song] {
        Classic.all.enumerated().map { Song(name: $1.name, by: $1.by, bpm: $1.bpm, kind: .classic($0), scene: $1.name == "Primavera" ? 0 : 4) } + Tune.all.enumerated().map { Song(name: $1.name, by: "feita pelo Vision", bpm: $1.bpm, kind: .tune($0), scene: $0 % 5) }
    }
    static let sounds = ["mp3", "m4a", "wav", "aac", "aif", "aiff", "caf", "flac"]
    /// Arquivos que a pessoa colocou na pasta do app.
    static func files(_ dir: URL? = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first) -> [Song] {
        guard let d = dir, let l = try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil) else { return [] }
        return l.filter { sounds.contains($0.pathExtension.lowercased()) }.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { Song(name: $0.deletingPathExtension().lastPathComponent, by: "no iPhone", bpm: 0, kind: .file($0.lastPathComponent)) }
    }
}
