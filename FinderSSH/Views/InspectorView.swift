import SwiftUI

/// Pannello "Ottieni informazioni".
struct InspectorView: View {
    @EnvironmentObject private var model: BrowserModel

    var body: some View {
        let selected = model.selectedItems
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !model.isConnected {
                    placeholder("Nessuna connessione")
                } else if selected.count == 1 {
                    details(selected[0])
                } else if selected.count > 1 {
                    multiple(selected)
                } else {
                    folderSummary
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func placeholder(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
    }

    @ViewBuilder
    private func details(_ item: RemoteItem) -> some View {
        HStack(alignment: .center, spacing: 10) {
            FileIcon(item: item, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(3)
                    .textSelection(.enabled)
                Text(item.isDirectory ? item.kindDescription : "\(item.kindDescription) – \(item.sizeDescription)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Divider()
        InfoSection(title: "Generali") {
            InfoRow(label: "Tipo:", value: item.kindDescription)
            if !item.isDirectory, let size = item.size {
                InfoRow(label: "Dimensione:",
                        value: String(localized: "\(item.sizeDescription) (\(size.formatted()) byte)"))
            }
            InfoRow(label: "Posizione:", value: RemoteItem.parent(of: item.path))
            InfoRow(label: "Modificato:", value: Formatters.fullDate(item.modified))
            InfoRow(label: "Ultimo accesso:", value: Formatters.fullDate(item.accessed))
        }
        InfoSection(title: "Condivisione e permessi") {
            InfoRow(label: "Proprietario:", value: item.owner)
            InfoRow(label: "Gruppo:", value: item.group)
            InfoRow(label: "Permessi:", value: "\(item.permissionsString)  (\(item.octalPermissions))", monospaced: true)
            PermissionGrid(mode: item.permissions)
        }
        InfoSection(title: "Percorso completo") {
            Text(item.path)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
        }
        HStack {
            if item.isDirectory {
                Button("Apri") { model.open(item) }
            } else {
                Button("Scarica") { model.downloadSelection() }
                Button("Apri") { model.open(item) }
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func multiple(_ items: [RemoteItem]) -> some View {
        let files = items.filter { !$0.isDirectory }
        let total = files.compactMap(\.size).reduce(0, +)
        Text("\(items.count) elementi")
            .font(.headline)
        Divider()
        InfoSection(title: "Generali") {
            InfoRow(label: "Cartelle:", value: "\(items.count - files.count)")
            InfoRow(label: "File:", value: "\(files.count)")
            InfoRow(label: "Dimensione file:",
                    value: ByteCountFormatter.string(fromByteCount: Int64(clamping: total), countStyle: .file))
        }
    }

    @ViewBuilder
    private var folderSummary: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(for: .folder))
                .resizable()
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.windowTitle).font(.headline)
                Text(model.profile?.endpointDescription ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        Divider()
        InfoSection(title: "Cartella corrente") {
            InfoRow(label: "Percorso:", value: model.currentPath, monospaced: true)
            InfoRow(label: "Elementi:", value: "\(model.items.count)")
            let size = model.items.filter { !$0.isDirectory }.compactMap(\.size).reduce(0, +)
            InfoRow(label: "File (totale):",
                    value: ByteCountFormatter.string(fromByteCount: Int64(clamping: size), countStyle: .file))
        }
        Text("Seleziona un elemento per vederne le informazioni.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

private struct InfoSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
    }
}

private struct InfoRow: View {
    let label: LocalizedStringKey
    let value: String
    var monospaced = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .foregroundStyle(.secondary)
                .frame(width: 96, alignment: .trailing)
            Text(value)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}

private struct PermissionGrid: View {
    let mode: UInt32?

    var body: some View {
        if mode != nil {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                GridRow {
                    Text("").gridColumnAlignment(.trailing)
                    Text("Lettura")
                    Text("Scrittura")
                    Text("Esecuzione")
                }
                .foregroundStyle(.secondary)
                row("Proprietario", shift: 6)
                row("Gruppo", shift: 3)
                row("Altri", shift: 0)
            }
            .font(.caption)
            .padding(.leading, 30)
        }
    }

    private func row(_ title: LocalizedStringKey, shift: UInt32) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            check(mode! & (0o4 << shift) != 0)
            check(mode! & (0o2 << shift) != 0)
            check(mode! & (0o1 << shift) != 0)
        }
    }

    private func check(_ on: Bool) -> some View {
        Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(on ? Color.accentColor : Color.secondary.opacity(0.5))
            .frame(maxWidth: .infinity)
    }
}
