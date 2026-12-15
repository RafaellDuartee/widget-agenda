// Login com o Google (OAuth para aplicativo de computador, com PKCE e retorno em 127.0.0.1).
// Os tokens ficam em ~/Library/Application Support/AgendaPrivado/auth.json, com permissao 0600.
// Nao usamos o Chaveiro porque, com assinatura ad hoc, cada versao nova pediria autorizacao de novo.

import Foundation
import AppKit
import CryptoKit

enum AgendaError: Error, LocalizedError {
    case notConfigured
    case needsSignIn
    case oauth(String)
    case http(Int, String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "A credencial do Google ainda não foi configurada."
        case .needsSignIn: return "É preciso entrar com o Google de novo."
        case .oauth(let m): return m
        case .http(let code, let m): return m.isEmpty ? "Erro \(code) do Google." : m
        case .cancelled: return "Login cancelado."
        }
    }
}

func describeError(_ error: Error) -> String {
    if let u = error as? URLError {
        switch u.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return "Sem conexão com a internet."
        default:
            break
        }
    }
    return error.localizedDescription
}

struct AuthState: Codable {
    var clientId: String = ""
    var clientSecret: String = ""
    var refreshToken: String? = nil
    var accessToken: String? = nil
    var expiresAt: Double = 0
}

@MainActor
final class GoogleAuth {
    private(set) var state = AuthState()
    private let fileURL: URL
    private var activeServer: LoopbackServer?

    init(load: Bool = true) {
        fileURL = AgendaPaths.privateDir().appendingPathComponent("auth.json")
        if load { loadFromDisk() }
    }

    var hasClient: Bool { !state.clientId.isEmpty && !state.clientSecret.isEmpty }
    var isSignedIn: Bool { state.refreshToken != nil }

