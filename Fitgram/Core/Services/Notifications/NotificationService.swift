import Foundation
import OSLog
import UserNotifications

/// What every concrete notification backend has to deliver. Protocol-
/// fronted so tests can exercise the scheduling rules against a fake
/// centre without touching `UNUserNotificationCenter`.
@MainActor
protocol NotificationScheduling: Sendable {
    /// Requests provisional alert permission. Returns the granted flag.
    func requestAuthorization() async -> Bool

    /// Current authorisation status — used by the Profile screen to show
    /// "Włączone / Wyłączone" copy.
    func currentStatus() async -> UNAuthorizationStatus

    /// Wipes any pending Fitgram notifications and re-schedules them
    /// from the given snapshot. Idempotent.
    func reschedule(plan: NotificationPlan) async

    /// Fires a one-off local notification immediately. Used for
    /// achievement unlocks so the user sees something even if the app
    /// is backgrounded between the meal save and them returning.
    func notifyAchievement(title: String, body: String) async

    /// Removes every pending/delivered Fitgram notification, including
    /// one-off achievement and social alerts with generated identifiers.
    func clearAllFitgramNotifications() async
}

/// What to schedule. Computed by `NotificationPlanner.plan(...)`; the
/// service trusts the plan and just commits it to the system centre.
struct NotificationPlan: Equatable, Sendable {
    /// Local time of the morning nudge, e.g. 08:00. Skipped if the user
    /// has already logged a meal today.
    var morningGreeting: DateComponents?
    /// Streak-at-risk reminder — fires when the user's streak hasn't
    /// been refreshed today and the clock is getting close to midnight.
    var streakRisk: DateComponents?
    /// When true, the streak-risk copy points the user to freeze instead
    /// of asking for a fast meal log.
    var streakRiskSuggestsFreeze: Bool
    /// Generic evening wrap-up at 21:00, regardless of activity.
    var eveningSummary: DateComponents?
    /// Goal weight reminder — fires at the user-configured time (default
    /// 09:00) when the user has an active lose/gain goal, is Premium,
    /// and hasn't yet logged a weigh-in today.
    var goalWeight: DateComponents?
}

extension NotificationPlan {
    static let empty = NotificationPlan(
        morningGreeting: nil,
        streakRisk: nil,
        streakRiskSuggestsFreeze: false,
        eveningSummary: nil,
        goalWeight: nil
    )
}

/// Notification identifiers — kept stable so reschedules replace rather
/// than duplicate pending requests.
enum NotificationID {
    static let morning = "fitgram.morning"
    static let streakRisk = "fitgram.streak.risk"
    static let evening = "fitgram.evening"
    static let goalWeight = "fitgram.goal.weight"

    static var all: [String] {
        [morning, streakRisk, evening, goalWeight]
    }
}

