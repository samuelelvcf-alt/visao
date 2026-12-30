import Foundation
import Network

/// Mini-site que o próprio iPhone abre na rede de casa: o computador entra nele e manda objetos.
final class PCServer {
    static let shared = PCServer()
    /// Número que faz parte do endereço, para ninguém de fora entrar.
    let pin = String(Int.random(in: 1000...9999))
    private(set) var port: UInt16 = 0
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "computador")
    /// Chega na fila principal: caminho e corpo → resposta.
    var handle: ((_ path: String, _ query: [String: String], _ body: Data) -> (Int, String, Data))?
    var changed: (() -> Void)?

    func start() {
        guard listener == nil else { return }
        open(port: 8080)
    }
    private func open(port p: UInt16) {
        let o = NWParameters.tcp; o.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: o, on: p == 0 ? .any : NWEndpoint.Port(rawValue: p)!) else { return }
        listener = l
        l.newConnectionHandler = { [weak self] c in self?.serve(c) }
        l.stateUpdateHandler = { [weak self] s in
            switch s {
            case .ready: DispatchQueue.main.async { self?.port = l.port?.rawValue ?? p; self?.changed?() }
            case .failed: l.cancel(); if p != 0 { self?.open(port: 0) }
            default: break
            }
        }
        l.start(queue: queue)
    }
    func stop() { listener?.cancel(); listener = nil; port = 0 }
    /// "192.168.0.12:8080/4821"
    var address: String? { guard port > 0, let ip = Self.wifi() else { return nil }; return "\(ip):\(port)/\(pin)" }

    static func wifi() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&list) == 0 else { return nil }; defer { freeifaddrs(list) }
        var p = list, best: String?
        while let i = p { p = i.pointee.ifa_next
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), String(cString: i.pointee.ifa_name).hasPrefix("en") else { continue }
            var h = [CChar](repeating: 0, count: Int(NI_MAXHOST)); getnameinfo(a, socklen_t(a.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST)
            let s = String(cString: h); if best == nil || String(cString: i.pointee.ifa_name) == "en0" { best = s } }
        return best
    }
    private func serve(_ c: NWConnection) {
        c.start(queue: queue)
        var all = Data()
        // desiste de quem fica pendurado
        queue.asyncAfter(deadline: .now() + 20) { c.cancel() }
        func more() {
            c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] d, _, end, e in
                if let d { all.append(d) }
                guard all.count < 3_000_000 else { c.cancel(); return }
                if let r = Self.parse(all) { self?.answer(c, r) } else if end || e != nil { c.cancel() } else { more() }
            }
        }
        more()
    }
    struct Request { var method: String, path: String, query: [String: String], body: Data }
    /// nil enquanto ainda falta chegar coisa.
    static func parse(_ d: Data) -> Request? {
        guard let r = d.range(of: Data("\r\n\r\n".utf8)), let head = String(data: d[d.startIndex..<r.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n"), first = lines[0].split(separator: " "); guard first.count >= 2 else { return Request(method: "", path: "", query: [:], body: Data()) }
        let n = lines.dropFirst().first { $0.lowercased().hasPrefix("content-length:") }.flatMap { Int($0.split(separator: ":")[1].trimmingCharacters(in: .whitespaces)) } ?? 0
        let body = d[r.upperBound...]; guard body.count >= n else { return nil }
        let u = URLComponents(string: String(first[1])); var q: [String: String] = [:]; for i in u?.queryItems ?? [] { q[i.name] = i.value ?? "" }
        return Request(method: String(first[0]), path: u?.path ?? "/", query: q, body: Data(body.prefix(max(0, n))))
    }
    private func answer(_ c: NWConnection, _ r: Request) {
        DispatchQueue.main.async {
            var code = 404, type = "text/plain; charset=utf-8", data = Data("Confira o número no fim do endereço que aparece no Vision.".utf8)
            let base = "/" + self.pin
            if r.path == base || r.path.hasPrefix(base + "/"), let h = self.handle { (code, type, data) = h(String(r.path.dropFirst(base.count)), r.query, r.body) }
            var out = Data("HTTP/1.1 \(code) \(code == 200 ? "OK" : "Erro")\r\nContent-Type: \(type)\r\nContent-Length: \(data.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n".utf8); out.append(data)
            c.send(content: out, completion: .contentProcessed { _ in c.cancel() })
        }
    }
}

/// O que o site do computador pode pedir.
enum PCSite {
    private static var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("objetos.json") }
    private static var recipes: [Recipe] = []
    static func load() {
        guard recipes.isEmpty, let d = try? Data(contentsOf: file), let r = try? JSONDecoder().decode([Recipe].self, from: d) else { return }
        recipes = r; rebuild()
    }
    private static func rebuild() { OpenUpGame.sent = recipes.enumerated().compactMap { i, r in OpenUpGame.sent.first { $0.key.hasSuffix(r.name) && $0.pieces.count == min(60, r.parts.count) } ?? r.build(key: "pc\(UUID().uuidString.prefix(6))-\(r.name)") } }
    static func add(_ d: Data) -> Exploded? {
        guard let r = try? JSONDecoder().decode(Recipe.self, from: d), let e = r.build(key: "pc\(UUID().uuidString.prefix(6))-\(r.name)") else { return nil }
        recipes.removeAll { $0.name == r.name }; OpenUpGame.sent.removeAll { $0.name == e.name }
        recipes.insert(r, at: 0); OpenUpGame.sent.insert(e, at: 0)
        if recipes.count > 14 { recipes.removeLast(); OpenUpGame.sent.removeLast() }
        try? JSONEncoder().encode(recipes).write(to: file)
        return e
    }
    static func remove(_ i: Int) { guard recipes.indices.contains(i) else { return }; let n = recipes.remove(at: i).name; OpenUpGame.sent.removeAll { $0.name == String(n.prefix(60)) }; try? JSONEncoder().encode(recipes).write(to: file) }
    private static func json(_ o: Any) -> (Int, String, Data) { (200, "application/json", (try? JSONSerialization.data(withJSONObject: o)) ?? Data()) }

    static func handle(_ path: String, _ q: [String: String], _ body: Data, game: () -> OpenUpGame?) -> (Int, String, Data) {
        let all = OpenUpGame.all, i = q["i"].flatMap(Int.init) ?? -1
        switch path {
        case "", "/":
            guard let u = Bundle(for: PCServer.self).url(forResource: "Site", withExtension: "html"), let d = try? Data(contentsOf: u) else { return (500, "text/plain", Data("Falta a página".utf8)) }
            return (200, "text/html; charset=utf-8", d)
        case "/lista": return json(["agora": all.firstIndex { $0 === game()?.thing } ?? -1, "objetos": all.enumerated().map { ["nome": $1.name, "sobre": $1.about, "pecas": $1.pieces.count, "meu": $0 < OpenUpGame.sent.count] }])
        case "/malha":
            guard all.indices.contains(i) else { return (404, "text/plain", Data()) }
            return json(["nome": all[i].name, "sobre": all[i].about, "pecas": all[i].pieces.map { p -> [String: Any] in
                var f = [Float](); f.reserveCapacity(p.mesh.count * 9); for v in p.mesh { f += [v.p.x, v.p.y, v.p.z, v.n.x, v.n.y, v.n.z, v.c.x, v.c.y, v.c.z] }
                return ["nome": p.name, "info": p.info, "vidro": p.glass, "terra": p.mesh.first?.u.z == 21, "lugar": [p.home.x, p.home.y, p.home.z], "sai": [p.out.x, p.out.y, p.out.z], "giro": [p.q.vector.x, p.q.vector.y, p.q.vector.z, p.q.vector.w], "m": f.withUnsafeBytes { Data($0) }.base64EncodedString()]
            }])
        case "/mostrar": guard all.indices.contains(i), let g = game() else { return (409, "text/plain; charset=utf-8", Data("Abra o Por Dentro no Vision.".utf8)) }; g.show(all[i]); return json(["ok": true])
        case "/abrir": guard let g = game() else { return (409, "text/plain", Data()) }; if (g.goal > 0.5) != (q["v"] == "1") { g.toggle() }; return json(["ok": true])
        case "/apagar": remove(i); return json(["ok": true])
        case "/objeto":
            guard let e = add(body) else { return (400, "text/plain; charset=utf-8", Data("Não entendi o objeto que a IA fez. Tente de novo.".utf8)) }
            game()?.show(e); return json(["ok": true, "pecas": e.pieces.count])
        default: return (404, "text/plain", Data())
        }
    }
}
