// Grade de dias da janela: cabecalho, eventos de dia inteiro e linha do tempo que rola na vertical.

import SwiftUI
import AppKit

struct DayGridView: View {
    @ObservedObject var store: Store
    let days: [Date]
    var scrollable: Bool = true
    // Usado so na previa (sem rolagem): mostra um trecho fixo do dia a partir desta hora.
    var firstHour: Int = 7

    static let hourH: CGFloat = 52
    static let labelW: CGFloat = 54

    @State private var selected: String? = nil

    var body: some View {
        let colors = store.colorMap()
        VStack(spacing: 0) {
            header
            allDayRow(colors)
            Divider()
            grid(colors)
        }
        .background(Color(nsColor: NSColor.windowBackgroundColor))
    }

    // MARK: Cabecalho

    private var header: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: Self.labelW)
            ForEach(0..<days.count, id: \.self) { i in
                let d = days[i]
                let isToday = Cal.isSameDay(d, store.now)
                VStack(spacing: 2) {
                    Text(Cal.weekdayShort(d).uppercased(with: Cal.locale))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(isToday ? Color.red : Color.secondary)
                    Text("\(Cal.dayNumber(d))")
                        .font(.system(size: 20, weight: isToday ? .semibold : .regular))
                        .foregroundColor(isToday ? Color.white : Color.primary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(isToday ? Color.red : Color.clear))
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func allDayRow(_ colors: [String: Color]) -> some View {
        let perDay: [[SnapEvent]] = days.map { DayEvents.split(store.events, day: $0).allDay }
        if perDay.contains(where: { !$0.isEmpty }) {
            HStack(alignment: .top, spacing: 0) {
                Text("dia todo")
                    .font(.system(size: 9))
                    .foregroundColor(Color.secondary)
                    .frame(width: Self.labelW - 8, alignment: .trailing)
                    .padding(.top, 3)
                Spacer().frame(width: 8)
                ForEach(0..<days.count, id: \.self) { i in
                    VStack(spacing: 2) {
                        ForEach(perDay[i]) { e in
                            chip(e, day: days[i], colors: colors)
                        }
                    }
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func chip(_ e: SnapEvent, day: Date, colors: [String: Color]) -> some View {
        let c = colors[e.cal] ?? Color.gray
        let key = e.id + "@" + String(Int(Cal.startOfDay(day).timeIntervalSince1970))
        return Text(e.title)
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(c.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .onTapGesture { selected = key }
            .popover(isPresented: popoverBinding(key), arrowEdge: .bottom) {
                EventDetail(event: e, calendarName: store.calendarName(e.cal), color: c)
            }
    }

    private func popoverBinding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { selected == key },
            set: { newValue in
                if !newValue && selected == key { selected = nil }
            }
        )
    }

    // MARK: Linha do tempo

    @ViewBuilder
    private func grid(_ colors: [String: Color]) -> some View {
        if scrollable {
            GeometryReader { geo in
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        content(width: geo.size.width, colors: colors)
                    }
                    .onAppear {
                        let h = max(0, Cal.hour(store.now) - 1)
                        DispatchQueue.main.async {
                            proxy.scrollTo("h\(h)", anchor: .top)
                        }
                    }
                }
            }
        } else {
            GeometryReader { geo in
                content(width: geo.size.width, colors: colors)
                    .offset(y: -CGFloat(firstHour) * Self.hourH)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .clipped()
            }
        }
    }

    private func content(width: CGFloat, colors: [String: Color]) -> some View {
        let colW = max(40, (width - Self.labelW) / CGFloat(max(1, days.count)))
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { h in
                    hourRow(h).id("h\(h)")
                }
            }
            HStack(spacing: 0) {
                Spacer().frame(width: Self.labelW)
                ForEach(0..<days.count, id: \.self) { i in
                    dayColumn(days[i], width: colW, colors: colors)
                }
            }
        }
        .frame(width: width, height: CGFloat(24) * Self.hourH, alignment: .topLeading)
    }

    private func hourRow(_ h: Int) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(height: 0.5)
                .padding(.leading, Self.labelW)
            Text(String(format: "%02d:00", h))
                .font(.system(size: 10))
                .foregroundColor(Color.secondary)
                .frame(width: Self.labelW - 8, alignment: .trailing)
                .offset(y: h == 0 ? 0 : -6)
        }
        .frame(height: Self.hourH, alignment: .topLeading)
    }

    private func dayColumn(_ day: Date, width: CGFloat, colors: [String: Color]) -> some View {
        let split = DayEvents.split(store.events, day: day)
        let dayStart = Cal.startOfDay(day)
        let ds = dayStart.timeIntervalSince1970
        let de = Cal.addDays(dayStart, 1).timeIntervalSince1970
        var items: [(SnapEvent, Double, Double)] = []
        for e in split.timed {
            let endSec = max(e.end, e.start + 900)
            items.append((e, max(e.start, ds), min(endSec, de)))
        }
        let placed = Lanes.pack(items)
        let isToday = Cal.isSameDay(day, store.now)
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 0.5, height: CGFloat(24) * Self.hourH)
            ForEach(placed) { pl in
                eventBlock(pl, ds: ds, width: width, colors: colors)
            }
            if isToday {
                nowLine(ds: ds, width: width)
            }
        }
        .frame(width: width, height: CGFloat(24) * Self.hourH, alignment: .topLeading)
    }

    private func eventBlock(_ pl: Placed, ds: Double, width: CGFloat, colors: [String: Color]) -> some View {
        let laneW = (width - 4) / CGFloat(pl.lanes)
        let x = 2 + CGFloat(pl.lane) * laneW
        let y = CGFloat((pl.start - ds) / 3600) * Self.hourH
        let h = max(20, CGFloat((pl.end - pl.start) / 3600) * Self.hourH - 1)
        let c = colors[pl.event.cal] ?? Color.gray
        let key = pl.id + "@" + String(Int(ds))
        return AEventBlock(event: pl.event, color: c, width: max(10, laneW - 2), height: h)
            .onTapGesture { selected = key }
            .popover(isPresented: popoverBinding(key), arrowEdge: .trailing) {
                EventDetail(event: pl.event, calendarName: store.calendarName(pl.event.cal), color: c)
            }
            .offset(x: x, y: y)
    }

    private func nowLine(ds: Double, width: CGFloat) -> some View {
        let y = CGFloat((store.now.timeIntervalSince1970 - ds) / 3600) * Self.hourH
        return ZStack(alignment: .leading) {
            Rectangle().fill(Color.red).frame(width: width, height: 1.5)
            Circle().fill(Color.red).frame(width: 8, height: 8).offset(x: -4)
        }
        .frame(width: width, height: 8)
        .offset(y: y - 4)
    }
}

