import SwiftUI

// swiftlint:disable type_body_length file_length

/// Dedicated Settings hub raised from Profile. Holds everything that
/// used to live inline on Profile but is "infrequent" — reminders,
/// privacy, AI calibration, streak history, onboarding replay, data
/// export, legal pages, and account actions.
///
/// Profile keeps the "everyday" surfaces (goals, stats, achievements,
/// heatmap) so the Profile screen reads as identity-and-progress and
/// this screen reads as preferences-and-data.
struct SettingsView: View {
    let user: User?
    let streak: Streak?
    let exportService: DataExportService
    let csvExportService: MealCSVExportService
    let bundleExportService: DataBundleExportService
    let mealSearchService: MealSearchService
    let mealRepository: MealRepository
    let photoStore: MealPhotoStore?
    let streakCalendarService: StreakCalendarService
    let calibrationService: CalibrationService
    let privacyStore: PrivacyStore
    let entitlementsStore: EntitlementsStore
    let paywallCoordinator: PaywallCoordinator
    var weightService: WeightService?
    var workoutService: WorkoutService?
    let onSignOut: () -> Void
    let onDeleteAccount: () async throws -> Void
    let onRestartOnboarding: () throws -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(LocalizationStore.self) private var localizationStore

    private var activeLanguageLabel: String {
        let code = localizationStore.locale.identifier
        let primary = String(code.prefix(2))
        return LocalizationStore.supportedLanguages
            .first(where: { $0.code == primary })
            .map { "\($0.flag)  \($0.nativeName)" } ?? primary.uppercased()
    }

    @State private var sharedFile: SharedFile?
    @State private var isPreparingExport = false
    @State private var isCSVRangePresented = false
    @State private var isPreparingBundle = false
    @State private var isEditingPreferences = false
    @State private var isPrivacyPresented = false
    @State private var isCalibrating = false
    @State private var isStreakCalendarPresented = false
    @State private var isRestartOnboardingConfirmed = false
    @State private var isSearchPresented = false
    @State private var searchSelectedMeal: MealEntry?
    @State private var isHelpPresented = false
    @State private var isLegalPresented = false
    @State private var isSourcesPresented = false
    @State private var isConnectionsPresented = false
    @State private var deleteConfirmation = false
    @State private var isDeletingAccount = false
    @State private var exportError: String?
    @State private var accountActionError: String?
    @State private var orphanSweepResult: Int?
    @State private var isImportingHealth = false
    @State private var healthImportStatus: String?

