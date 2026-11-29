import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = "system"
    @State private var showDiscard = false
    @AppStorage("geminiCoaching") private var coaching = true
    @AppStorage("countAloud") private var countAloud = true
    @AppStorage("sendCoachImages") private var sendImages = true
    @State private var checking = false
    @State private var connectionMessage: String?
    @State private var connectionOK = false
    @State private var saveError: String?
    @State private var checkTask: Task<Void, Never>?
    @State private var key = Keychain.get(Keychain.geminiKey) ?? ""
    @State private var savedKey = Keychain.get(Keychain.geminiKey) ?? ""

    private var hasKeyChanges: Bool { key.trimmingCharacters(in: .whitespacesAndNewlines) != savedKey }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("API key").font(.subheadline)
                        SecureField("Paste your Gemini key", text: $key)
                            .accessibilityLabel("Gemini API key")
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                    }
                    Toggle("Coach me after each set", isOn: $coaching)
                    Toggle("Include set photos", isOn: $sendImages)
                    Button(checking ? "Checking connection…" : "Check connection") {
                        checking = true
                        connectionMessage = nil
                        let testedKey = key
                        checkTask = Task {
                            defer { checking = false }
                            do {
                                try await GeminiCoach.checkConnection(key: testedKey)
                                guard !Task.isCancelled else { return }
                                connectionOK = true
                                connectionMessage = "API key accepted. Coaching model found."
                            } catch {
                                guard !Task.isCancelled else { return }
                                connectionOK = false
                                connectionMessage = error.localizedDescription
                            }
                        }
                    }
                    .disabled(checking || key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let connectionMessage {
                        Label(connectionMessage, systemImage: connectionOK ? "checkmark.circle" : "exclamationmark.circle")
                            .foregroundStyle(connectionOK ? AppTheme.accent : Color.orange)
                    }
                } header: {
                    Text("Gemini coaching")
                } footer: {
                    Text("The key is stored in this iPhone’s Keychain. Coaching sends set measurements to Google. If photos are enabled, it also sends up to 6 still frames.")
                }
                Section {
                    Link("Create a Gemini API key", destination: URL(string: "https://aistudio.google.com/apikey")!)
                }
                Section("Appearance") {
                    Picker("Theme", selection: $appearance) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }
                }
                Section("Voice") {
                    Toggle("Count reps aloud", isOn: $countAloud)
                }
            }
            .navigationTitle("Settings")
            .interactiveDismissDisabled(hasKeyChanges)
            .confirmationDialog("Discard API key changes?", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .onChange(of: key) { _, _ in
                checkTask?.cancel()
                connectionMessage = nil
            }
            .onDisappear { checkTask?.cancel() }
            .alert("Cannot save key", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
                Button("OK") { saveError = nil }
            } message: { Text(saveError ?? "") }
            .toolbar {
                if hasKeyChanges {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { showDiscard = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(hasKeyChanges ? "Save" : "Done") {
                        do {
                            let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
                            if value != savedKey { try Keychain.set(Keychain.geminiKey, value) }
                            savedKey = value
                            dismiss()
                        } catch { saveError = error.localizedDescription }
                    }
                }
            }
        }
    }
}
