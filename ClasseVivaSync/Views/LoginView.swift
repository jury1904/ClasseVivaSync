import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var syncManager: SyncManager

    @State private var uid = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private enum Field {
        case uid, password
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        Image(systemName: "calendar.badge.checkmark")
                            .font(.system(size: 58))
                            .foregroundStyle(.red, .blue)
                            .padding(.top, 24)

                        Text("ClasseViva Sync")
                            .font(.largeTitle.bold())

                        Text("Collega il tuo account studente ClasseViva per creare automaticamente un Evento in Calendario e un Promemoria Apple con ora, materia e nome del prof.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    VStack(spacing: 14) {
                        TextField("Codice utente ClasseViva (es. S1234567X)", text: $uid)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.asciiCapable)
                            .textContentType(.username)
                            .focused($focusedField, equals: .uid)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))

                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .focused($focusedField, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { performLogin() }
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.horizontal)

                    if let error = syncManager.errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(error)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .padding(.horizontal)
                    }

                    Button(action: performLogin) {
                        HStack(spacing: 10) {
                            if syncManager.isLoggingIn {
                                ProgressView()
                                    .tint(.white)
                            }
                            Text(syncManager.isLoggingIn ? "Accesso in corso..." : "Accedi con ClasseViva")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(syncManager.isLoggingIn || uid.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                    .padding(.horizontal)

                    VStack(alignment: .leading, spacing: 8) {
                        Label("Credenziali salvate in modo sicuro nel Portachiavi iOS", systemImage: "lock.shield")
                        Label("Sincronizzazione automatica con Apple Calendario e Promemoria", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func performLogin() {
        focusedField = nil
        Task {
            await syncManager.login(uid: uid, password: password)
        }
    }
}
