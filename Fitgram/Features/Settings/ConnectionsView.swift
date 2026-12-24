import SwiftUI

struct ConnectionsView: View {
    let user: User?
    let weightService: WeightService?
    let workoutService: WorkoutService?
    let onDismiss: () -> Void

    @State private var isImportingHealth = false
    @State private var statusText: String?
    @State private var healthWorkoutsEnabled = HealthWorkoutConnectionStore.isEnabled

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    MonoH1(text: heroTitle, sub: heroSubtitle)
                    providerRows
                        .padding(.top, 16)
                    if let statusText {
                        statusCard(statusText)
                            .padding(.top, 10)
                    }
                    dataCard
                        .padding(.top, 16)
                }
                .padding(.horizontal, Tokens.Space.screenPadding)
                .padding(.bottom, Tokens.Space.lg)
            }
            .scrollIndicators(.hidden)
            .background(Tokens.Palette.background.ignoresSafeArea())
            .monoNavigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MonoNavIcon(systemName: "xmark", accessibilityLabel: closeTitle, action: onDismiss)
                }
            }
        }
    }

    private var providerRows: some View {
        VStack(spacing: 0) {
            providerRow(.appleHealth)
        }
        .monoRowsCard()
    }

    private func providerRow(_ provider: Provider) -> some View {
        MonoRow(
            icon: provider.symbol,
            iconStyle: .track,
            title: provider.title,
            sub: healthWorkoutsEnabled ? provider.subtitle + "\n" + autoSyncHint : provider.subtitle
        ) {
            Button {
                Task { await importHealth() }
            } label: {
                HStack(spacing: 6) {
                    if isImportingHealth {
                        ProgressView()
                            .controlSize(.small)
                            .tint(Tokens.Mono.onHero)
                    }
                    Text(isImportingHealth ? importingLabel : connectHealthLabel)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.8)
                }
            }
            .buttonStyle(MonoButtonStyle(kind: .dark, height: 38, fullWidth: false))
            .frame(maxWidth: 150)
            .disabled(isImportingHealth || user == nil || (weightService == nil && workoutService == nil))
        }
    }

    /// What HealthKit data is read and why, in plain words.
    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            MonoLabel(text: dataTitle)
            dataRow("figure.run", workoutsData)
            dataRow("flame.fill", activityData)
            dataRow("heart.fill", heartData)
            dataRow("scalemass.fill", weightData)
            Text(privacyNote)
                .font(Tokens.Font.manrope(12, weight: 600))
                .foregroundStyle(Tokens.Mono.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .monoCard(padding: 16)
    }

    private func dataRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .frame(width: 22)
            Text(text)
                .font(Tokens.Font.manrope(14, weight: 700))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Tokens.Palette.ink)
    }

    private func statusCard(_ text: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: healthWorkoutsEnabled ? "checkmark" : "info.circle")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(healthWorkoutsEnabled ? Tokens.Palette.success : Tokens.Mono.muted)
            Text(text)
                .font(Tokens.Font.manrope(12, weight: 600))
                .foregroundStyle(Tokens.Mono.muted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .monoCard(padding: 16)
    }

    private func importHealth() async {
        guard let user, !isImportingHealth else { return }
        isImportingHealth = true
        defer { isImportingHealth = false }
        let health = HealthKitService()
        var weightResult: HealthImporter.ImportResult?
        if let weightService {
            weightResult = await HealthImporter(
                health: health,
                weightService: weightService
            ).runImport(for: user.remoteID)
        }
        let workoutResult: HealthWorkoutImporter.ImportResult?
        if let workoutService {
            workoutResult = await HealthWorkoutImporter(
                health: health,
                workoutService: workoutService
            ).importRecentDays(for: user.remoteID)
        } else {
            workoutResult = nil
        }
        if case .imported = workoutResult {
            HealthWorkoutConnectionStore.isEnabled = true
            HealthWorkoutConnectionStore.markAutoSynced()
            NotificationCenter.default.post(name: Notification.Name("FitgramHealthWorkoutsConnected"), object: nil)
        } else if case .noNewSamples = workoutResult {
            HealthWorkoutConnectionStore.isEnabled = true
            HealthWorkoutConnectionStore.markAutoSynced()
            NotificationCenter.default.post(name: Notification.Name("FitgramHealthWorkoutsConnected"), object: nil)
        } else if case .denied = workoutResult {
            HealthWorkoutConnectionStore.isEnabled = false
        }
        healthWorkoutsEnabled = HealthWorkoutConnectionStore.isEnabled
        statusText = Self.healthMessage(weight: weightResult, workouts: workoutResult)
        Haptics.light()
    }
}

extension ConnectionsView {
    fileprivate enum Provider: CaseIterable {
        case appleHealth

        var title: String {
            switch self {
            case .appleHealth: "Apple Health"
            }
        }

        var symbol: String {
            switch self {
            case .appleHealth: "heart"
            }
        }

        var subtitle: String {
            switch self {
            case .appleHealth:
                return TL(
                    pl: "Treningi, spalone kcal, dystans i waga pobierają się same z Apple Health.",
                    en: "Workouts, burned kcal, distance and weight come in automatically from Apple Health.",
                    uk: "Тренування, спалені ккал, відстань і вага самі підтягуються з Apple Health.",
                    ru: "Тренировки, сожжённые ккал, расстояние и вес сами подтягиваются из Apple Health.",
                    es: "Los entrenos, las kcal quemadas, la distancia y el peso llegan solos desde Apple Health.")
            }
        }
    }