    // MARK: Arquivo

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: fileURL),
              let s = try? JSONDecoder().decode(AuthState.self, from: data) else { return }
        state = s
    }

    private func save() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        guard let data = try? JSONEncoder().encode(state) else { return }
        let tmp = dir.appendingPathComponent("auth.json.tmp")
        try? FileManager.default.removeItem(at: tmp)
        guard FileManager.default.createFile(atPath: tmp.path, contents: data,
                                             attributes: [.posixPermissions: 0o600]) else { return }
        try? FileManager.default.removeItem(at: fileURL)
        try? FileManager.default.moveItem(at: tmp, to: fileURL)
    }

    // MARK: Credencial do Google Cloud

    private struct ClientFile: Decodable {
        struct Inner: Decodable {
            let client_id: String
            let client_secret: String?
        }
        let installed: Inner?
        let web: Inner?
    }

    // Aceita o JSON baixado do Google Cloud (tipo "App para computador").
    func importClientJSON(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        guard let file = try? JSONDecoder().decode(ClientFile.self, from: data),
              let inner = file.installed ?? file.web else {
            throw AgendaError.oauth("Esse arquivo não parece ser a credencial do Google.")
        }
        guard let secret = inner.client_secret, !secret.isEmpty else {
            throw AgendaError.oauth("A credencial não tem client secret. Crie uma do tipo App para computador.")
        }
        setClient(id: inner.client_id, secret: secret)
    }

    func setClient(id: String, secret: String) {
        let cid = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let sec = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if cid != state.clientId {
            state.refreshToken = nil
            state.accessToken = nil
            state.expiresAt = 0
        }
        state.clientId = cid
        state.clientSecret = sec
        save()
    }

    func signOut() {
        state.refreshToken = nil
        state.accessToken = nil
        state.expiresAt = 0
        save()
    }

    func forgetClient() {
        state = AuthState()
        save()
    }

    // MARK: Fluxo de login

    // Encerra a espera de um login em andamento (por exemplo, a pagina do Google deu erro).
    func cancelSignIn() {
        activeServer?.cancel()
    }

    func signIn() async throws {
        guard hasClient else { throw AgendaError.notConfigured }
        let verifier = Self.randomString(64)
        let challenge = Self.base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
        let stateParam = Self.randomString(24)

        let server = try LoopbackServer()
        activeServer = server
        defer {
            server.close()
            if activeServer === server { activeServer = nil }
        }
        let redirect = "http://127.0.0.1:\(server.port)"

        var comps = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        comps.queryItems = [
            URLQueryItem(name: "client_id", value: state.clientId),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "https://www.googleapis.com/auth/calendar.readonly"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: stateParam),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent")
        ]
        guard let authURL = comps.url else { throw AgendaError.oauth("Não consegui montar o endereço de login.") }
        NSWorkspace.shared.open(authURL)

        let query: [String: String]? = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                cont.resume(returning: server.waitForCallback(timeout: 300))
            }
        }
        guard let q = query else {
            if server.wasCancelled { throw AgendaError.cancelled }
            throw AgendaError.oauth("O tempo para entrar acabou. Tente de novo.")
        }
        if let err = q["error"] {
            throw AgendaError.oauth(err == "access_denied" ? "O acesso foi negado na tela do Google." : "Erro do Google: \(err)")
        }
        guard q["state"] == stateParam, let code = q["code"] else {
            throw AgendaError.oauth("Resposta inesperada do Google. Tente de novo.")
        }
        let json = try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "code_verifier": verifier,
            "redirect_uri": redirect
        ])
        apply(json)
        guard state.refreshToken != nil else {
            throw AgendaError.oauth("O Google não devolveu a permissão de acesso contínuo. Tente de novo.")
        }
        save()
    }

    // Token de acesso valido, renovado se faltar menos de 90 segundos.
    func accessToken() async throws -> String {
        guard hasClient else { throw AgendaError.notConfigured }
        guard let refresh = state.refreshToken else { throw AgendaError.needsSignIn }
        if let t = state.accessToken, state.expiresAt > Date().timeIntervalSince1970 + 90 { return t }
        do {
            let json = try await tokenRequest(["grant_type": "refresh_token", "refresh_token": refresh])
            apply(json)
            save()
        } catch AgendaError.needsSignIn {
            state.refreshToken = nil
            state.accessToken = nil
            save()
            throw AgendaError.needsSignIn
        }
        guard let t = state.accessToken else { throw AgendaError.needsSignIn }
        return t
    }

    private func apply(_ json: [String: Any]) {
        if let t = json["access_token"] as? String { state.accessToken = t }
        if let r = json["refresh_token"] as? String { state.refreshToken = r }
        if let e = json["expires_in"] as? Double {
            state.expiresAt = Date().timeIntervalSince1970 + e
        } else if let e = json["expires_in"] as? Int {
            state.expiresAt = Date().timeIntervalSince1970 + Double(e)
        }
    }

    private func tokenRequest(_ params: [String: String]) async throws -> [String: Any] {
        var p = params
        p["client_id"] = state.clientId
        p["client_secret"] = state.clientSecret
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Self.formEncode(p).data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if status != 200 {
            let err = json["error"] as? String ?? "http_\(status)"
            if err == "invalid_grant" { throw AgendaError.needsSignIn }
            let desc = json["error_description"] as? String ?? err
            throw AgendaError.oauth("Google: \(desc)")
        }
        return json
    }

    // MARK: Utilidades

    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func formEncode(_ p: [String: String]) -> String {
        p.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: unreserved) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: unreserved) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
    }

    static func randomString(_ n: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var g = SystemRandomNumberGenerator()
        var out = ""
        for _ in 0..<n { out.append(chars[Int(g.next() % UInt64(chars.count))]) }
        return out
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// Servidor minimo que escuta so em 127.0.0.1 e atende uma unica volta do login.
final class LoopbackServer {
    private var fd: Int32 = -1
    private var cancelled = false
    let port: UInt16

    var wasCancelled: Bool { cancelled }

    // Faz a espera terminar em ate 1 segundo.
    func cancel() { cancelled = true }

    init() throws {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        guard s >= 0 else { throw AgendaError.oauth("Não consegui abrir a porta local para o login.") }
        var yes: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = UInt32(0x7F000001).bigEndian

        let bindResult = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0, listen(s, 4) == 0 else {
            Darwin.close(s)
            throw AgendaError.oauth("Não consegui abrir a porta local para o login.")
        }

        var bound = sockaddr_in()
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &bound) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(s, $0, &len)
            }
        }
        guard nameResult == 0 else {
            Darwin.close(s)
            throw AgendaError.oauth("Não consegui abrir a porta local para o login.")
        }
        fd = s
        port = UInt16(bigEndian: bound.sin_port)
    }

    func close() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
    }

    // Bloqueia ate chegar a volta do Google (com code ou error) ou acabar o tempo.
    func waitForCallback(timeout: TimeInterval) -> [String: String]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if cancelled { return nil }
            let listenFd = fd
            if listenFd < 0 { return nil }
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            let remaining = max(1, Int32(deadline.timeIntervalSinceNow * 1000))
            let r = poll(&pfd, 1, min(remaining, 1000))
            if r <= 0 { continue }
            let client = accept(listenFd, nil, nil)
            if client < 0 { continue }
            var buf = [UInt8](repeating: 0, count: 8192)
            let n = recv(client, &buf, buf.count, 0)
            var result: [String: String]? = nil
            if n > 0, let text = String(bytes: buf[0..<n], encoding: .utf8),
               let line = text.components(separatedBy: "\r\n").first {
                let parts = line.split(separator: " ")
                if parts.count >= 2, let comps = URLComponents(string: "http://127.0.0.1" + String(parts[1])) {
                    var q: [String: String] = [:]
                    for item in comps.queryItems ?? [] { q[item.name] = item.value ?? "" }
                    if q["code"] != nil || q["error"] != nil { result = q }
                }
            }
            let ok = result != nil
            let body = ok
                ? "<html><head><meta charset=\"utf-8\"><title>Agenda</title></head><body style=\"font-family:-apple-system,sans-serif;text-align:center;padding-top:80px\"><h2>Pronto!</h2><p>Você já pode fechar esta aba e voltar para o app Agenda.</p></body></html>"
                : "<html><body></body></html>"
            let head = "HTTP/1.1 \(ok ? "200 OK" : "404 Not Found")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
            let out = Array((head + body).utf8)
            _ = out.withUnsafeBytes { send(client, $0.baseAddress, out.count, 0) }
            Darwin.close(client)
            if ok { return result }
        }
        return nil
    }
}