/// Production implementation. Talks to `UNUserNotificationCenter`.
@MainActor
final class NotificationService: NotificationScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Logger.persistence.error("Notification auth request failed: \(String(describing: error))")
            return false
        }
    }

    func currentStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func reschedule(plan: NotificationPlan) async {
        center.removePendingNotificationRequests(withIdentifiers: NotificationID.all)
        let status = await currentStatus()
        guard status == .authorized || status == .provisional else {
            return
        }
        await schedule(id: NotificationID.morning, when: plan.morningGreeting, content: Self.morningContent())
        await schedule(
            id: NotificationID.streakRisk,
            when: plan.streakRisk,
            content: Self.streakRiskContent(suggestsFreeze: plan.streakRiskSuggestsFreeze)
        )
        await schedule(id: NotificationID.evening, when: plan.eveningSummary, content: Self.eveningContent())
        await schedule(
            id: NotificationID.goalWeight,
            when: plan.goalWeight,
            content: Self.goalWeightContent()
        )
    }

    func notifyAchievement(title: String, body: String) async {
        let status = await currentStatus()
        guard status == .authorized || status == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        // 1-second trigger so the system still routes the alert when the
        // app is backgrounded; if the user is in-foreground the
        // AchievementUnlockBanner is the visible feedback anyway.
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "fitgram.achievement.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(request)
        } catch {
            Logger.persistence.error(
                "Failed to schedule achievement notification: \(String(describing: error))"
            )
        }
    }

    func clearAllFitgramNotifications() async {
        center.removePendingNotificationRequests(withIdentifiers: NotificationID.all)
        center.removeDeliveredNotifications(withIdentifiers: NotificationID.all)
        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix("fitgram.") }
        let delivered = await center.deliveredNotifications()
            .map(\.request.identifier)
            .filter { $0.hasPrefix("fitgram.") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        center.removeDeliveredNotifications(withIdentifiers: delivered)
    }

    private func schedule(id: String, when components: DateComponents?, content: UNNotificationContent) async {
        guard let components else { return }
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await center.add(request)
        } catch {
            Logger.persistence.error("Failed to schedule \(id): \(String(describing: error))")
        }
    }

    private static func morningContent() -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = TL(
            pl: "Plan od Oli na dziś",
            en: "Ola's plan for today",
            uk: "План від Олі на сьогодні",
            ru: "План от Оли на сегодня",
            es: "El plan de Ola para hoy"
        )
        content.body = TL(
            pl: "Zacznij od białka, będzie łatwiej. Resztę planu znajdziesz w Fitgram.",
            en: "Start with protein, it makes the day easier. The rest of the plan is in Fitgram.",
            uk: "Почни з білка — буде легше. Решта плану у Fitgram.",
            ru: "Начни с белка — будет проще. Остальной план в Fitgram.",
            es: "Empieza con proteína y será más fácil. El resto del plan está en Fitgram."
        )
        content.sound = .default
        return content
    }

    private static func streakRiskContent(suggestsFreeze: Bool) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        if suggestsFreeze {
            content.title = TL(
                pl: "Jeszcze uratujesz serię",
                en: "You can still save your streak",
                uk: "Серію ще можна врятувати",
                ru: "Серию ещё можно спасти",
                es: "Aún puedes salvar tu racha"
            )
            content.body = TL(
                pl: "Dziś nic jeszcze nie ma. Zamroź serię jednym stuknięciem albo dodaj coś szybkiego.",
                en: "Nothing logged today. Freeze your streak with one tap or add something quick.",
                uk: "Сьогодні ще немає записів. Заморозь серію одним дотиком або додай щось швидке.",
                ru: "Сегодня ещё нет записей. Заморозь серию одним касанием или добавь что-то быстрое.",
                es: "Hoy no hay nada registrado. Congela la racha con un toque o añade algo rápido."
            )
        } else {
            content.title = TL(
                pl: "Nie zgub swojej serii",
                en: "Don't lose your streak",
                uk: "Не загуби свою серію",
                ru: "Не потеряй свою серию",
                es: "No pierdas tu racha"
            )
            content.body = TL(
                pl: "Dodaj cokolwiek z dzisiaj, wystarczy nawet przekąska.",
                en: "Add anything from today, even a snack counts.",
                uk: "Додай будь-що за сьогодні, вистачить навіть перекусу.",
                ru: "Добавь что угодно за сегодня, хватит даже перекуса.",
                es: "Añade cualquier cosa de hoy, vale hasta un snack."
            )
        }
        content.sound = .default
        return content
    }

    private static func eveningContent() -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = TL(
            pl: "Jak minął dzień?",
            en: "How was your day?",
            uk: "Як минув день?",
            ru: "Как прошёл день?",
            es: "¿Qué tal el día?"
        )
        content.body = TL(
            pl: "Zostały kalorie? Zjedz lekką kolację. Jeśli nie masz ochoty, też jest dobrze.",
            en: "Calories left? Have a light dinner. Not hungry? That's fine too.",
            uk: "Лишилися калорії? Легко повечеряй. Не хочеться — теж добре.",
            ru: "Остались калории? Поужинай чем-то лёгким. Не хочется — тоже хорошо.",
            es: "¿Te quedan calorías? Cena algo ligero. Si no tienes hambre, también está bien."
        )
        content.sound = .default
        return content
    }

    private static func goalWeightContent() -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = TL(
            pl: "Czas się zważyć",
            en: "Time to weigh in",
            uk: "Час зважитися",
            ru: "Пора взвеситься",
            es: "Hora de pesarte"
        )
        content.body = TL(
            pl: "Zapisz dzisiejszą wagę. Jeden wynik niewiele znaczy, ważne, jak zmienia się z czasem.",
            en: "Log today's weight. One number means little, it's the change over time that counts.",
            uk: "Запиши сьогоднішню вагу. Одна цифра мало що значить, важливо, як вона змінюється.",
            ru: "Запиши сегодняшний вес. Одна цифра мало что значит, важно, как он меняется.",
            es: "Registra tu peso de hoy. Un número dice poco, lo que cuenta es cómo cambia."
        )
        content.sound = .default
        return content
    }
}