    fileprivate var title: String { "Apple Health" }
    fileprivate var dataTitle: String {
        TL(
            pl: "Co czytamy z Apple Health", en: "What we read from Apple Health", uk: "Що ми читаємо з Apple Health",
            ru: "Что мы читаем из Apple Health", es: "Qué leemos de Apple Health")
    }
    fileprivate var workoutsData: String {
        TL(
            pl: "Treningi, dystans i piętra", en: "Workouts, distance and flights climbed",
            uk: "Тренування, відстань і поверхи", ru: "Тренировки, расстояние и этажи",
            es: "Entrenos, distancia y pisos subidos")
    }
    fileprivate var activityData: String {
        TL(
            pl: "Spalone kalorie i kroki", en: "Calories burned and steps", uk: "Спалені калорії й кроки",
            ru: "Сожжённые калории и шаги", es: "Calorías quemadas y pasos")
    }
    fileprivate var heartData: String {
        TL(
            pl: "Tętno podczas treningu", en: "Heart rate during workouts", uk: "Пульс під час тренування",
            ru: "Пульс во время тренировки", es: "Frecuencia cardíaca durante los entrenos")
    }
    fileprivate var weightData: String {
        TL(pl: "Waga", en: "Weight", uk: "Вага", ru: "Вес", es: "Peso")
    }
    fileprivate var privacyNote: String {
        TL(
            pl: "Fitgram tylko odczytuje dane i nic nie zapisuje w Apple Health. Zgodę zmienisz w aplikacji Zdrowie.",
            en: "Fitgram only reads data and writes nothing to Apple Health. You can change access in the Health app.",
            uk:
                "Fitgram лише читає дані й нічого не записує в Apple Health. Доступ можна змінити в застосунку «Здоров'я».",
            ru:
                "Fitgram только читает данные и ничего не записывает в Apple Health. Доступ можно изменить в приложении «Здоровье».",
            es:
                "Fitgram solo lee los datos y no escribe nada en Apple Health. Puedes cambiar el acceso en la app Salud."
        )
    }
    fileprivate var closeTitle: String { TL(pl: "Zamknij", en: "Close", uk: "Закрити", ru: "Закрыть", es: "Cerrar") }
    fileprivate var heroTitle: String {
        TL(
            pl: "Połącz z Apple Health", en: "Connect Apple Health", uk: "Підключити Apple Health",
            ru: "Подключить Apple Health", es: "Conectar Apple Health")
    }
    fileprivate var heroSubtitle: String {
        TL(
            pl: "Treningi pojawią się na ekranie Dziś i podniosą dzienną normę kalorii.",
            en: "Workouts show up in Today and raise your daily calorie goal.",
            uk: "Тренування з'являться на екрані «Сьогодні» й збільшать денну норму калорій.",
            ru: "Тренировки появятся на экране «Сегодня» и увеличат дневную норму калорий.",
            es: "Los entrenos aparecerán en Hoy y subirán tu objetivo diario de calorías.")
    }
    fileprivate var connectHealthLabel: String {
        TL(pl: "Połącz", en: "Connect", uk: "Підключити", ru: "Подключить", es: "Conectar")
    }
    fileprivate var importingLabel: String {
        TL(pl: "Import…", en: "Importing…", uk: "Імпорт…", ru: "Импорт…", es: "Importando…")
    }
    fileprivate var autoSyncHint: String {
        TL(
            pl: "Nowe treningi same pojawią się na ekranie Dziś.",
            en: "New workouts will show up in Today automatically.",
            uk: "Нові тренування самі з'являться на екрані «Сьогодні».",
            ru: "Новые тренировки сами появятся на экране «Сегодня».",
            es: "Los nuevos entrenos aparecerán solos en Hoy.")
    }

    private static func healthMessage(
        weight: HealthImporter.ImportResult?,
        workouts: HealthWorkoutImporter.ImportResult?
    ) -> String {
        if case .unavailable = weight { return unavailableMessage }
        if case .unavailable = workouts { return unavailableMessage }
        if case .denied = weight { return deniedMessage }
        if case .denied = workouts { return deniedMessage }
        if case .failed(let reason) = weight { return reason }
        if case .failed(let reason) = workouts { return reason }

        let weightCount: Int = {
            guard case .imported(let count) = weight else { return 0 }
            return count
        }()
        let workoutCount: Int = {
            guard case .imported(let count) = workouts else { return 0 }
            return count
        }()
        if weightCount + workoutCount == 0 {
            return TL(
                pl: "Połączono. Brak nowych wpisów.",
                en: "Connected. No new entries.",
                uk: "Підключено. Нових записів немає.",
                ru: "Подключено. Новых записей нет.",
                es: "Conectado. No hay entradas nuevas.")
        }
        return String.localizedStringWithFormat(importedMessageFormat, workoutCount, weightCount)
    }

    private static var unavailableMessage: String {
        TL(
            pl: "Na tym urządzeniu nie ma Apple Health.",
            en: "Apple Health isn't available on this device.",
            uk: "На цьому пристрої немає Apple Health.",
            ru: "На этом устройстве нет Apple Health.",
            es: "Apple Health no está disponible en este dispositivo.")
    }

    private static var deniedMessage: String {
        TL(
            pl: "Brak dostępu do Apple Health.",
            en: "No access to Apple Health.",
            uk: "Немає доступу до Apple Health.",
            ru: "Нет доступа к Apple Health.",
            es: "Sin acceso a Apple Health.")
    }

    private static var importedMessageFormat: String {
        TL(
            pl: "Zaimportowane treningi: %lld, pomiary wagi: %lld.",
            en: "Imported workouts: %lld, weight entries: %lld.",
            uk: "Імпортовано тренувань: %lld, записів ваги: %lld.",
            ru: "Импортировано тренировок: %lld, записей веса: %lld.",
            es: "Entrenos importados: %lld, registros de peso: %lld.")
    }
}