// MARK: - Bloco de evento

struct AEventBlock: View {
    let event: SnapEvent
    let color: Color
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(color).frame(width: 3)
            content
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .background(color.opacity(0.20))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var content: some View {
        if height < 34 {
            (Text(event.title).font(.system(size: 12, weight: .semibold))
                + Text("  " + Cal.time(event.startDate)).font(.system(size: 11)).foregroundColor(Color.secondary))
                .lineLimit(1)
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(height >= 56 ? 3 : 2)
                Text(Cal.time(event.startDate) + " - " + Cal.time(event.endDate))
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - Detalhes do evento (popover)

struct EventDetail: View {
    let event: SnapEvent
    let calendarName: String
    let color: Color

    private var whenText: String {
        let day = Cal.fFullDate.string(from: event.startDate)
        return day + "\n" + Cal.timeRange(event)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(whenText)
                        .font(.subheadline)
                        .foregroundColor(Color.secondary)
                }
            }
            if let loc = event.location, !loc.isEmpty {
                Label(loc, systemImage: "mappin.and.ellipse")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !calendarName.isEmpty {
                Label(calendarName, systemImage: "calendar")
                    .font(.callout)
                    .foregroundColor(Color.secondary)
            }
            if let link = event.link, let url = URL(string: link) {
                Link("Abrir no Google Calendar", destination: url)
                    .font(.callout)
            }
        }
        .padding(14)
        .frame(width: 290, alignment: .leading)
    }
}
