// Modelo de dados e utilidades compartilhadas pelo app, pelo widget e pela ferramenta de previas.

import Foundation
import SwiftUI
import AppKit

// MARK: - Caminhos

enum AgendaPaths {
    // Dentro da sandbox do widget, NSHomeDirectory() aponta para o container.
    // A pasta pessoal real vem de getpwuid.
    static func realHome() -> String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    private static func appSupport() -> URL {
        URL(fileURLWithPath: realHome()).appendingPathComponent("Library/Application Support", isDirectory: true)
    }

    // Pasta que o widget consegue ler (excecao de sandbox). Nada secreto fica aqui.
    static func publicDir() -> URL {
        appSupport().appendingPathComponent("Agenda", isDirectory: true)
    }

    // Pasta so do app: credencial do Google e tokens de acesso.
    static func privateDir() -> URL {
        appSupport().appendingPathComponent("AgendaPrivado", isDirectory: true)
    }

    static func snapshotURL() -> URL {
        publicDir().appendingPathComponent("widget.json")
    }
}

// MARK: - Dados que o app grava e o widget le

struct SnapCalendar: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var color: String
}

struct SnapEvent: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var start: Double      // segundos desde 1970
    var end: Double
    var allDay: Bool       // dia inteiro: start e end sao meia-noites locais
    var cal: String        // id do calendario
    var location: String?
    var link: String?

    var startDate: Date { Date(timeIntervalSince1970: start) }
    var endDate: Date { Date(timeIntervalSince1970: end) }
}

struct Snapshot: Codable {
    var v: Int
    var updatedAt: Double
    var signedIn: Bool
    var message: String?
    var calendars: [SnapCalendar]
    var events: [SnapEvent]
}

enum SnapshotStore {
    // O app grava em ~/Library/Application Support/Agenda/widget.json.
    // O widget chega la pela excecao de leitura das entitlements.
    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: AgendaPaths.snapshotURL()) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }
}

// MARK: - Datas em portugues

enum Cal {
    static let locale = Locale(identifier: "pt_BR")

    static var cal: Calendar {
        var c = Calendar.autoupdatingCurrent
        c.locale = locale
        return c
    }

    static func make(_ pattern: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.timeZone = TimeZone.autoupdatingCurrent
        f.dateFormat = pattern
        return f
    }

    static let fWeekday: DateFormatter = Cal.make("EEEE")
    static let fWeekdayShort: DateFormatter = Cal.make("EEE")
    static let fTime: DateFormatter = Cal.make("HH:mm")
    static let fFullDate: DateFormatter = Cal.make("EEEE, d 'de' MMMM 'de' y")
    static let fDayMonth: DateFormatter = Cal.make("d 'de' MMMM")
    static let fDayMonthYear: DateFormatter = Cal.make("d 'de' MMMM 'de' y")

    static func startOfDay(_ d: Date) -> Date { cal.startOfDay(for: d) }

    static func addDays(_ d: Date, _ n: Int) -> Date {
        cal.date(byAdding: .day, value: n, to: d) ?? d.addingTimeInterval(Double(n) * 86400)
    }

    static func hour(_ d: Date) -> Int { cal.component(.hour, from: d) }
    static func dayNumber(_ d: Date) -> Int { cal.component(.day, from: d) }
    static func isSameDay(_ a: Date, _ b: Date) -> Bool { cal.isDate(a, inSameDayAs: b) }

    // "terça-feira"
    static func weekday(_ d: Date) -> String { fWeekday.string(from: d) }
    // "ter"
    static func weekdayShort(_ d: Date) -> String {
        fWeekdayShort.string(from: d).replacingOccurrences(of: ".", with: "")
    }
    // "17:00"
    static func time(_ d: Date) -> String { fTime.string(from: d) }

    static func timeRange(_ e: SnapEvent) -> String {
        if e.allDay { return "Dia inteiro" }
        return time(e.startDate) + " - " + time(e.endDate)
    }

