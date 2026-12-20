import SwiftUI
import UniformTypeIdentifiers

/// Finestra "Registro connessioni": fasi delle connessioni, chiavi dei server, autenticazione ed errori.
struct ConnectionLogView: View {
    @ObservedObject private var log = ConnectionLog.shared
    @State private var search = ""
    @State private var showDetails = false

    private var visible: [ConnectionLog.Entry] {
        log.entries.filter { entry in
            (showDetails || entry.level >= .info)
                && (search.isEmpty || entry.line.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        let list = visible
        ScrollViewReader { proxy in
            List(list) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.date.formatted(date: .omitted, time: .standard))
                        .foregroundStyle(.secondary)
                    Text(entry.level.symbol)
                        .foregroundStyle(color(entry.level))
                        .frame(width: 14)
                    Text(entry.source)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: 130, alignment: .leading)
                    Text(entry.message)
                        .foregroundStyle(entry.level >= .warning ? color(entry.level) : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 11, design: .monospaced))
                .id(entry.id)
            }
            .listStyle(.plain)
            .overlay {
                if list.isEmpty {
                    Text(log.entries.isEmpty ? LocalizedStringKey("Nessun messaggio: connettiti a un server per vedere qui le fasi della connessione.")
                                             : LocalizedStringKey("Nessun messaggio corrisponde alla ricerca."))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding()
                }
            }
            .onChange(of: log.entries.count) {
                if let last = visible.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
            .onAppear {
                if let last = list.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Cerca nel registro")
        .toolbar {
            ToolbarItemGroup {
                Toggle(isOn: $showDetails) {
                    Label("Dettagli", systemImage: "text.magnifyingglass")
                }
                .help("Mostra anche i messaggi di dettaglio della libreria SSH")
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(log.text(of: list), forType: .string)
                } label: {
                    Label("Copia", systemImage: "doc.on.doc")
                }
                .help("Copia i messaggi mostrati")
                .disabled(list.isEmpty)
                Button(action: save) {
                    Label("Salva…", systemImage: "square.and.arrow.down")
                }
                .help("Salva il registro in un file di testo")
                .disabled(log.entries.isEmpty)
                Button {
                    log.clear()
                } label: {
                    Label("Svuota", systemImage: "trash")
                }
                .help("Svuota il registro")
                .disabled(log.entries.isEmpty)
            }
        }
        .frame(minWidth: 640, minHeight: 300)
    }

    private func color(_ level: ConnectionLog.Level) -> Color {
        switch level {
        case .debug: return .secondary
        case .info: return .accentColor
        case .warning: return .orange
        case .error: return .red
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        let stamp = Date().formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "FinderSSH-registro-\(stamp).txt"
        if panel.runModal() == .OK, let url = panel.url {
            try? (log.text(of: log.entries) + "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
