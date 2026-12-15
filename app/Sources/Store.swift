// Estado do app: login, sincronizacao com o Google, calendarios escolhidos, cores e navegacao da janela.

import Foundation
import SwiftUI
import AppKit
import ServiceManagement

struct AppSettings: Codable {
    var enabled: [String: Bool] = [:]
    var colors: [String: String] = [:]
    var openAtLogin: Bool = false
    var days: Int = 4

    init() {}

    enum CodingKeys: String, CodingKey {
        case enabled, colors, openAtLogin, days
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent([String: Bool].self, forKey: .enabled) ?? [:]
        colors = try c.decodeIfPresent([String: String].self, forKey: .colors) ?? [:]
        openAtLogin = try c.decodeIfPresent(Bool.self, forKey: .openAtLogin) ?? false
        days = try c.decodeIfPresent(Int.self, forKey: .days) ?? 4
    }
}

// Cores iniciais por nome do calendario (exemplo, iguais as do Notion Calendar do dono do app).
// Calendarios com outro nome usam a cor do Google. Dá para trocar nos Ajustes.
enum Defaults {
    static let colorByName: [String: String] = [
        "event [personal]": "#F2B01E",
        "axonify": "#1E9E3A",
        "qubika": "#9B51E0",
        "phdata": "#3B82F6",
        "sparklight": "#8E8E93"
    ]
}

@MainActor
final class Store: ObservableObject {
    enum Phase { case needsClient, needsSignIn, ready }
    enum SyncState: Equatable { case idle, syncing, ok, error(String) }

    @Published var phase: Phase = .needsClient
    @Published var sync: SyncState = .idle
    @Published var calendars: [CalendarInfo] = []
    @Published var events: [SnapEvent] = []
    @Published var settings = AppSettings() {
        didSet { persistSettings() }
    }
    @Published var lastSync: Date? = nil
    @Published var account: String? = nil
    @Published var now: Date = Date()
    @Published var viewStart: Date = Cal.startOfDay(Date())
    @Published var showSettings = false
    @Published var signingIn = false
    @Published var message: String? = nil

    // Usado so na ferramenta de previas: sem rolagem e sem rede.
    var previewMode = false
    private var demo = false
    private var followToday = true
    private var loadedFrom = Date.distantFuture
    private var loadedTo = Date.distantPast
    private let auth: GoogleAuth
    private let api = GoogleCalendarAPI()
    private var timers: [Timer] = []

    // MARK: Inicio

    init() {
        auth = GoogleAuth(load: true)
        loadSettings()
        loadCalendarCache()
        updatePhase()
    }

    init(demoNow: Date) {
        auth = GoogleAuth(load: false)
        demo = true
        previewMode = true
        let snap = Demo.snapshot(now: demoNow)
        calendars = snap.calendars.map {
            CalendarInfo(id: $0.id, name: $0.name, googleColor: $0.color, googleSelected: true,
                         primary: $0.id == "pessoal", readOnly: false)
        }
        events = snap.events
        now = demoNow
        viewStart = Cal.startOfDay(demoNow)
        lastSync = demoNow.addingTimeInterval(-90)
        sync = .ok
        phase = .ready
        account = "voce@exemplo.com"
    }

    func setPhaseForPreview(_ p: Phase) {
        phase = p
    }

    var isReadyAndSignedIn: Bool { phase == .ready }

