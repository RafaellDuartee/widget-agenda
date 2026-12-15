// Telas do widget. Nao dependem do WidgetKit: o gerador de previas desenha as mesmas views em PNG.
// O modo de renderizacao chega como parametro (vibrant), igual ao projeto anterior.

import SwiftUI
import AppKit

enum WSize {
    case small, medium, large, extraLarge
}

// Duas paletas: cor cheia (em foco) e vibrante (fora de foco, o macOS tira as cores).
// No modo vibrante tudo e branco sobre branco translucido. Nunca texto escuro sobre branco.
struct WPalette {
    let vibrant: Bool

    var text: Color { vibrant ? Color.white : Color.primary }
    var secondary: Color { vibrant ? Color.white.opacity(0.66) : Color.secondary }
    var line: Color { vibrant ? Color.white.opacity(0.20) : Color.primary.opacity(0.12) }
    var accent: Color { vibrant ? Color.white : Color.red }
    var background: Color {
        vibrant ? Color.white.opacity(0.16) : Color(nsColor: NSColor.textBackgroundColor)
    }

    func fill(_ c: Color) -> Color { vibrant ? Color.white.opacity(0.22) : c.opacity(0.20) }
    func bar(_ c: Color) -> Color { vibrant ? Color.white : c }
}

enum WColors {
    static func map(_ snap: Snapshot) -> [String: Color] {
        var out: [String: Color] = [:]
        for c in snap.calendars { out[c.id] = Color(hex: c.color) }
        return out
    }
}

// MARK: - Tela principal do widget

struct AgendaWidgetView: View {
    let snap: Snapshot?
    let now: Date
    let size: WSize
    let vibrant: Bool

    var body: some View {
        let pal = WPalette(vibrant: vibrant)
        ZStack(alignment: .bottomTrailing) {
            if let s = snap, s.signedIn {
                content(s, pal)
                if now.timeIntervalSince1970 - s.updatedAt > 30 * 60 {
                    Text("Sem atualizar desde " + Cal.time(Date(timeIntervalSince1970: s.updatedAt)))
                        .font(.system(size: 9))
                        .foregroundColor(pal.secondary)
                        .padding(.trailing, 12)
                        .padding(.bottom, 4)
                }
            } else {
                WEmptyState(message: snap?.message, pal: pal, compact: size == .small)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func content(_ s: Snapshot, _ pal: WPalette) -> some View {
        let today = Cal.startOfDay(now)
        let tomorrow = Cal.addDays(today, 1)
        switch size {
        case .small:
            WListColumn(day: today, isToday: true, snap: s, now: now, pal: pal)
                .padding(14)
        case .medium:
            HStack(alignment: .top, spacing: 14) {
                WListColumn(day: today, isToday: true, snap: s, now: now, pal: pal)
                WListColumn(day: tomorrow, isToday: false, snap: s, now: now, pal: pal)
            }
            .padding(14)
        case .large:
            HStack(alignment: .top, spacing: 0) {
                WDayColumn(day: today, isToday: true, snap: s, now: now, pal: pal, hourH: 27, fontSize: 10)
                WDayColumn(day: tomorrow, isToday: false, snap: s, now: now, pal: pal, hourH: 27, fontSize: 10)
            }
            .padding(.top, 14)
            .padding(.bottom, 8)
            .padding(.horizontal, 2)
        case .extraLarge:
            HStack(alignment: .top, spacing: 0) {
                WDayColumn(day: today, isToday: true, snap: s, now: now, pal: pal, hourH: 28, fontSize: 11)
                WDayColumn(day: tomorrow, isToday: false, snap: s, now: now, pal: pal, hourH: 28, fontSize: 11)
            }
            .padding(.top, 14)
            .padding(.bottom, 8)
            .padding(.horizontal, 4)
        }
    }
}

struct WEmptyState: View {
    let message: String?
    let pal: WPalette
    let compact: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "calendar")
                .font(.system(size: compact ? 22 : 30))
                .foregroundColor(pal.secondary)
            Text(message ?? "Abra o app Agenda e entre com o Google.")
                .font(.system(size: compact ? 10 : 12, weight: .medium))
                .multilineTextAlignment(.center)
                .foregroundColor(pal.text)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Coluna de um dia, com linha do tempo (grande e extragrande)

struct WDayColumn: View {
    let day: Date
    let isToday: Bool
    let snap: Snapshot
    let now: Date
    let pal: WPalette
    let hourH: CGFloat
    let fontSize: CGFloat

    var body: some View {
        let split = DayEvents.split(snap.events, day: day)
        let colors = WColors.map(snap)
        VStack(alignment: .leading, spacing: 4) {
            header
            chips(split.allDay, colors)
            WHourGrid(timed: split.timed, day: day, isToday: isToday, now: now, pal: pal,
                      colors: colors, hourH: hourH, fontSize: fontSize)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isToday ? Cal.weekday(day).uppercased(with: Cal.locale) : "AMANHÃ")
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(isToday ? pal.accent : pal.secondary)
            if isToday {
                Text("\(Cal.dayNumber(day))")
                    .font(.system(size: 38, weight: .light))
                    .foregroundColor(pal.text)
            }
        }
    }

    @ViewBuilder
    private func chips(_ all: [SnapEvent], _ colors: [String: Color]) -> some View {
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(all.prefix(2))) { e in
                    let c = colors[e.cal] ?? Color.gray
                    Text(e.title)
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundColor(pal.text)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(pal.fill(c))
                        .clipShape(Capsule())
                }
                if all.count > 2 {
                    Text("+\(all.count - 2) dia inteiro")
                        .font(.system(size: 9))
                        .foregroundColor(pal.secondary)
                }
            }
        }
    }
}