    static func rangeTitle(_ first: Date, _ last: Date) -> String {
        let c = cal
        if c.isDate(first, inSameDayAs: last) { return fFullDate.string(from: first) }
        let sameMonth = c.component(.month, from: first) == c.component(.month, from: last)
            && c.component(.year, from: first) == c.component(.year, from: last)
        if sameMonth {
            return "\(c.component(.day, from: first)) a \(fDayMonthYear.string(from: last))"
        }
        return "\(fDayMonth.string(from: first)) a \(fDayMonthYear.string(from: last))"
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0x6B7280
        self.init(.sRGB,
                  red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - Eventos de um dia

enum DayEvents {
    static func overlaps(_ e: SnapEvent, _ dayStart: Date, _ dayEnd: Date) -> Bool {
        let s = dayStart.timeIntervalSince1970
        let t = dayEnd.timeIntervalSince1970
        if e.end <= e.start { return e.start >= s && e.start < t }
        return e.start < t && e.end > s
    }

    static func split(_ events: [SnapEvent], day: Date) -> (allDay: [SnapEvent], timed: [SnapEvent]) {
        let ds = Cal.startOfDay(day)
        let de = Cal.addDays(ds, 1)
        var all: [SnapEvent] = []
        var timed: [SnapEvent] = []
        for e in events where overlaps(e, ds, de) {
            if e.allDay { all.append(e) } else { timed.append(e) }
        }
        all.sort { $0.title.localizedCompare($1.title) == .orderedAscending }
        timed.sort { a, b in
            if a.start != b.start { return a.start < b.start }
            return a.end > b.end
        }
        return (all, timed)
    }
}

// MARK: - Eventos que se sobrepoem ficam lado a lado

struct Placed: Identifiable {
    let id: String
    let event: SnapEvent
    let start: Double
    let end: Double
    let lane: Int
    let lanes: Int
}

enum Lanes {
    // Cada item traz o evento e o inicio e o fim ja cortados ao periodo visivel.
    static func pack(_ items: [(SnapEvent, Double, Double)]) -> [Placed] {
        let sorted = items.sorted { a, b in
            if a.1 != b.1 { return a.1 < b.1 }
            return a.2 > b.2
        }
        var out: [Placed] = []
        var cluster: [(SnapEvent, Double, Double, Int)] = []
        var laneEnds: [Double] = []
        var clusterEnd = -Double.infinity

        func flush() {
            let n = max(1, laneEnds.count)
            for c in cluster {
                out.append(Placed(id: c.0.id, event: c.0, start: c.1, end: c.2, lane: c.3, lanes: n))
            }
            cluster.removeAll()
            laneEnds.removeAll()
        }

        for it in sorted {
            if it.1 >= clusterEnd {
                flush()
                clusterEnd = -Double.infinity
            }
            var lane = laneEnds.count
            for (i, end) in laneEnds.enumerated() where end <= it.1 {
                lane = i
                break
            }
            if lane == laneEnds.count {
                laneEnds.append(it.2)
            } else {
                laneEnds[lane] = it.2
            }
            cluster.append((it.0, it.1, it.2, lane))
            clusterEnd = max(clusterEnd, it.2)
        }
        flush()
        return out
    }
}

// MARK: - Dados de demonstracao (previas e galeria de widgets)

enum Demo {
    static func snapshot(now: Date) -> Snapshot {
        let d0 = Cal.startOfDay(now)
        func t(_ day: Int, _ h: Int, _ m: Int = 0) -> Double {
            Cal.addDays(d0, day).addingTimeInterval(Double(h * 3600 + m * 60)).timeIntervalSince1970
        }
        let cals = [
            SnapCalendar(id: "pessoal", name: "Pessoal", color: "#F2B01E"),
            SnapCalendar(id: "axonify", name: "Trabalho", color: "#1E9E3A"),
            SnapCalendar(id: "qubika", name: "Projeto A", color: "#9B51E0"),
            SnapCalendar(id: "phdata", name: "Projeto B", color: "#3B82F6"),
            SnapCalendar(id: "sparklight", name: "Cliente", color: "#8E8E93")
        ]
        func ev(_ id: String, _ title: String, _ s: Double, _ e: Double, _ cal: String, allDay: Bool = false) -> SnapEvent {
            SnapEvent(id: id, title: title, start: s, end: e, allDay: allDay, cal: cal, location: nil, link: nil)
        }
        let events = [
            ev("a1", "Reunião diária do time", t(0, 9), t(0, 9, 30), "phdata"),
            ev("a2", "Alinhamento com Ana", t(0, 10), t(0, 11), "axonify"),
            ev("a3", "Preparação da entrega", t(0, 12), t(0, 13), "phdata"),
            ev("a4", "Demonstração dos novos painéis", t(0, 14), t(0, 14, 45), "phdata"),
            ev("a5", "Revisão dos relatórios", t(0, 14, 15), t(0, 15), "qubika"),
            ev("a6", "Reunião com Bruno", t(0, 17), t(0, 18), "axonify"),
            ev("a7", "Treino", t(0, 19), t(0, 20), "pessoal"),
            ev("a8", "Jantar em família", t(0, 20, 30), t(0, 22), "pessoal"),
            ev("b0", "Pagar fatura do cartão", t(1, 0), t(2, 0), "pessoal", allDay: true),
            ev("b1", "Sincronização diária", t(1, 12), t(1, 12, 30), "phdata"),
            ev("b2", "Reunião com Carla", t(1, 16, 30), t(1, 17, 30), "axonify"),
            ev("b3", "Aula de inglês", t(1, 18), t(1, 19), "pessoal"),
            ev("b4", "Mercado", t(1, 19, 30), t(1, 20), "pessoal")
        ]
        return Snapshot(v: 1, updatedAt: now.timeIntervalSince1970, signedIn: true, message: nil,
                        calendars: cals, events: events)
    }

    // 15/12/2026, 17:50 no fuso do Mac. Usado so nas previas.
    static func referenceNow() -> Date {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 15; c.hour = 17; c.minute = 50
        return Cal.cal.date(from: c) ?? Date()
    }
}
