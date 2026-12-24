import SwiftUI

/// "@username" input with live format + availability checks. Used in
/// onboarding and in the one-time picker for accounts created earlier.
struct UsernameField: View {
    @Binding var username: String
    @Binding var status: Status
    let socialProfile: any SocialProfileServing
    /// Already chosen on another device — shown read-only.
    var lockedUsername: String?

    enum Status: Equatable {
        case idle
        case checking
        case available
        case taken
        case invalid(String)
        case locked

        var isReady: Bool { self == .available || self == .locked }
    }

    @State private var checkTask: Task<Void, Never>?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MonoField(label: TL(pl: "Nick", en: "Username", uk: "Нік", ru: "Ник", es: "Usuario")) {
                HStack(spacing: 2) {
                    Text(verbatim: "@")
                        .font(Tokens.Font.manrope(15, weight: 800))
                        .foregroundStyle(Tokens.Mono.muted)
                    TextField("anna.kowalska", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .textContentType(.username)
                        .disabled(lockedUsername != nil)
                    Spacer(minLength: 0)
                    statusIcon
                }
            }
            Text(statusText)
                .font(Tokens.Font.manrope(12, weight: 700))
                .foregroundStyle(statusColor)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 6)
        }
        .onAppear {
            if let lockedUsername {
                username = lockedUsername
                status = .locked
            } else if !username.isEmpty {
                scheduleCheck(username)
            }
        }
        .onChange(of: username) { _, value in
            // Never rewrite the text while typing — it drops keystrokes.
            // Checks (and the claim) use the normalised form.
            guard lockedUsername == nil else { return }
            scheduleCheck(UsernamePolicy.normalize(value))
        }
        .onChange(of: lockedUsername) { _, locked in
            guard let locked else { return }
            checkTask?.cancel()
            username = locked
            status = .locked
        }
        .onDisappear { checkTask?.cancel() }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .checking:
            ProgressView().controlSize(.small)
        case .available, .locked:
            Image(systemName: status == .locked ? "lock.fill" : "checkmark.circle.fill")
                .foregroundStyle(Tokens.Mono.strong)
        case .taken, .invalid:
            Image(systemName: "xmark.circle.fill").foregroundStyle(Tokens.Mono.danger)
        case .idle:
            EmptyView()
        }
    }

    private var statusText: String {
        switch status {
        case .idle, .checking:
            return TL(
                pl: "Litery a–z, cyfry, „.” i „_”. Potem nie da się go zmienić.",
                en: "Letters a–z, digits, \".\" and \"_\". It can't be changed later.",
                uk: "Літери a–z, цифри, «.» і «_». Змінити потім не можна.",
                ru: "Буквы a–z, цифры, «.» и «_». Потом изменить нельзя.",
                es: "Letras a–z, números, \".\" y \"_\". No se podrá cambiar después.")
        case .available:
            return TL(
                pl: "Wolny! Pamiętaj, potem go nie zmienisz.",
                en: "Available! Remember, you can't change it later.",
                uk: "Вільний! Пам'ятай: потім його не змінити.", ru: "Свободен! Помни: потом его не изменить.",
                es: "¡Disponible! Recuerda que no podrás cambiarlo.")
        case .taken:
            return TL(
                pl: "Ten nick jest już zajęty.", en: "This username is already taken.",
                uk: "Цей нік уже зайнятий.",
                ru: "Этот ник уже занят.", es: "Ese nombre de usuario ya está en uso.")
        case .invalid(let message):
            return message
        case .locked:
            return TL(
                pl: "Masz już nick i nie można go zmienić.",
                en: "You already have a username and it can't be changed.",
                uk: "У тебе вже є нік, змінити його не можна.",
                ru: "У тебя уже есть ник, изменить его нельзя.",
                es: "Ya tienes nombre de usuario y no se puede cambiar.")
        }
    }

    private var statusColor: Color {
        switch status {
        case .taken, .invalid: return Tokens.Mono.danger
        default: return Tokens.Mono.muted
        }
    }

    private func scheduleCheck(_ value: String) {
        checkTask?.cancel()
        if value.isEmpty {
            status = .idle
            return
        }
        if let problem = UsernamePolicy.problem(for: value) {
            status = .invalid(problem.message)
            return
        }
        status = .checking
        let service = socialProfile
        checkTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            let available = (try? await service.isUsernameAvailable(value)) ?? true
            guard !Task.isCancelled, UsernamePolicy.normalize(username) == value else { return }
            status = available ? .available : .taken
        }
    }
}

/// One-time username picker for accounts that existed before usernames.
struct UsernamePickerSheet: View {
    @Bindable var state: FriendsState
    let suggestion: String
    let onDone: (String) -> Void
    let onDismiss: () -> Void

    @State private var username = ""
    @State private var status: UsernameField.Status = .idle
    @State private var isSaving = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    MonoH1(
                        text: TL(
                            pl: "Wybierz nick", en: "Pick a username", uk: "Обери нік", ru: "Выбери ник",
                            es: "Elige tu usuario"),
                        sub: TL(
                            pl:
                                "Po nim znajdą Cię znajomi. Wybierz dobrze, potem nie da się go zmienić.",
                            en: "Friends will find you by it. Choose carefully, it can't be changed later.",
                            uk: "За ним тебе знайдуть друзі. Обирай уважно: потім змінити не можна.",
                            ru: "По нему тебя найдут друзья. Выбирай внимательно: потом изменить нельзя.",
                            es: "Así te encontrarán tus amigos. Elige bien: luego no se puede cambiar.")
                    )
                    UsernameField(username: $username, status: $status, socialProfile: state.socialProfile)
                        .monoCard(padding: 16)
                    if let errorText {
                        Text(errorText)
                            .font(Tokens.Font.manrope(12, weight: 700))
                            .foregroundStyle(Tokens.Mono.danger)
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.horizontal, Tokens.Space.screenPadding)
                .padding(.vertical, 12)
            }
            .background(Tokens.Palette.background.ignoresSafeArea())
            .monoNavigationTitle(TL(pl: "Nick", en: "Username", uk: "Нік", ru: "Ник", es: "Usuario"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MonoNavIcon(systemName: "xmark", accessibilityLabel: L("Zamknij"), action: onDismiss)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    MonoNavPill(title: L("Save")) {
                        Task { await save() }
                    }
                    .disabled(status != .available || isSaving)
                    .opacity(status == .available && !isSaving ? 1 : 0.45)
                }
            }
            .onAppear {
                if username.isEmpty { username = suggestion }
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await state.claimUsername(username)
            Haptics.success()
            onDone(UsernamePolicy.normalize(username))
        } catch UsernameClaimError.taken {
            status = .taken
        } catch {
            errorText = TL(
                pl: "Nie udało się zapisać. Spróbuj za chwilę.", en: "Couldn't save. Try again in a moment.",
                uk: "Не вдалося зберегти. Спробуй за хвилину.", ru: "Не удалось сохранить. Попробуй чуть позже.",
                es: "No se pudo guardar. Inténtalo en un momento.")
        }
    }
}