// Grade de horas com os eventos. Hoje comeca na hora atual. Outro dia comeca no primeiro evento.
struct WHourGrid: View {
    let timed: [SnapEvent]
    let day: Date
    let isToday: Bool
    let now: Date
    let pal: WPalette
    let colors: [String: Color]
    let hourH: CGFloat
    let fontSize: CGFloat

    struct Plan {
        var start: Int
        var hours: Int
        var hidden: Int
    }

    static func plan(timed: [SnapEvent], day: Date, isToday: Bool, now: Date,
                     height: CGFloat, hourH: CGFloat) -> Plan {
        let dayStart = Cal.startOfDay(day).timeIntervalSince1970
        func make(_ h: CGFloat) -> Plan {
            let hours = max(2, min(24, Int(floor(h / hourH))))
            var anchor = 8
            if isToday {
                anchor = Cal.hour(now)
            } else if let first = timed.first {
                anchor = max(0, Int((first.start - dayStart) / 3600))
            }
            let s = max(0, min(anchor, 24 - hours))
            let winEnd = dayStart + Double(s + hours) * 3600
            let hidden = timed.filter { $0.start >= winEnd }.count
            return Plan(start: s, hours: hours, hidden: hidden)
        }
        var p = make(height)
        if p.hidden > 0 { p = make(height - 18) }
        return p
    }

    var body: some View {
        GeometryReader { geo in
            let p = WHourGrid.plan(timed: timed, day: day, isToday: isToday, now: now,
                                   height: geo.size.height, hourH: hourH)
            let dayStart = Cal.startOfDay(day).timeIntervalSince1970
            let winStart = dayStart + Double(p.start) * 3600
            let winEnd = winStart + Double(p.hours) * 3600
            let gridH = CGFloat(p.hours) * hourH
            let labelW: CGFloat = 22
            let areaW = max(10, geo.size.width - labelW)
            let items = visibleItems(winStart: winStart, winEnd: winEnd)
            let placed = Lanes.pack(items)
            let nowSec = now.timeIntervalSince1970
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    ForEach(0..<p.hours, id: \.self) { i in
                        let y = CGFloat(i) * hourH
                        Rectangle().fill(pal.line)
                            .frame(width: areaW, height: 0.5)
                            .offset(x: labelW, y: y)
                        Text("\(p.start + i)h")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(pal.secondary)
                            .frame(width: labelW - 3, alignment: .trailing)
                            .offset(x: 0, y: y - 6)
                    }
                    ForEach(placed) { pl in
                        block(pl, winStart: winStart, labelW: labelW, areaW: areaW)
                    }
                    if isToday && nowSec >= winStart && nowSec < winEnd {
                        nowLine(y: CGFloat((nowSec - winStart) / 3600) * hourH, labelW: labelW, areaW: areaW)
                    }
                    if items.isEmpty && p.hidden == 0 {
                        Text(isToday ? "Sem mais eventos hoje" : "Sem eventos")
                            .font(.system(size: 10))
                            .foregroundColor(pal.secondary)
                            .offset(x: labelW + 6, y: 6)
                    }
                }
                .frame(width: geo.size.width, height: gridH, alignment: .topLeading)
                if p.hidden > 0 {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 1.5).fill(pal.secondary).frame(width: 3, height: 10)
                        Text("mais \(p.hidden) evento" + (p.hidden == 1 ? "" : "s"))
                            .font(.system(size: 10))
                            .foregroundColor(pal.secondary)
                    }
                    .padding(.leading, labelW)
                    .frame(height: 18)
                }
            }
        }
    }

    private func visibleItems(winStart: Double, winEnd: Double) -> [(SnapEvent, Double, Double)] {
        var out: [(SnapEvent, Double, Double)] = []
        for e in timed {
            let endSec = max(e.end, e.start + 900)
            if endSec <= winStart || e.start >= winEnd { continue }
            out.append((e, max(e.start, winStart), min(endSec, winEnd)))
        }
        return out
    }

    private func block(_ pl: Placed, winStart: Double, labelW: CGFloat, areaW: CGFloat) -> some View {
        let laneW = areaW / CGFloat(pl.lanes)
        let x = labelW + CGFloat(pl.lane) * laneW
        let y = CGFloat((pl.start - winStart) / 3600) * hourH
        let h = max(16, CGFloat((pl.end - pl.start) / 3600) * hourH - 1)
        let color = colors[pl.event.cal] ?? Color.gray
        return WEventBlock(title: pl.event.title, time: Cal.time(pl.event.startDate), color: color,
                           width: max(8, laneW - 2), height: h, pal: pal, fontSize: fontSize)
            .offset(x: x, y: y)
    }

    private func nowLine(y: CGFloat, labelW: CGFloat, areaW: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(pal.accent).frame(width: areaW, height: 1.5)
            Circle().fill(pal.accent).frame(width: 7, height: 7).offset(x: -3)
        }
        .frame(width: areaW, height: 7)
        .offset(x: labelW, y: y - 3.5)
    }
}

