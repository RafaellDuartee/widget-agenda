// Ponto de entrada do app. Fica em segundo plano (sem Dock e sem barra de menu).
// A janela abre ao clicar no widget, ao abrir o app de novo ou na primeira configuracao.

import AppKit
import SwiftUI

@main
enum AgendaMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        store.start()
        // Aberto sozinho ao ligar o Mac: fica quieto, so o widget aparece.
        let quiet = store.settings.openAtLogin
            && store.phase == .ready
            && ProcessInfo.processInfo.systemUptime < 900
        if !quiet { showWindow() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // Clique no widget: agenda://abrir
    func application(_ application: NSApplication, open urls: [URL]) {
        showWindow()
    }

    @objc func showWindow() {
        if window == nil {
            let hosting = NSHostingController(rootView: MainView(store: store))
            hosting.sizingOptions = []
            let w = NSWindow(contentViewController: hosting)
            w.title = "Agenda"
            w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: 900, height: 700))
            w.minSize = NSSize(width: 640, height: 480)
            w.center()
            w.setFrameAutosaveName("AgendaMainWindow")
            window = w
        }
        if let w = window { placeOnMouseScreen(w) }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // Leva a janela para a tela onde esta o mouse (com varias telas, ela podia abrir em outra).
    private func placeOnMouseScreen(_ w: NSWindow) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        if w.screen === screen { return }
        let area = screen.visibleFrame
        var f = w.frame
        f.size.width = min(f.size.width, area.width)
        f.size.height = min(f.size.height, area.height)
        f.origin.x = area.midX - f.size.width / 2
        f.origin.y = area.midY - f.size.height / 2
        w.setFrame(f, display: true)
    }

    @objc func openSettings() {
        showWindow()
        if store.phase == .ready { store.showSettings = true }
    }

    @objc func refreshNow() {
        Task { await store.refresh() }
    }

    @objc func goToday() {
        store.goToday()
    }

    @objc func previousPeriod() {
        store.shift(-1)
    }

    @objc func nextPeriod() {
        store.shift(1)
    }

    private func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    private func buildMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Sobre a Agenda",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(item("Ajustes...", #selector(openSettings), ","))
        appMenu.addItem(item("Atualizar agora", #selector(refreshNow), "r"))
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Ocultar a Agenda", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Encerrar a Agenda", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        // Menu Editar: necessario para colar texto nos campos.
        let editItem = NSMenuItem()
        main.addItem(editItem)
        let edit = NSMenu(title: "Editar")
        edit.addItem(withTitle: "Desfazer", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Recortar", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copiar", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Colar", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Selecionar tudo", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit

        let viewItem = NSMenuItem()
        main.addItem(viewItem)
        let view = NSMenu(title: "Visualizar")
        view.addItem(item("Hoje", #selector(goToday), "t"))
        view.addItem(item("Período anterior", #selector(previousPeriod), "["))
        view.addItem(item("Próximo período", #selector(nextPeriod), "]"))
        viewItem.submenu = view

        let winItem = NSMenuItem()
        main.addItem(winItem)
        let win = NSMenu(title: "Janela")
        win.addItem(withTitle: "Fechar", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "Minimizar", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = win

        NSApp.mainMenu = main
    }
}
