// Janela principal: barra de navegacao, grade de dias e barra de estado.

import SwiftUI
import AppKit

struct PillButtonStyle: ButtonStyle {
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(prominent ? Color.accentColor : Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08))
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct IconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(Color.primary)
            .frame(width: 30, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.07))
            )
    }
}

struct MainView: View {
    @ObservedObject var store: Store

    var body: some View {
        Group {
            if store.phase == .ready {
                CalendarScreen(store: store)
            } else {
                SetupView(store: store)
            }
        }
        .frame(minWidth: 640, minHeight: 480)
        .sheet(isPresented: $store.showSettings) {
            SettingsView(store: store)
        }
    }
}

struct CalendarScreen: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            DayGridView(store: store, days: store.visibleDays, scrollable: !store.previewMode)
            Divider()
            statusBar
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Text(store.rangeTitle)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(1)
            Spacer()
            HStack(spacing: 2) {
                ForEach([1, 3, 4, 7], id: \.self) { n in
                    Button {
                        store.setDays(n)
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(store.settings.days == n ? Color.white : Color.primary)
                            .frame(width: 26, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(store.settings.days == n ? Color.accentColor : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
                Text("dias")
                    .font(.system(size: 11))
                    .foregroundColor(Color.secondary)
                    .padding(.leading, 4)
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
            Button {
                store.shift(-1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(IconButtonStyle())
            Button("Hoje") {
                store.goToday()
            }
            .buttonStyle(PillButtonStyle())
            Button {
                store.shift(1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(IconButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if store.sync == .syncing {
                Text("Sincronizando...")
                    .font(.caption)
                    .foregroundColor(Color.secondary)
            } else if let m = store.message {
                Text(m)
                    .font(.caption)
                    .foregroundColor(Color.red)
            } else {
                Text(store.statusText)
                    .font(.caption)
                    .foregroundColor(store.statusIsError ? Color.red : Color.secondary)
            }
            Spacer()
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(IconButtonStyle())
            Button {
                store.showSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(IconButtonStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}