struct WEventBlock: View {
    let title: String
    let time: String
    let color: Color
    let width: CGFloat
    let height: CGFloat
    let pal: WPalette
    let fontSize: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(pal.bar(color)).frame(width: 3)
            content
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .background(pal.fill(color))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    @ViewBuilder
    private var content: some View {
        if height < 30 {
            // Evento curto: titulo e hora na mesma linha.
            (Text(title).font(.system(size: fontSize, weight: .semibold)).foregroundColor(pal.text)
                + Text("  " + time).font(.system(size: fontSize - 1)).foregroundColor(pal.secondary))
                .lineLimit(1)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundColor(pal.text)
                    .lineLimit(height >= 44 ? 2 : 1)
                Text(time)
                    .font(.system(size: fontSize - 1))
                    .foregroundColor(pal.secondary)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Coluna em lista (pequeno e medio)

struct WListColumn: View {
    let day: Date
    let isToday: Bool
    let snap: Snapshot
    let now: Date
    let pal: WPalette

    let rowH: CGFloat = 30

    var body: some View {
        let split = DayEvents.split(snap.events, day: day)
        let nowSec = now.timeIntervalSince1970
        let upcoming = split.timed.filter { !isToday || $0.end > nowSec }
        let items: [SnapEvent] = split.allDay + upcoming
        let colors = WColors.map(snap)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(isToday ? Cal.weekdayShort(day).uppercased(with: Cal.locale) : "AMANHÃ")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(isToday ? pal.accent : pal.secondary)
                if isToday {
                    Text("\(Cal.dayNumber(day))")
                        .font(.system(size: 22, weight: .light))
                        .foregroundColor(pal.text)
                }
            }
            GeometryReader { geo in
                let maxRows = max(1, Int(geo.size.height / rowH))
                let shown = items.count > maxRows ? max(0, maxRows - 1) : items.count
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<shown, id: \.self) { i in
                        row(items[i], colors)
                    }
                    if items.count > shown {
                        Text("+\(items.count - shown) mais")
                            .font(.system(size: 10))
                            .foregroundColor(pal.secondary)
                            .frame(height: 16, alignment: .leading)
                    }
                    if items.isEmpty {
                        Text(isToday ? "Sem mais eventos hoje" : "Sem eventos")
                            .font(.system(size: 11))
                            .foregroundColor(pal.secondary)
                            .padding(.top, 4)
                    }
                }
                .frame(width: geo.size.width, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ e: SnapEvent, _ colors: [String: Color]) -> some View {
        let c = colors[e.cal] ?? Color.gray
        return HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 1.5).fill(pal.bar(c)).frame(width: 3, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(pal.text)
                    .lineLimit(1)
                Text(Cal.timeRange(e))
                    .font(.system(size: 10))
                    .foregroundColor(pal.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: rowH, alignment: .leading)
    }
}
