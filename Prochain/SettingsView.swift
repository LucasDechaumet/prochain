import SwiftUI

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var login = ""
    @State private var password = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?

    private var canConnect: Bool {
        !login.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isConnecting
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.hasAccount { connectedSection } else { loginSection }
                stopsSection
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
            .onAppear { if login.isEmpty { login = store.login } }
        }
    }

    private var loginSection: some View {
        Section {
            TextField("E-mail", text: $login)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Mot de passe", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit(connect)
            Button(action: connect) {
                HStack {
                    Text("Connexion")
                    Spacer()
                    if isConnecting { ProgressView() }
                }
            }
            .disabled(!canConnect)
        } header: {
            Text("Compte Data Grand Lyon")
        } footer: {
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
    }

    private var connectedSection: some View {
        Section("Compte Data Grand Lyon") {
            Label(store.login, systemImage: "checkmark.circle.fill")
            Button("Se déconnecter", role: .destructive) { store.disconnect() }
        }
    }

    private var stopsSection: some View {
        Section {
            ForEach(store.stops) { StopRowView(stop: $0) }
                .onDelete { store.removeStops(at: $0) }
                .onMove { store.moveStops(from: $0, to: $1) }
            NavigationLink {
                StopPicker()
            } label: {
                Label("Ajouter des arrêts", systemImage: "plus")
            }
        } header: {
            HStack {
                Text("Arrêts suivis")
                Spacer()
                if !store.stops.isEmpty { EditButton().font(.subheadline) }
            }
        }
    }

    private func connect() {
        guard canConnect else { return }
        isConnecting = true
        errorMessage = nil
        Task {
            defer { isConnecting = false }
            do {
                try await store.connect(login: login, password: password)
                password = ""
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct StopRowView: View {
    @Environment(Store.self) private var store
    let stop: StopChoice

    private var direction: String? {
        if let name = store.direction(of: stop) { return "vers \(name)" }
        // Quelques lignes, surtout scolaires, ne publient pas leur terminus.
        return switch stop.way {
        case "A": "Sens aller"
        case "R": "Sens retour"
        default: nil
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            LineBadge(stop: stop)
            VStack(alignment: .leading, spacing: 2) {
                Text(stop.name).foregroundStyle(.primary)
                if let direction {
                    Text(direction).font(.subheadline).foregroundStyle(.primary)
                }
                if !stop.city.isEmpty {
                    Text(stop.city).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }
}
