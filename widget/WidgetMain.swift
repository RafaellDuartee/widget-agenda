// Ponto de entrada da extensao WidgetKit da Agenda.

import WidgetKit
import SwiftUI

struct AgendaEntry: TimelineEntry {
    let date: Date
    let snap: Snapshot?
}

struct AgendaProvider: TimelineProvider {
    func placeholder(in context: Context) -> AgendaEntry {
        let now = Date()
        return AgendaEntry(date: now, snap: Demo.snapshot(now: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (AgendaEntry) -> Void) {
        let now = Date()
        // Na galeria de widgets, mostra um exemplo. Na mesa, os dados reais.
        let snap: Snapshot? = context.isPreview ? Demo.snapshot(now: now) : SnapshotStore.load()
        completion(AgendaEntry(date: now, snap: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AgendaEntry>) -> Void) {
        let snap = SnapshotStore.load()
        let now = Date()
        // Uma entrada a cada 5 minutos, para a linha de agora andar e o dia virar sozinho.
        // O app pede recarga a cada mudanca de eventos. A politica abaixo e so uma garantia.
        let step: TimeInterval = 5 * 60
        let aligned = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970 / step) * step)
        var entries: [AgendaEntry] = [AgendaEntry(date: now, snap: snap)]
        for i in 1..<36 {
            entries.append(AgendaEntry(date: aligned.addingTimeInterval(Double(i) * step), snap: snap))
        }
        let last = entries[entries.count - 1].date
        completion(Timeline(entries: entries, policy: .after(last)))
    }
}

struct AgendaEntryView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.widgetRenderingMode) var renderingMode
    let entry: AgendaEntry

    var size: WSize {
        switch family {
        case .systemSmall: return .small
        case .systemMedium: return .medium
        case .systemExtraLarge: return .extraLarge
        default: return .large
        }
    }

    var body: some View {
        let vibrant = renderingMode != .fullColor
        AgendaWidgetView(snap: entry.snap, now: entry.date, size: size, vibrant: vibrant)
            .containerBackground(for: .widget) { WPalette(vibrant: vibrant).background }
            .widgetURL(URL(string: "agenda://abrir"))
    }
}

struct AgendaWidget: Widget {
    let kind = "AgendaWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AgendaProvider()) { entry in
            AgendaEntryView(entry: entry)
        }
        .configurationDisplayName("Agenda")
        .description("Seus eventos de hoje e de amanhã, direto do Google Calendar.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
        .contentMarginsDisabled()
    }
}

@main
struct AgendaWidgetBundle: WidgetBundle {
    var body: some Widget {
        AgendaWidget()
    }
}
