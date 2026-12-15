// Grava o retrato para o widget e pede a recarga de dentro do processo do app.
// O macOS recusa o pedido vindo de um programa solto (ChronoCoreErrorDomain Code=10).
// Por isso a chamada fica aqui, no proprio app dono do widget.

import Foundation
import WidgetKit

@MainActor
enum WidgetBridge {
    private static var lastProbe: Data? = nil
    private static var lastWrite = Date.distantPast
    private static var reloadScheduled = false

    static var logURL: URL {
        AgendaPaths.publicDir().appendingPathComponent("widget-reload.log")
    }

    // Grava so se o conteudo mudou (ou a cada 10 minutos, para o widget saber que o app esta vivo).
    // Pede recarga so quando o conteudo mudou.
    static func publish(_ snap: Snapshot, forceReload: Bool = false) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        var probe = snap
        probe.updatedAt = 0
        guard let probeData = try? enc.encode(probe), let data = try? enc.encode(snap) else { return }

        let changed = probeData != lastProbe
        let heartbeat = Date().timeIntervalSince(lastWrite) > 600
        if changed || heartbeat {
            write(data)
            lastProbe = probeData
            lastWrite = Date()
        }
        if changed || forceReload { scheduleReload() }
    }

    private static func write(_ data: Data) {
        let dir = AgendaPaths.publicDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        do {
            try data.write(to: AgendaPaths.snapshotURL(), options: .atomic)
        } catch {
            log("falha ao gravar widget.json: \(error.localizedDescription)")
        }
    }

    private static func scheduleReload() {
        if reloadScheduled { return }
        reloadScheduled = true
        // Atraso curto depois de gravar, como no projeto anterior.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            reloadScheduled = false
            WidgetCenter.shared.reloadAllTimelines()
            WidgetBridge.log("recarga pedida")
            // reloadAllTimelines nao devolve erro. Esta consulta mostra se o macOS
            // reconhece o app como dono do widget.
            WidgetCenter.shared.getCurrentConfigurations { result in
                switch result {
                case .success(let widgets):
                    WidgetBridge.log("macOS respondeu: \(widgets.count) widget(s) na mesa")
                case .failure(let error):
                    let e = error as NSError
                    WidgetBridge.log("macOS recusou: \(e.domain) \(e.code)")
                }
            }
        }
    }

    nonisolated static func log(_ message: String) {
        let url = AgendaPaths.publicDir().appendingPathComponent("widget-reload.log")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let line = ISO8601DateFormatter().string(from: Date()) + " " + message + "\n"
        guard let data = line.data(using: .utf8) else { return }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? NSNumber, size.intValue > 100_000 {
            try? FileManager.default.removeItem(at: url)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }
}