    @AppStorage("preferences.morningReminderEnabled") private var morningReminderEnabled = true
    @AppStorage("preferences.streakRiskEnabled") private var streakRiskEnabled = true
    @AppStorage("preferences.eveningReminderEnabled") private var eveningReminderEnabled = true
    @AppStorage(AppAccentPalette.storageKey) private var accentRaw = AppAccentPalette.rose.rawValue

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                MonoH1(text: settingsTitle)
                preferencesSection
                integrationsSection
                dataSection
                legalSection
                accountSection
                appVersionFooter
            }
            .padding(.horizontal, Tokens.Space.screenPadding)
            .id(accentRaw)
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.background.ignoresSafeArea())
        .monoNavigationTitle(settingsTitle)
        .sheet(isPresented: $isPrivacyPresented) {
            PrivacySettingsSheet(store: privacyStore) { isPrivacyPresented = false }
        }
        .sheet(isPresented: $isEditingPreferences) {
            if let user {
                PreferencesView(user: user) { isEditingPreferences = false }
            }
        }
        .sheet(isPresented: $isCalibrating) {
            if let user {
                CalibrationView(
                    userRemoteID: user.remoteID,
                    service: calibrationService,
                    onDismiss: { isCalibrating = false }
                )
            }
        }
        .sheet(isPresented: $isStreakCalendarPresented) {
            StreakCalendarSheet(
                service: streakCalendarService,
                onDismiss: { isStreakCalendarPresented = false }
            )
        }
        .sheet(item: $sharedFile) { file in
            ShareSheet(activityItems: [file.url])
        }
        .sheet(isPresented: $isCSVRangePresented) {
            CSVExportRangeSheet(
                onExport: { from, to in
                    isCSVRangePresented = false
                    runCSVExport(from: from, to: to)
                },
                onDismiss: { isCSVRangePresented = false }
            )
        }
        .sheet(isPresented: $isSearchPresented) {
            MealSearchSheet(
                service: mealSearchService,
                onSelect: { meal in
                    isSearchPresented = false
                    searchSelectedMeal = meal
                },
                onDismiss: { isSearchPresented = false }
            )
        }
        .sheet(item: $searchSelectedMeal) { meal in
            MealDetailSheet(
                meal: meal,
                repository: mealRepository,
                photoStore: photoStore,
                onDismiss: { searchSelectedMeal = nil },
                onChanged: {}
            )
        }
        .sheet(isPresented: $isHelpPresented) {
            HelpFAQSheet(onDismiss: { isHelpPresented = false })
        }
        .sheet(isPresented: $isSourcesPresented) {
            HealthSourcesSheet(onDismiss: { isSourcesPresented = false })
        }
        .sheet(isPresented: $isLegalPresented) {
            LegalSheet(onDismiss: { isLegalPresented = false })
        }
        .sheet(isPresented: $isConnectionsPresented) {
            ConnectionsView(
                user: user,
                weightService: weightService,
                workoutService: workoutService,
                onDismiss: { isConnectionsPresented = false }
            )
        }
        .alert(deleteAccountQuestion, isPresented: $deleteConfirmation) {
            Button(cancelTitle, role: .cancel) {}
            Button(deleteTitle, role: .destructive) {
                Task { await runDeleteAccount() }
            }
        } message: {
            Text(deleteAccountMessage)
        }
        .alert(
            accountActionFailedTitle,
            isPresented: Binding(
                get: { accountActionError != nil },
                set: { if !$0 { accountActionError = nil } }
            )
        ) {
            Button(okTitle, role: .cancel) {}
        } message: {
            Text(accountActionError ?? "")
        }
        .alert(
            exportFailedTitle,
            isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })
        ) {
            Button(okTitle, role: .cancel) {}
        } message: {
            Text(exportError ?? "")
        }
    }

    // MARK: - Preferences

    private var settingsBackground: some View {
        ScreenBackground(mood: .calm)
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader(number: "01", title: preferencesTitle)
            VStack(spacing: 0) {
                if AppConfig.isPaymentsEnabled {
                    NavigationLink {
                        SubscriptionSettingsView(
                            entitlementsStore: entitlementsStore, paywallCoordinator: paywallCoordinator)
                    } label: {
                        MonoRow(
                            icon: "star", title: SubscriptionSettingsView.screenTitle,
                            sub: entitlementsStore.current.isPremium ? "Fitgram Premium" : freePlanRowSubtitle)
                    }
                    .buttonStyle(.plain)
                    MonoRowDivider()
                }
                actionRow(
                    symbol: "bell",
                    title: preferencesTitle,
                    role: nil,
                    action: { isEditingPreferences = true },
                    subtitle: preferencesRowTitle
                )
                .disabled(user == nil)
                MonoRowDivider()
                NavigationLink {
                    LanguageSettingsView(store: localizationStore) {}
                } label: {
                    MonoRow(icon: "globe", title: appLanguageTitle, sub: activeLanguageLabel)
                }
                .buttonStyle(.plain)
                MonoRowDivider()
                NavigationLink {
                    AppearanceSettingsView()
                } label: {
                    MonoRow(icon: "paintpalette", title: appearanceTitle, sub: appearanceSubtitle)
                }
                .buttonStyle(.plain)
                MonoRowDivider()
                actionRow(
                    symbol: "camera",
                    title: aiCalibrationTitle,
                    role: nil,
                    action: { isCalibrating = true }
                )
                .disabled(user == nil)
                MonoRowDivider()
                actionRow(
                    symbol: "flame",
                    title: streakHistoryTitle,
                    role: nil,
                    action: { isStreakCalendarPresented = true }
                )
                MonoRowDivider()
                actionRow(
                    symbol: "arrow.counterclockwise",
                    title: restartOnboardingTitle,
                    role: nil,
                    action: { isRestartOnboardingConfirmed = true }
                )
                MonoRowDivider()
                actionRow(
                    symbol: "shield",
                    title: privacyRowTitle,
                    role: nil,
                    action: { isPrivacyPresented = true }
                )
            }
            .monoRowsCard()
        }
        .confirmationDialog(
            repeatOnboardingQuestion,
            isPresented: $isRestartOnboardingConfirmed,
            titleVisibility: .visible
        ) {
            Button(repeatTitle, role: .destructive, action: runRestartOnboarding)
            Button(cancelTitle, role: .cancel) {}
        } message: {
            Text(repeatOnboardingMessage)
        }
    }

    private var privacyRowTitle: String {
        switch privacyStore.current.visibility {
        case .privateOnly: return privacyOffTitle
        case .friendsOnly: return privacyFriendsTitle
        case .publicLink: return privacyLinkTitle
        }
    }

    private var preferencesRowTitle: String {
        let enabled = [morningReminderEnabled, streakRiskEnabled, eveningReminderEnabled]
            .filter { $0 }
            .count
        if enabled == 3 {
            return remindersThemeUnitsTitle
        }
        if enabled == 0 {
            return remindersMutedTitle
        }
        return String.localizedStringWithFormat(remindersActiveFormat, enabled)
    }

    // MARK: - Data

    @ViewBuilder
    private var integrationsSection: some View {
        if weightService != nil, user != nil {
            VStack(alignment: .leading, spacing: 0) {
                groupHeader(number: "02", title: integrationsTitle)
                VStack(spacing: 0) {
                    actionRow(
                        symbol: "heart.fill",
                        title: "Apple Health",
                        role: nil,
                        action: { isConnectionsPresented = true },
                        subtitle: appleHealthSubtitle
                    )
                    MonoRowDivider()
                    NavigationLink {
                        ActivitySettingsView()
                    } label: {
                        MonoRow(icon: "figure.run", title: activitySettingsTitle, sub: activitySettingsSubtitle)
                    }
                    .buttonStyle(.plain)
                    MonoRowDivider()
                    actionRow(
                        symbol: "square.and.arrow.down",
                        title: healthImportRowTitle,
                        role: nil,
                        action: { Task { await runHealthImport() } },
                        subtitle: appleHealthHint
                    )
                    .disabled(isImportingHealth)
                }
                .monoRowsCard()
                MonoHint(text: connectionsHint)
                    .padding(.top, 8)
            }
        }
    }

    private var appleHealthSubtitle: String {
        TL(
            pl: "Treningi, aktywność i waga z Apple Health", en: "Workouts, activity and weight from Apple Health",
            uk: "Тренування, активність і вага з Apple Health", ru: "Тренировки, активность и вес из Apple Health",
            es: "Entrenos, actividad y peso de Apple Health")
    }

    private var healthImportRowTitle: String {
        if isImportingHealth { return importingHealthTitle }
        if let healthImportStatus { return healthImportStatus }
        return importWeightHealthTitle
    }

    private func runHealthImport() async {
        guard let weightService, let user, !isImportingHealth else { return }
        isImportingHealth = true
        defer { isImportingHealth = false }
        let importer = HealthImporter(
            health: HealthKitService(),
            weightService: weightService
        )
        let result = await importer.runImport(for: user.remoteID)
        healthImportStatus = Self.healthMessage(for: result)
        Haptics.light()
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            healthImportStatus = nil
        }
    }

    static func healthMessage(for result: HealthImporter.ImportResult) -> String {
        switch result {
        case .unavailable:
            return TL(
                pl: "Na tym urządzeniu nie ma Apple Health",
                en: "Apple Health isn't available on this device",
                uk: "На цьому пристрої немає Apple Health",
                ru: "На этом устройстве нет Apple Health",
                es: "Apple Health no está disponible en este dispositivo"
            )
        case .denied:
            return TL(
                pl: "Brak zgody. Włączysz ją w Ustawieniach iPhone'a",
                en: "No permission. Turn it on in iPhone Settings",
                uk: "Немає дозволу. Увімкни його в Налаштуваннях iPhone",
                ru: "Нет доступа. Включи его в Настройках iPhone",
                es: "Sin permiso. Actívalo en los Ajustes del iPhone"
            )
        case .imported(let count):
            return String.localizedStringWithFormat(
                TL(
                    pl: "Zaimportowane wpisy: %lld",
                    en: "Entries imported: %lld",
                    uk: "Імпортовано записів: %lld",
                    ru: "Импортировано записей: %lld",
                    es: "Registros importados: %lld"
                ),
                count
            )
        case .noNewSamples:
            return TL(
                pl: "Brak nowych wpisów",
                en: "No new entries",
                uk: "Немає нових записів",
                ru: "Нет новых записей",
                es: "No hay entradas nuevas"
            )
        case .failed:
            return TL(
                pl: "Spróbuj ponownie za chwilę",
                en: "Try again in a moment",
                uk: "Спробуй ще раз трохи пізніше",
                ru: "Попробуй ещё раз чуть позже",
                es: "Inténtalo de nuevo en un momento"
            )
        }
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader(number: "03", title: yourDataTitle)
            VStack(spacing: 0) {
                actionRow(
                    symbol: "doc.text",
                    title: isPreparingExport ? preparingTitle : jsonExportTitle,
                    role: nil,
                    action: { Task { await runExport() } }
                )
                .disabled(isPreparingExport || user == nil)
                MonoRowDivider()
                actionRow(
                    symbol: "list.bullet",
                    title: csvExportTitle,
                    role: nil,
                    action: { isCSVRangePresented = true }
                )
                MonoRowDivider()
                actionRow(
                    symbol: "magnifyingglass",
                    title: searchHistoryTitle,
                    role: nil,
                    action: { isSearchPresented = true }
                )
                MonoRowDivider()
                actionRow(
                    symbol: "doc.zipper",
                    title: bundleRowTitle,
                    role: nil,
                    action: { runBundleExport() }
                )
                .disabled(isPreparingBundle || user == nil)
                if photoStore != nil {
                    MonoRowDivider()
                    actionRow(
                        symbol: "trash",
                        title: photosRowTitle,
                        role: nil,
                        action: { runOrphanPhotoSweep() }
                    )
                }
            }
            .monoRowsCard()
        }
    }

    private var photosRowTitle: String {
        if let orphanSweepResult {
            return String.localizedStringWithFormat(removedPhotosFormat, orphanSweepResult)
        }
        if let size = photoCacheSize {
            return String.localizedStringWithFormat(cleanPhotosWithSizeFormat, String(describing: size))
        }
        return cleanPhotosTitle
    }

    private var photoCacheSize: String? {
        guard let store = photoStore else { return nil }
        let bytes = store.totalBytesOnDisk()
        guard bytes > 0 else { return nil }
        let mb = Double(bytes) / (1024 * 1024)
        if mb < 1 {
            let kb = Double(bytes) / 1024
            return "\(Int(kb.rounded())) KB"
        }
        return "\(String(format: "%.1f", mb)) MB"
    }

    private var bundleRowTitle: String {
        isPreparingBundle ? bundlingTitle : fullBundleTitle
    }

    private func runOrphanPhotoSweep() {
        guard let photoStore else { return }
        let removed = mealRepository.cleanupOrphanedPhotos(in: photoStore)
        orphanSweepResult = removed
        Haptics.light()
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            orphanSweepResult = nil
        }
    }

    private func runBundleExport() {
        guard let user, !isPreparingBundle else { return }
        isPreparingBundle = true
        Task { @MainActor in
            defer { isPreparingBundle = false }
            do {
                let url = try bundleExportService.export(forUser: user.remoteID)
                sharedFile = SharedFile(url: url)
            } catch {
                exportError = String.localizedStringWithFormat(L("Export failed: %@"), String(describing: error))
            }
        }
    }

    private func runCSVExport(from: Date?, to: Date?) {
        do {
            let url = try csvExportService.export(from: from, to: to)
            sharedFile = SharedFile(url: url)
        } catch {
            exportError = String.localizedStringWithFormat(L("Export failed: %@"), String(describing: error))
        }
    }

    private func runExport() async {
        guard let user, !isPreparingExport else { return }
        isPreparingExport = true
        defer { isPreparingExport = false }
        do {
            let url = try exportService.export(for: user.remoteID)
            sharedFile = SharedFile(url: url)
        } catch {
            exportError = error.localizedDescription
        }
    }

    // MARK: - Legal

    private var legalSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader(number: "04", title: legalHelpTitle)
            VStack(spacing: 0) {
                Button {
                    isHelpPresented = true
                } label: {
                    legalRow(symbol: "questionmark.circle", title: helpFAQTitle)
                }
                .buttonStyle(.plain)
                MonoRowDivider()
                Button {
                    isLegalPresented = true
                } label: {
                    legalRow(symbol: "shield", title: legalPrivacyTitle)
                }
                .buttonStyle(.plain)
                MonoRowDivider()
                Button {
                    isSourcesPresented = true
                } label: {
                    legalRow(symbol: "book.closed", title: HealthSourcesSheet.screenTitle)
                }
                .buttonStyle(.plain)
            }
            .monoRowsCard()
        }
    }

    // MARK: - Account

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader(number: "05", title: accountTitle)
            VStack(spacing: 0) {
                actionRow(
                    symbol: "rectangle.portrait.and.arrow.right",
                    title: signOutTitle,
                    role: nil,
                    action: onSignOut,
                    showsChevron: false
                )
                MonoRowDivider()
                actionRow(
                    symbol: "trash",
                    title: isDeletingAccount ? deletingAccountTitle : deleteAccountTitle,
                    role: .destructive,
                    action: { deleteConfirmation = true },
                    showsChevron: false
                )
                .disabled(isDeletingAccount)
            }
            .monoRowsCard()
        }
    }

    private func runDeleteAccount() async {
        guard !isDeletingAccount else { return }
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        do {
            try await onDeleteAccount()
        } catch AuthError.canceled {
            // The user closed the Apple confirmation sheet — nothing was deleted.
        } catch {
            accountActionError = deleteAccountFailedMessage
        }
    }

    private func runRestartOnboarding() {
        do {
            try onRestartOnboarding()
        } catch {
            accountActionError = restartOnboardingFailedMessage
        }
    }

    // MARK: - Footer

    private var appVersionFooter: some View {
        Text(String.localizedStringWithFormat(L("Fitgram %@"), Self.appVersionString) + " · " + madeInPolandTitle)
            .font(Tokens.Font.manrope(12, weight: 600))
            .foregroundStyle(Tokens.Mono.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.top, 22)
            .padding(.bottom, 34)
    }

    private static var appVersionString: String {
        let info = Bundle.main.infoDictionary
        let short = (info?["CFBundleShortVersionString"] as? String) ?? "0"
        let build = (info?["CFBundleVersion"] as? String) ?? "0"
        return "v\(short) (\(build))"
    }

    // MARK: - Localized Copy

    private var settingsTitle: String {
        TL(pl: "Ustawienia", en: "Settings", uk: "Налаштування", ru: "Настройки", es: "Ajustes")
    }

    private var preferencesTitle: String {
        TL(pl: "Preferencje", en: "Preferences", uk: "Налаштування", ru: "Настройки", es: "Preferencias")
    }

    private var appLanguageTitle: String {
        TL(
            pl: "Język aplikacji", en: "App language", uk: "Мова застосунку", ru: "Язык приложения",
            es: "Idioma de la app")
    }

    private var aiCalibrationTitle: String {
        TL(
            pl: "Dopasowanie AI", en: "AI tuning", uk: "Налаштування ШІ", ru: "Настройка ИИ",
            es: "Ajuste de la IA")
    }

    private var appearanceTitle: String {
        TL(
            pl: "Wygląd aplikacji", en: "App appearance", uk: "Вигляд застосунку", ru: "Внешний вид",
            es: "Apariencia de la app")
    }

    private var appearanceSubtitle: String {
        TL(pl: "Motyw i ikona", en: "Theme and icon", uk: "Тема та іконка", ru: "Тема и иконка", es: "Tema e icono")
    }

    private var streakHistoryTitle: String {
        TL(
            pl: "Historia serii", en: "Streak history", uk: "Історія серії", ru: "История серии",
            es: "Historial de racha")
    }

    private var restartOnboardingTitle: String {
        TL(
            pl: "Przejdź konfigurację od nowa", en: "Redo the setup", uk: "Пройти налаштування ще раз",
            ru: "Пройти настройку заново",
            es: "Repetir la configuración")
    }

    private var remindersThemeUnitsTitle: String {
        TL(
            pl: "Przypomnienia, motyw, jednostki",
            en: "Reminders, theme, units",
            uk: "Нагадування, тема, одиниці",
            ru: "Напоминания, тема, единицы",
            es: "Recordatorios, tema, unidades"
        )
    }

    private var remindersMutedTitle: String {
        TL(
            pl: "Przypomnienia wyłączone", en: "Reminders off", uk: "Нагадування вимкнено",
            ru: "Напоминания выключены", es: "Recordatorios desactivados")
    }

    private var remindersActiveFormat: String {
        TL(
            pl: "Przypomnienia (włączone %lld z 3)",
            en: "Reminders (%lld of 3 on)",
            uk: "Нагадування (увімкнено %lld з 3)",
            ru: "Напоминания (включено %lld из 3)",
            es: "Recordatorios (%lld de 3 activos)"
        )
    }

    private var privacyOffTitle: String {
        TL(
            pl: "Prywatność: tylko ja", en: "Privacy: just me", uk: "Приватність: тільки я",
            ru: "Приватность: только я", es: "Privacidad: solo yo")
    }

    private var privacyFriendsTitle: String {
        TL(
            pl: "Prywatność: znajomi", en: "Privacy: friends", uk: "Приватність: друзі", ru: "Приватность: друзья",
            es: "Privacidad: amigos")
    }

    private var privacyLinkTitle: String {
        TL(
            pl: "Prywatność: osoby z linkiem", en: "Privacy: anyone with the link", uk: "Приватність: за посиланням",
            ru: "Приватность: по ссылке", es: "Privacidad: con enlace")
    }

    private var integrationsTitle: String {
        TL(pl: "Integracje", en: "Integrations", uk: "Інтеграції", ru: "Интеграции", es: "Integraciones")
    }

    private var connectionsHint: String {
        TL(
            pl: "Treningi podnoszą dzienną normę kalorii.",
            en: "Workouts raise your daily calorie goal.",
            uk: "Тренування збільшують денну норму калорій.",
            ru: "Тренировки увеличивают дневную норму калорий.",
            es: "Los entrenos suben tu objetivo diario de calorías.")
    }

    private var activitySettingsTitle: String {
        TL(
            pl: "Aktywności i kalorie", en: "Activity and calories", uk: "Активності та калорії",
            ru: "Активности и калории", es: "Actividad y calorías")
    }

    private var activitySettingsSubtitle: String {
        TL(
            pl: "Czy doliczać treningi do dziennej normy",
            en: "Whether workouts add to your daily goal",
            uk: "Чи додавати тренування до денної норми",
            ru: "Добавлять ли тренировки к дневной норме",
            es: "Si los entrenos suman a tu objetivo diario")
    }

    private var importWeightHealthTitle: String {
        TL(
            pl: "Importuj wagę z Apple Health", en: "Import weight from Apple Health",
            uk: "Імпортувати вагу з Apple Health", ru: "Импортировать вес из Apple Health",
            es: "Importar peso de Apple Health")
    }

    private var importingHealthTitle: String {
        TL(
            pl: "Import z Apple Health…", en: "Importing from Apple Health…", uk: "Імпорт з Apple Health…",
            ru: "Импорт из Apple Health…", es: "Importando desde Apple Health…")
    }

    private var appleHealthHint: String {
        TL(
            pl: "Pobiera wagę z Apple Health. O zgodę zapytamy, gdy stukniesz przycisk.",
            en: "Gets your weight from Apple Health. We'll ask for permission when you tap the button.",
            uk: "Бере вагу з Apple Health. Дозвіл попросимо, коли натиснеш кнопку.",
            ru: "Берёт вес из Apple Health. Разрешение спросим, когда нажмёшь кнопку.",
            es: "Toma tu peso de Apple Health. Te pediremos permiso al tocar el botón."
        )
    }

    private var yourDataTitle: String {
        TL(pl: "Twoje dane", en: "Your data", uk: "Твої дані", ru: "Твои данные", es: "Tus datos")
    }

    private var preparingTitle: String {
        TL(pl: "Przygotowywanie…", en: "Preparing…", uk: "Підготовка…", ru: "Подготовка…", es: "Preparando…")
    }

    private var jsonExportTitle: String {
        TL(
            pl: "Pobierz dane (JSON)", en: "Download data (JSON)", uk: "Завантажити дані (JSON)",
            ru: "Скачать данные (JSON)", es: "Descargar datos (JSON)")
    }

    private var csvExportTitle: String {
        TL(
            pl: "Pobierz dane (CSV, Excel)", en: "Download data (CSV, Excel)", uk: "Завантажити дані (CSV, Excel)",
            ru: "Скачать данные (CSV, Excel)",
            es: "Descargar datos (CSV, Excel)")
    }

    private var searchHistoryTitle: String {
        TL(
            pl: "Szukaj w historii", en: "Search history", uk: "Пошук в історії", ru: "Поиск в истории",
            es: "Buscar en el historial")
    }

    private var fullBundleTitle: String {
        TL(
            pl: "Wszystkie dane (ZIP)", en: "All data (ZIP)", uk: "Усі дані (ZIP)", ru: "Все данные (ZIP)",
            es: "Todos los datos (ZIP)")
    }

    private var bundlingTitle: String {
        TL(
            pl: "Pakuję dane…", en: "Packing your data…", uk: "Збираю дані…", ru: "Собираю данные…",
            es: "Preparando tus datos…")
    }

    private var cleanPhotosTitle: String {
        TL(
            pl: "Usuń nieużywane zdjęcia", en: "Delete unused photos", uk: "Видалити непотрібні фото",
            ru: "Удалить ненужные фото", es: "Borrar fotos sin usar")
    }

    private var cleanPhotosWithSizeFormat: String {
        TL(
            pl: "Usuń nieużywane zdjęcia (%@)", en: "Delete unused photos (%@)", uk: "Видалити непотрібні фото (%@)",
            ru: "Удалить ненужные фото (%@)", es: "Borrar fotos sin usar (%@)")
    }

    private var removedPhotosFormat: String {
        TL(
            pl: "Usunięte zdjęcia: %lld", en: "Photos deleted: %lld", uk: "Видалено фото: %lld",
            ru: "Удалено фото: %lld",
            es: "Fotos borradas: %lld")
    }

    private var legalHelpTitle: String {
        TL(
            pl: "Prawo i pomoc", en: "Legal and help", uk: "Документи й допомога", ru: "Документы и помощь",
            es: "Legal y ayuda")
    }

    private var helpFAQTitle: String {
        TL(pl: "Pomoc / FAQ", en: "Help / FAQ", uk: "Допомога / FAQ", ru: "Помощь / FAQ", es: "Ayuda / FAQ")
    }

    private var legalPrivacyTitle: String {
        TL(
            pl: "Prawo i prywatność", en: "Legal and privacy", uk: "Документи й приватність",
            ru: "Документы и приватность",
            es: "Legal y privacidad")
    }

    private var accountTitle: String {
        TL(pl: "Konto", en: "Account", uk: "Акаунт", ru: "Аккаунт", es: "Cuenta")
    }

    private var signOutTitle: String {
        TL(pl: "Wyloguj", en: "Sign out", uk: "Вийти", ru: "Выйти", es: "Cerrar sesión")
    }

    private var deleteAccountTitle: String {
        TL(pl: "Usuń konto", en: "Delete account", uk: "Видалити акаунт", ru: "Удалить аккаунт", es: "Eliminar cuenta")
    }

    private var deletingAccountTitle: String {
        TL(
            pl: "Usuwanie konta…",
            en: "Deleting account…",
            uk: "Видалення акаунта…",
            ru: "Удаляем аккаунт…",
            es: "Eliminando cuenta…"
        )
    }

    private var accountActionFailedTitle: String {
        TL(
            pl: "Coś się nie udało",
            en: "Something didn't work",
            uk: "Щось не вийшло",
            ru: "Что-то не получилось",
            es: "Algo no ha funcionado"
        )
    }

    private var deleteAccountFailedMessage: String {
        TL(
            pl: "Konto nie zostało usunięte. Sprawdź internet i spróbuj ponownie.",
            en: "Your account wasn't deleted. Check your connection and try again.",
            uk: "Акаунт не видалено. Перевір інтернет і спробуй ще раз.",
            ru: "Аккаунт не удалён. Проверь интернет и попробуй ещё раз.",
            es: "La cuenta no se ha eliminado. Revisa internet e inténtalo de nuevo."
        )
    }

    private var restartOnboardingFailedMessage: String {
        TL(
            pl: "Nie udało się zacząć konfiguracji. Spróbuj jeszcze raz.",
            en: "Couldn't start the setup. Try again.",
            uk: "Не вдалося почати налаштування. Спробуй ще раз.",
            ru: "Не удалось начать настройку. Попробуй ещё раз.",
            es: "No se pudo empezar la configuración. Inténtalo de nuevo."
        )
    }

    private var madeInPolandTitle: String {
        TL(
            pl: "Zrobione z miłością w Polsce", en: "Made with love in Poland", uk: "Зроблено з любов'ю в Польщі",
            ru: "Сделано с любовью в Польше", es: "Hecho con cariño en Polonia")
    }

    private var cancelTitle: String {
        TL(pl: "Anuluj", en: "Cancel", uk: "Скасувати", ru: "Отмена", es: "Cancelar")
    }

    private var okTitle: String {
        TL(pl: "OK", en: "OK", uk: "OK", ru: "OK", es: "OK")
    }

    private var deleteTitle: String {
        TL(pl: "Usuń", en: "Delete", uk: "Видалити", ru: "Удалить", es: "Eliminar")
    }

    private var freePlanRowSubtitle: String {
        TL(pl: "Plan darmowy", en: "Free plan", uk: "Безкоштовний план", ru: "Бесплатный план", es: "Plan gratuito")
    }

    private var repeatTitle: String {
        TL(pl: "Od nowa", en: "Start over", uk: "Почати", ru: "Начать", es: "Empezar")
    }

    private var deleteAccountQuestion: String {
        TL(
            pl: "Usunąć konto?", en: "Delete account?", uk: "Видалити акаунт?", ru: "Удалить аккаунт?",
            es: "¿Eliminar cuenta?")
    }

    private var deleteAccountMessage: String {
        TL(
            pl:
                "Usuniemy wszystkie Twoje dane z telefonu i z serwera. Tego nie da się cofnąć. Subskrypcję anuluj "
                + "osobno: Ustawienia → Subskrypcja.",
            en:
                "We'll delete all your data from this phone and our server. This can't be undone. Cancel any "
                + "subscription separately: Settings → Subscription.",
            uk:
                "Ми видалимо всі твої дані з телефона й сервера. Це не можна скасувати. Підписку скасуй окремо: "
                + "Налаштування → Підписка.",
            ru:
                "Мы удалим все твои данные с телефона и сервера. Это нельзя отменить. Подписку отмени отдельно: "
                + "Настройки → Подписка.",
            es:
                "Borraremos todos tus datos del teléfono y del servidor. No se puede deshacer. Cancela la "
                + "suscripción aparte: Ajustes → Suscripción."
        )
    }

    private var repeatOnboardingQuestion: String {
        TL(
            pl: "Przejść konfigurację od nowa?", en: "Redo the setup?", uk: "Пройти налаштування ще раз?",
            ru: "Пройти настройку заново?", es: "¿Repetir la configuración?")
    }

    private var repeatOnboardingMessage: String {
        TL(
            pl: "Twoje dane zostaną. Przejdziesz tylko ustawienia jeszcze raz.",
            en: "Your data stays. You'll just go through the setup again.",
            uk: "Дані залишаться. Просто пройдеш налаштування ще раз.",
            ru: "Данные останутся. Просто пройдёшь настройку ещё раз.",
            es: "Tus datos se quedan. Solo repetirás la configuración."
        )
    }

    private var exportFailedTitle: String {
        TL(
            pl: "Eksport się nie udał", en: "Export failed", uk: "Експорт не вдався", ru: "Экспорт не удался",
            es: "No se pudo exportar")
    }

    // MARK: - Helpers

    /// `sec(n, title, '', 24)` — numbered group header above a rows card.
    private func groupHeader(number: String, title: String) -> some View {
        MonoSectionHeader(number: number, title: title)
            .padding(.horizontal, 6)
            .padding(.top, 8)
            .padding(.bottom, 12)
    }

    private func actionRow(
        symbol: String,
        title: String,
        role: ButtonRole?,
        action: @escaping () -> Void,
        tint: Color? = nil,
        subtitle: String? = nil,
        showsChevron: Bool = true
    ) -> some View {
        let titleColor = role == .destructive ? Tokens.Mono.danger : Tokens.Palette.ink
        return Button(role: role, action: action) {
            if showsChevron {
                MonoRow(icon: symbol, title: title, sub: subtitle, titleColor: titleColor)
            } else {
                MonoRow(icon: symbol, title: title, sub: subtitle, titleColor: titleColor) {
                    EmptyView()
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func legalRow(symbol: String, title: String) -> some View {
        MonoRow(icon: symbol, title: title)
    }
}

struct ActivitySettingsView: View {
    @State private var includeActivityCalories: Bool = ActivityCaloriePolicyStore().currentValue
    @AppStorage(AppAccentPalette.storageKey) private var accentRaw = AppAccentPalette.rose.rawValue

    private var palette: AppAccentPalette {
        AppAccentPalette(rawValue: accentRaw) ?? .rose
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                toggleCard
                    .padding(.top, 16)
                explanationCard
                    .padding(.top, 10)
            }
            .padding(.horizontal, Tokens.Space.screenPadding)
            .padding(.bottom, 34)
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.background.ignoresSafeArea())
        .monoNavigationTitle(title)
        .onAppear {
            includeActivityCalories = ActivityCaloriePolicyStore().currentValue
        }
    }

    private var header: some View {
        MonoH1(text: title, sub: subtitle)
    }

    private var toggleCard: some View {
        MonoRow(
            title: toggleTitle,
            sub: includeActivityCalories ? enabledSubtitle : disabledSubtitle
        ) {
            Toggle(
                "",
                isOn: Binding(
                    get: { includeActivityCalories },
                    set: { newValue in
                        includeActivityCalories = newValue
                        ActivityCaloriePolicyStore().setCurrent(newValue)
                        Haptics.light()
                    }
                )
            )
            .labelsHidden()
            .toggleStyle(MonoToggleStyle())
            .fixedSize()
        }
        .monoRowsCard()
    }

    private var explanationCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Tokens.Mono.muted)
            VStack(alignment: .leading, spacing: 2) {
                Text(historyTitle)
                    .font(Tokens.Font.manrope(14, weight: 800))
                    .foregroundStyle(Tokens.Palette.ink)
                Text(historyDescription)
                    .font(Tokens.Font.manrope(12, weight: 600))
                    .foregroundStyle(Tokens.Mono.muted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .monoCard(padding: 16)
    }

    private var title: String {
        TL(
            pl: "Aktywności", en: "Activities", uk: "Активності", ru: "Активности", es: "Actividades")
    }

    private var subtitle: String {
        TL(
            pl: "Czy spalone kalorie mają podnosić dzienną normę?",
            en: "Should burned calories raise your daily goal?",
            uk: "Чи мають спалені калорії збільшувати денну норму?",
            ru: "Должны ли сожжённые калории увеличивать дневную норму?",
            es: "¿Las calorías quemadas deben subir tu objetivo diario?")
    }

    private var toggleTitle: String {
        TL(
            pl: "Doliczaj spalone kalorie",
            en: "Add burned calories",
            uk: "Додавати спалені калорії",
            ru: "Добавлять сожжённые калории",
            es: "Sumar las calorías quemadas")
    }

    private var enabledSubtitle: String {
        TL(
            pl: "Dzisiejsza norma rośnie o treningi i ruch z Apple Health.",
            en: "Today's goal goes up with workouts and movement from Apple Health.",
            uk: "Сьогоднішня норма зростає за рахунок тренувань і руху з Apple Health.",
            ru: "Сегодняшняя норма растёт за счёт тренировок и движения из Apple Health.",
            es: "El objetivo de hoy sube con tus entrenos y movimiento de Apple Health.")
    }

    private var disabledSubtitle: String {
        TL(
            pl: "Treningi zapiszą się w dzienniku, ale norma się nie zmieni.",
            en: "Workouts stay in your diary, but your goal won't change.",
            uk: "Тренування будуть у щоденнику, але норма не зміниться.",
            ru: "Тренировки будут в дневнике, но норма не изменится.",
            es: "Los entrenos quedan en el diario, pero el objetivo no cambia.")
    }

    private var historyTitle: String {
        TL(
            pl: "Działa od dziś",
            en: "Works from today",
            uk: "Діє від сьогодні",
            ru: "Действует с сегодняшнего дня",
            es: "Se aplica desde hoy")
    }

    private var historyDescription: String {
        TL(
            pl: "Wcześniejsze dni zostaną bez zmian.",
            en: "Earlier days stay as they were.",
            uk: "Попередні дні залишаться без змін.",
            ru: "Прошлые дни останутся без изменений.",
            es: "Los días anteriores se quedan igual.")
    }
}
// swiftlint:enable type_body_length file_length
