// Primeira configuracao (credencial e login do Google) e tela de Ajustes.

import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SetupView: View {
    @ObservedObject var store: Store
    @State private var showManual = false
    @State private var clientId = ""
    @State private var clientSecret = ""
    @State private var pickFile = false

    var body: some View {
        // O ImageRenderer das previas nao desenha o conteudo de um ScrollView,
        // entao nas previas o conteudo vai direto, sem rolagem.
        Group {
            if store.previewMode {
                content
            } else {
                ScrollView { content }
            }
        }
        .fileImporter(isPresented: $pickFile, allowedContentTypes: [UTType.json]) { result in
            if case .success(let url) = result {
                store.importClient(url)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar")
                .font(.system(size: 46, weight: .light))
                .foregroundColor(Color.red)
            Text("Agenda")
                .font(.system(size: 26, weight: .semibold))
            Text("Seus eventos do Google Calendar, os mesmos que o Notion Calendar mostra, no widget da mesa e nesta janela.")
                .multilineTextAlignment(.center)
                .foregroundColor(Color.secondary)
                .frame(maxWidth: 440)
            if store.phase == .needsClient {
                clientStep
            } else {
                signInStep
            }
            if let m = store.message {
                Text(m)
                    .foregroundColor(Color.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }

    private var clientStep: some View {
        VStack(spacing: 14) {
            Text("Passo 1 de 2: credencial do Google")
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                Text("1. No Google Cloud, crie um projeto e ative a Google Calendar API.")
                Text("2. Crie uma credencial OAuth do tipo App para computador.")
                Text("3. Baixe o arquivo JSON e escolha-o aqui.")
            }
            .font(.callout)
            .foregroundColor(Color.secondary)
            .frame(maxWidth: 440, alignment: .leading)
            HStack(spacing: 10) {
                Button("Escolher arquivo JSON...") { pickFile = true }
                    .buttonStyle(PillButtonStyle(prominent: true))
                Button("Abrir o Google Cloud") {
                    if let url = URL(string: "https://console.cloud.google.com/apis/credentials") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(PillButtonStyle())
            }
            Button(showManual ? "Esconder campos manuais" : "Digitar o ID e o segredo à mão") {
                showManual.toggle()
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundColor(Color.accentColor)
            if showManual {
                VStack(spacing: 8) {
                    TextField("ID do cliente", text: $clientId)
                        .textFieldStyle(.roundedBorder)
                    SecureField("Segredo do cliente", text: $clientSecret)
                        .textFieldStyle(.roundedBorder)
                    Button("Salvar") {
                        store.saveClient(id: clientId, secret: clientSecret)
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                }
                .frame(maxWidth: 440)
            }
        }
    }

    private var signInStep: some View {
        VStack(spacing: 14) {
            Text("Passo 2 de 2: entrar com o Google")
                .font(.headline)
            Text("O navegador vai abrir. Escolha a conta que tem seus calendários e permita a leitura. Se o Google avisar que o app não foi verificado, toque em Avançado e continue: o app é seu.")
                .font(.callout)
                .foregroundColor(Color.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button(store.signingIn ? "Tentar de novo" : "Entrar com o Google") {
                store.signIn()
            }
            .buttonStyle(PillButtonStyle(prominent: true))
            if store.signingIn {
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Aguardando você concluir no navegador...")
                            .font(.callout)
                            .foregroundColor(Color.secondary)
                    }
                    Text("Se a página do Google deu erro ou fechou, clique em Tentar de novo.")
                        .font(.caption)
                        .foregroundColor(Color.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                }
            }
            Button("Trocar a credencial do Google") {
                store.changeClient()
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundColor(Color.accentColor)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Ajustes")
                    .font(.title2.bold())
                Spacer()
                Button("Concluído") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            Text("Calendários")
                .font(.headline)
            Text("Marque os calendários que aparecem no widget e na janela e escolha a cor de cada um.")
                .font(.callout)
                .foregroundColor(Color.secondary)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(store.calendars) { c in
                        calendarRow(c)
                        Divider()
                    }
                }
            }
            .frame(minHeight: 200)
            .background(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.12)))
            Toggle("Abrir a Agenda ao ligar o Mac", isOn: Binding(
                get: { store.settings.openAtLogin },
                set: { store.setOpenAtLogin($0) }
            ))
            if let m = store.message {
                Text(m).font(.callout).foregroundColor(Color.red)
            }
            HStack(spacing: 10) {
                Text(store.account.map { "Conectado como " + $0 } ?? "Conectado ao Google")
                    .font(.callout)
                    .foregroundColor(Color.secondary)
                Spacer()
                Button("Atualizar agora") {
                    Task { await store.refresh() }
                }
                Button("Sair da conta") {
                    store.signOut()
                }
            }
            Text("Agenda " + version)
                .font(.caption)
                .foregroundColor(Color.secondary)
        }
        .padding(20)
        .frame(width: 540, height: 540)
    }

    private func calendarRow(_ c: CalendarInfo) -> some View {
        HStack(spacing: 10) {
            Toggle(isOn: Binding(
                get: { store.isEnabled(c) },
                set: { store.setEnabled(c.id, $0) }
            )) {
                Text(c.name).lineLimit(1)
            }
            Spacer()
            ColorPicker("", selection: Binding(
                get: { Color(hex: store.colorHex(c)) },
                set: { store.setColor(c.id, hex: $0.hexString) }
            ), supportsOpacity: false)
            .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}

extension Color {
    // "#RRGGBB" a partir de uma cor do seletor.
    var hexString: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.gray
        let r = Int((ns.redComponent * 255).rounded())
        let g = Int((ns.greenComponent * 255).rounded())
        let b = Int((ns.blueComponent * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
