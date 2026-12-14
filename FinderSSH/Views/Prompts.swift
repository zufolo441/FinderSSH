import SwiftUI

/// Foglio generico con un campo di testo (nuova cartella, rinomina, vai alla cartella).
struct TextPromptView: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey?
    let confirmTitle: LocalizedStringKey
    let onConfirm: (String) -> Void

    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(title: LocalizedStringKey, message: LocalizedStringKey?, initialText: String, confirmTitle: LocalizedStringKey,
         onConfirm: @escaping (String) -> Void) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        _text = State(initialValue: initialText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            if let message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            TextField("", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit(confirm)
            HStack {
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
    }

    private func confirm() {
        let value = text.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return }
        dismiss()
        onConfirm(value)
    }
}

/// Richiesta della password (o della passphrase della chiave) al momento della connessione.
struct PasswordPromptView: View {
    let prompt: BrowserModel.PasswordPrompt
    @EnvironmentObject private var model: BrowserModel
    @Environment(\.dismiss) private var dismiss
    @State private var secret = ""
    @State private var remember = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: prompt.kind == .password ? "lock.shield" : "key.horizontal")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 4) {
                    Group {
                        if prompt.kind == .password {
                            Text("Inserisci la password per “\(prompt.profile.endpointDescription)”")
                        } else {
                            Text("Inserisci la passphrase della chiave")
                        }
                    }
                    .font(.headline)
                    if prompt.kind == .passphrase {
                        Text(prompt.profile.privateKeyPath)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    if let error = prompt.errorMessage {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                }
            }
            SecureField(prompt.kind == .password ? LocalizedStringKey("Password") : LocalizedStringKey("Passphrase"),
                        text: $secret)
                .textFieldStyle(.roundedBorder)
                .onSubmit(submit)
            Toggle("Ricorda nel Portachiavi", isOn: $remember)
            HStack {
                Spacer()
                Button("Annulla", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Connetti", action: submit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(secret.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private func submit() {
        guard !secret.isEmpty else { return }
        let value = secret
        dismiss()
        model.submitSecret(value, remember: remember, for: prompt)
    }
}