    func start() {
        guard !demo else { return }
        pushSnapshot()
        if phase == .ready {
            Task { await self.refresh() }
        }
        timers.append(Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        })
        timers.append(Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        })
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                // Depois do sono a rede demora um pouco para voltar.
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                await self?.refresh()
            }
        }
    }

    private func tick() {
        now = Date()
        if followToday {
            let t = Cal.startOfDay(now)
            if viewStart != t { viewStart = t }
        }
    }

    private func updatePhase() {
        if !auth.hasClient {
            phase = .needsClient
        } else if !auth.isSignedIn {
            phase = .needsSignIn
        } else {
            phase = .ready
        }
    }

    // MARK: Sincronizacao

    func refresh() async {
        guard !demo else { return }
        guard phase == .ready else {
            pushSnapshot()
            return
        }
        if case .syncing = sync { return }
        sync = .syncing
        do {
            let token = try await auth.accessToken()
            let list = try await api.calendarList(token: token)
            mergeCalendars(list)
            let range = loadRange()
            let enabled = calendars.filter { isEnabled($0) }
            var all: [SnapEvent] = []
            var failures = 0
            let client = api
            await withTaskGroup(of: [SnapEvent]?.self) { group in
                for c in enabled {
                    let id = c.id
                    group.addTask {
                        try? await client.events(token: token, calendarId: id, from: range.from, to: range.to)
                    }
                }
                for await r in group {
                    if let r = r {
                        all.append(contentsOf: r)
                    } else {
                        failures += 1
                    }
                }
            }
            if !enabled.isEmpty && failures == enabled.count {
                throw AgendaError.http(0, "Não consegui ler os eventos agora.")
            }
            events = Store.dedupe(all)
            loadedFrom = range.from
            loadedTo = range.to
            lastSync = Date()
            sync = failures > 0 ? .error("\(failures) calendário(s) não carregaram.") : .ok
            pushSnapshot()
        } catch AgendaError.needsSignIn {
            updatePhase()
            sync = .idle
            message = "O acesso ao Google expirou. Entre de novo."
            pushSnapshot()
        } catch {
            sync = .error(describeError(error))
        }
    }

    // O mesmo evento pode estar em mais de um calendario. Fica um so.
    static func dedupe(_ events: [SnapEvent]) -> [SnapEvent] {
        let sorted = events.sorted { a, b in
            if a.start != b.start { return a.start < b.start }
            if a.end != b.end { return a.end < b.end }
            return a.id < b.id
        }
        var seen = Set<String>()
        var out: [SnapEvent] = []
        for e in sorted {
            let key = "\(e.title)|\(e.start)|\(e.end)|\(e.allDay)"
            if seen.insert(key).inserted { out.append(e) }
        }
        return out
    }

    private func loadRange() -> (from: Date, to: Date) {
        let today = Cal.startOfDay(Date())
        let viewEnd = Cal.addDays(viewStart, settings.days)
        let from = Cal.addDays(min(today, viewStart), -7)
        let to = Cal.addDays(max(Cal.addDays(today, 21), viewEnd), 7)
        return (from, to)
    }

    private func ensureLoaded() {
        guard phase == .ready, !demo else { return }
        let last = Cal.addDays(viewStart, settings.days)
        if viewStart < loadedFrom || last > loadedTo {
            Task { await self.refresh() }
        }
    }

    private func mergeCalendars(_ list: [CalendarInfo]) {
        calendars = list.sorted { a, b in
            if a.primary != b.primary { return a.primary }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
        if let p = list.first(where: { $0.primary }) { account = p.id }
        saveCalendarCache()
    }

    // MARK: Retrato do widget

    func pushSnapshot() {
        guard !demo else { return }
        let day0 = Cal.startOfDay(Date())
        let day3 = Cal.addDays(day0, 3)
        var msg: String? = nil
        switch phase {
        case .needsClient: msg = "Abra o app Agenda e configure o acesso ao Google."
        case .needsSignIn: msg = "Abra o app Agenda e entre com o Google."
        case .ready: msg = nil
        }
        let evs = events.filter { DayEvents.overlaps($0, day0, day3) }
        let cals = calendars.filter { isEnabled($0) }.map {
            SnapCalendar(id: $0.id, name: $0.name, color: colorHex($0))
        }
        let snap = Snapshot(v: 1, updatedAt: Date().timeIntervalSince1970, signedIn: phase == .ready,
                            message: msg, calendars: cals, events: evs)
        WidgetBridge.publish(snap)
    }

    // MARK: Calendarios e cores

    func isEnabled(_ c: CalendarInfo) -> Bool {
        settings.enabled[c.id] ?? c.googleSelected
    }

    func setEnabled(_ id: String, _ on: Bool) {
        settings.enabled[id] = on
        Task { await self.refresh() }
    }

    func colorHex(_ c: CalendarInfo) -> String {
        if let v = settings.colors[c.id] { return v }
        if let v = Defaults.colorByName[c.name.lowercased()] { return v }
        return c.googleColor.isEmpty ? "#6B7280" : c.googleColor
    }

    func setColor(_ id: String, hex: String) {
        settings.colors[id] = hex
        pushSnapshot()
    }

    func colorMap() -> [String: Color] {
        var out: [String: Color] = [:]
        for c in calendars { out[c.id] = Color(hex: colorHex(c)) }
        return out
    }

    func calendarName(_ id: String) -> String {
        calendars.first(where: { $0.id == id })?.name ?? ""
    }

    // MARK: Navegacao da janela

    var visibleDays: [Date] {
        (0..<max(1, settings.days)).map { Cal.addDays(viewStart, $0) }
    }

    var rangeTitle: String {
        let d = visibleDays
        guard let f = d.first, let l = d.last else { return "" }
        return Cal.rangeTitle(f, l)
    }

    func shift(_ direction: Int) {
        viewStart = Cal.addDays(viewStart, direction * max(1, settings.days))
        followToday = Cal.isSameDay(viewStart, Date())
        ensureLoaded()
    }

    func goToday() {
        viewStart = Cal.startOfDay(Date())
        followToday = true
        ensureLoaded()
    }

    func setDays(_ n: Int) {
        settings.days = n
        ensureLoaded()
    }

    var statusText: String {
        switch sync {
        case .syncing: return "Sincronizando..."
        case .error(let m): return m
        case .ok, .idle:
            if let t = lastSync { return "Atualizado às " + Cal.time(t) }
            return ""
        }
    }

    var statusIsError: Bool {
        if case .error = sync { return true }
        return false
    }

    // MARK: Conta do Google

    func importClient(_ url: URL) {
        do {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try auth.importClientJSON(url)
            message = nil
            updatePhase()
            pushSnapshot()
        } catch {
            message = describeError(error)
        }
    }

    func saveClient(id: String, secret: String) {
        let cid = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let sec = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cid.isEmpty, !sec.isEmpty else {
            message = "Preencha o ID do cliente e o segredo."
            return
        }
        auth.setClient(id: cid, secret: sec)
        message = nil
        updatePhase()
        pushSnapshot()
    }

    func signIn() {
        // Um novo clique durante a espera cancela a tentativa anterior e comeca outra.
        if signingIn { auth.cancelSignIn() }
        signingIn = true
        message = nil
        Task {
            do {
                try await auth.signIn()
                updatePhase()
                sync = .idle
                await refresh()
                showSettings = true
            } catch AgendaError.cancelled {
                // Substituida por uma tentativa nova, que cuida do estado.
                return
            } catch {
                message = describeError(error)
            }
            signingIn = false
            NSApp.activate(ignoringOtherApps: true)
            for w in NSApp.windows where w.canBecomeMain {
                w.makeKeyAndOrderFront(nil)
            }
        }
    }

    func signOut() {
        auth.signOut()
        events = []
        account = nil
        lastSync = nil
        sync = .idle
        showSettings = false
        updatePhase()
        pushSnapshot()
    }

    func changeClient() {
        auth.forgetClient()
        events = []
        account = nil
        lastSync = nil
        sync = .idle
        showSettings = false
        updatePhase()
        pushSnapshot()
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            settings.openAtLogin = on
        } catch {
            if !on { settings.openAtLogin = false }
            message = "Não consegui mudar a abertura ao ligar o Mac: " + error.localizedDescription
        }
    }

    // MARK: Arquivos

    private var settingsURL: URL { AgendaPaths.privateDir().appendingPathComponent("settings.json") }
    private var calendarsURL: URL { AgendaPaths.privateDir().appendingPathComponent("calendars.json") }

    private func ensurePrivateDir() {
        try? FileManager.default.createDirectory(at: AgendaPaths.privateDir(), withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
    }

    private func loadSettings() {
        guard let data = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(AppSettings.self, from: data) else { return }
        settings = s
    }

    private func persistSettings() {
        guard !demo else { return }
        ensurePrivateDir()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(settings) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    private func loadCalendarCache() {
        guard let data = try? Data(contentsOf: calendarsURL),
              let list = try? JSONDecoder().decode([CalendarInfo].self, from: data) else { return }
        calendars = list
    }

    private func saveCalendarCache() {
        guard !demo else { return }
        ensurePrivateDir()
        if let data = try? JSONEncoder().encode(calendars) {
            try? data.write(to: calendarsURL, options: .atomic)
        }
    }
}
