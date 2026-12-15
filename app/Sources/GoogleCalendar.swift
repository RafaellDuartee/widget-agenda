// Cliente da API do Google Calendar (somente leitura).

import Foundation

struct CalendarInfo: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var googleColor: String
    var googleSelected: Bool
    var primary: Bool
    var readOnly: Bool
}

struct GoogleCalendarAPI {
    private struct CalList: Decodable {
        struct Item: Decodable {
            var id: String
            var summary: String?
            var summaryOverride: String?
            var backgroundColor: String?
            var primary: Bool?
            var selected: Bool?
            var accessRole: String?
            var hidden: Bool?
            var deleted: Bool?
        }
        var items: [Item]?
        var nextPageToken: String?
    }

    private struct GEvents: Decodable {
        struct T: Decodable {
            var date: String?
            var dateTime: String?
        }
        struct Att: Decodable {
            var isSelf: Bool?
            var responseStatus: String?
            enum CodingKeys: String, CodingKey {
                case isSelf = "self"
                case responseStatus
            }
        }
        struct Item: Decodable {
            var id: String
            var status: String?
            var summary: String?
            var location: String?
            var htmlLink: String?
            var start: T?
            var end: T?
            var attendees: [Att]?
            var eventType: String?
        }
        var items: [Item]?
        var nextPageToken: String?
    }

    private static let pathAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    // MARK: Chamadas

    func calendarList(token: String) async throws -> [CalendarInfo] {
        var out: [CalendarInfo] = []
        var page: String? = nil
        repeat {
            var comps = URLComponents(string: "https://www.googleapis.com/calendar/v3/users/me/calendarList")!
            var q = [URLQueryItem(name: "maxResults", value: "250"),
                     URLQueryItem(name: "minAccessRole", value: "reader")]
            if let p = page { q.append(URLQueryItem(name: "pageToken", value: p)) }
            comps.queryItems = q
            let data = try await get(comps.url!, token: token)
            let list = try JSONDecoder().decode(CalList.self, from: data)
            for i in list.items ?? [] {
                if i.deleted == true || i.hidden == true { continue }
                out.append(CalendarInfo(
                    id: i.id,
                    name: i.summaryOverride ?? i.summary ?? i.id,
                    googleColor: i.backgroundColor ?? "",
                    googleSelected: i.selected ?? (i.primary ?? false),
                    primary: i.primary ?? false,
                    readOnly: (i.accessRole ?? "") == "reader" || (i.accessRole ?? "") == "freeBusyReader"))
            }
            page = list.nextPageToken
        } while page != nil
        return out
    }

    func events(token: String, calendarId: String, from: Date, to: Date) async throws -> [SnapEvent] {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let encodedId = calendarId.addingPercentEncoding(withAllowedCharacters: Self.pathAllowed) ?? calendarId
        var out: [SnapEvent] = []
        var page: String? = nil
        repeat {
            var comps = URLComponents(string: "https://www.googleapis.com/calendar/v3/calendars/\(encodedId)/events")!
            var q = [
                URLQueryItem(name: "timeMin", value: iso.string(from: from)),
                URLQueryItem(name: "timeMax", value: iso.string(from: to)),
                URLQueryItem(name: "singleEvents", value: "true"),
                URLQueryItem(name: "orderBy", value: "startTime"),
                URLQueryItem(name: "maxResults", value: "2500"),
                URLQueryItem(name: "showDeleted", value: "false"),
                URLQueryItem(name: "fields", value: "nextPageToken,items(id,status,summary,location,htmlLink,start,end,attendees(self,responseStatus),eventType)")
            ]
            if let p = page { q.append(URLQueryItem(name: "pageToken", value: p)) }
            comps.queryItems = q
            let data = try await get(comps.url!, token: token)
            let res = try JSONDecoder().decode(GEvents.self, from: data)
            for item in res.items ?? [] {
                if let e = Self.convert(item, calendar: calendarId) { out.append(e) }
            }
            page = res.nextPageToken
        } while page != nil
        return out
    }

    private func get(_ url: URL, token: String) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 30
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if status == 200 { return data }
        var message = ""
        if let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let err = obj["error"] as? [String: Any] {
            message = err["message"] as? String ?? ""
            if let reason = (err["errors"] as? [[String: Any]])?.first?["reason"] as? String,
               reason == "accessNotConfigured" {
                message = "A Google Calendar API não está ativada no projeto do Google Cloud."
            }
        }
        if status == 401 { throw AgendaError.needsSignIn }
        throw AgendaError.http(status, message)
    }

    // MARK: Conversao

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.autoupdatingCurrent
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let isoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static func parseDateTime(_ s: String) -> Date? {
        isoPlain.date(from: s) ?? isoFraction.date(from: s)
    }

    private static func convert(_ g: GEvents.Item, calendar: String) -> SnapEvent? {
        if g.status == "cancelled" { return nil }
        if g.eventType == "workingLocation" { return nil }
        // Convites recusados nao aparecem.
        if let me = g.attendees?.first(where: { $0.isSelf == true }), me.responseStatus == "declined" { return nil }
        guard let s = g.start, let e = g.end else { return nil }
        let title: String
        if let t = g.summary, !t.isEmpty { title = t } else { title = "(Sem título)" }
        let id = calendar + "|" + g.id

        if let sd = s.date {
            guard let a = dayFormatter.date(from: sd) else { return nil }
            var b = Cal.addDays(a, 1)
            if let ed = e.date, let parsed = dayFormatter.date(from: ed) { b = parsed }
            return SnapEvent(id: id, title: title, start: a.timeIntervalSince1970, end: b.timeIntervalSince1970,
                             allDay: true, cal: calendar, location: g.location, link: g.htmlLink)
        }
        guard let sdt = s.dateTime, let a = parseDateTime(sdt) else { return nil }
        var b = a.addingTimeInterval(3600)
        if let edt = e.dateTime, let parsed = parseDateTime(edt) { b = parsed }
        return SnapEvent(id: id, title: title, start: a.timeIntervalSince1970, end: b.timeIntervalSince1970,
                         allDay: false, cal: calendar, location: g.location, link: g.htmlLink)
    }
}
