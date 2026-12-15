// Ferramenta de build: desenha o widget, a janela e o icone em PNG, com dados de demonstracao.
// E a unica forma de ver o visual sem o Mac do Rafael. Uso: preview <pasta de saida>

import SwiftUI
import AppKit

struct AppIconView: View {
    // Bloco arredondado de 824 dentro de uma tela de 1024, raio 184, sem borda e sem sombra.
    var body: some View {
        ZStack {
            Color.clear
            VStack(spacing: 0) {
                ZStack {
                    Color(hex: "#E5413A")
                    Text("DEZ")
                        .font(.system(size: 118, weight: .bold))
                        .tracking(8)
                        .foregroundColor(Color.white)
                }
                .frame(height: 236)
                ZStack {
                    Color(hex: "#FAFAFA")
                    Text("15")
                        .font(.system(size: 420, weight: .light))
                        .foregroundColor(Color(hex: "#2B2B2B"))
                }
            }
            .frame(width: 824, height: 824)
            .clipShape(RoundedRectangle(cornerRadius: 184, style: .continuous))
        }
        .frame(width: 1024, height: 1024)
    }
}

@main
struct PreviewTool {
    @MainActor
    static func save<V: View>(_ view: V, _ path: String, scale: CGFloat) {
        let r = ImageRenderer(content: view)
        r.scale = scale
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
            print("ok \(path)")
        } else {
            print("FAIL \(path)")
        }
    }

    @MainActor
    static func widgetFrame(_ snap: Snapshot?, now: Date, size: WSize, dim: CGSize, vibrant: Bool, dark: Bool) -> some View {
        let pal = WPalette(vibrant: vibrant)
        let backdrop: String = vibrant ? "#4A5E5A" : (dark ? "#202427" : "#3B4A48")
        return AgendaWidgetView(snap: snap, now: now, size: size, vibrant: vibrant)
            .frame(width: dim.width, height: dim.height)
            .background(pal.background)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(20)
            .background(Color(hex: backdrop))
            .environment(\.colorScheme, dark ? ColorScheme.dark : ColorScheme.light)
    }

    @MainActor
    static func main() {
        let args = CommandLine.arguments
        let out = args.count > 1 ? args[1] : "previews"
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

        let now = Demo.referenceNow()
        let snap = Demo.snapshot(now: now)

        // Tamanhos aproximados dos widgets do macOS, em pontos.
        let sizes: [(String, WSize, CGSize)] = [
            ("pequeno", .small, CGSize(width: 170, height: 170)),
            ("medio", .medium, CGSize(width: 364, height: 170)),
            ("grande", .large, CGSize(width: 364, height: 382)),
            ("extragrande", .extraLarge, CGSize(width: 715, height: 382))
        ]
        for (name, size, dim) in sizes {
            save(widgetFrame(snap, now: now, size: size, dim: dim, vibrant: false, dark: false),
                 "\(out)/widget-\(name).png", scale: 2)
            save(widgetFrame(snap, now: now, size: size, dim: dim, vibrant: true, dark: false),
                 "\(out)/widget-\(name)-vibrante.png", scale: 2)
            save(widgetFrame(snap, now: now, size: size, dim: dim, vibrant: false, dark: true),
                 "\(out)/widget-\(name)-escuro.png", scale: 2)
        }

        // Sem login e com dados velhos
        let empty = Snapshot(v: 1, updatedAt: 0, signedIn: false,
                             message: "Abra o app Agenda e entre com o Google.", calendars: [], events: [])
        save(widgetFrame(empty, now: now, size: .medium, dim: CGSize(width: 364, height: 170), vibrant: false, dark: false),
             "\(out)/widget-medio-sem-login.png", scale: 2)
        var stale = snap
        stale.updatedAt = now.addingTimeInterval(-3 * 3600).timeIntervalSince1970
        save(widgetFrame(stale, now: now, size: .large, dim: CGSize(width: 364, height: 382), vibrant: false, dark: false),
             "\(out)/widget-grande-desatualizado.png", scale: 2)

        // Janela
        let store = Store(demoNow: now)
        let screen = CalendarScreen(store: store)
            .frame(width: 940, height: 680)
            .background(Color(nsColor: NSColor.windowBackgroundColor))
            .environment(\.colorScheme, ColorScheme.light)
        save(screen, "\(out)/janela.png", scale: 2)

        let store7 = Store(demoNow: now)
        store7.settings.days = 7
        let screen7 = CalendarScreen(store: store7)
            .frame(width: 1100, height: 680)
            .background(Color(nsColor: NSColor.windowBackgroundColor))
            .environment(\.colorScheme, ColorScheme.light)
        save(screen7, "\(out)/janela-7-dias.png", scale: 2)

        let setup1 = Store(demoNow: now)
        setup1.setPhaseForPreview(.needsClient)
        save(SetupView(store: setup1)
                .frame(width: 640, height: 560)
                .background(Color(nsColor: NSColor.windowBackgroundColor))
                .environment(\.colorScheme, ColorScheme.light),
             "\(out)/janela-passo-1.png", scale: 2)

        let setup2 = Store(demoNow: now)
        setup2.setPhaseForPreview(.needsSignIn)
        save(SetupView(store: setup2)
                .frame(width: 640, height: 480)
                .background(Color(nsColor: NSColor.windowBackgroundColor))
                .environment(\.colorScheme, ColorScheme.light),
             "\(out)/janela-passo-2.png", scale: 2)

        // Icone
        save(AppIconView(), "\(out)/icon-1024.png", scale: 1)
    }
}
