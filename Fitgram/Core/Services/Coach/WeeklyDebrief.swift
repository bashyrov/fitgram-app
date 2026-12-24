import Foundation

/// Weekly snapshot Ola hands back when the user opens the "How you're doing"
/// sheet from Today. Combines the same `CoachInsight` engine output with
/// derived stats so the view doesn't have to do arithmetic.
enum WeeklyDebriefStatKind: String, Sendable, Codable {
    case avgCalories
    case proteinDaysHit
    case calorieDaysOnTarget
    case daysLogged
    case currentStreak
    case avgWater
    case workoutMinutes
}

struct WeeklyDebrief: Equatable, Sendable, Codable {
    struct Stat: Equatable, Sendable, Identifiable, Codable {
        var id: WeeklyDebriefStatKind { kind }
        let kind: WeeklyDebriefStatKind
        let value: String
        let caption: String
    }

    struct Section: Equatable, Sendable, Identifiable, Codable {
        let id: String
        let title: String
        let body: String
        let symbol: String
    }

    let generatedAt: Date
    let rangeStart: Date
    let rangeEnd: Date
    let headline: String
    let stats: [Stat]
    let sections: [Section]
    let nextWeekRules: [String]
    let insights: [CoachInsight]
}

extension WeeklyDebrief {
    static func from(
        context: CoachContext,
        generator: any CoachInsightGenerator,
        now: Date
    ) async -> WeeklyDebrief {
        let aiResult = await generator.generateWeekly(for: context)
        return from(context: context, aiResult: aiResult, now: now)
    }

    static func from(context: CoachContext, aiResult: WeeklyDebriefAIResult, now: Date) -> WeeklyDebrief {
        WeeklyDebrief(
            generatedAt: now,
            rangeStart: context.week.startAt,
            rangeEnd: context.week.endAt,
            headline: aiResult.headline ?? headline(for: context),
            stats: stats(for: context),
            sections: aiResult.sections.isEmpty ? sections(for: context) : aiResult.sections,
            nextWeekRules: aiResult.nextWeekRules.isEmpty
                ? nextWeekRules(for: context) : Array(aiResult.nextWeekRules.prefix(3)),
            insights: aiResult.insights
        )
    }

    /// A stored debrief with the week range and stat tiles recomputed, so
    /// the numbers stay live while Ola's text is reused.
    func refreshingStats(from context: CoachContext) -> WeeklyDebrief {
        WeeklyDebrief(
            generatedAt: generatedAt,
            rangeStart: context.week.startAt,
            rangeEnd: context.week.endAt,
            headline: headline,
            stats: Self.stats(for: context),
            sections: sections,
            nextWeekRules: nextWeekRules,
            insights: insights
        )
    }

    private static func headline(for context: CoachContext) -> String {
        switch context.week.daysWithinCalorieGoal {
        case 6...:
            return TL(
                pl: "Świetny tydzień",
                en: "Amazing week",
                uk: "Чудовий тиждень",
                ru: "Отличная неделя",
                es: "Semana genial"
            )
        case 4...5:
            return TL(
                pl: "Dobry tydzień",
                en: "Solid week",
                uk: "Гарний тиждень",
                ru: "Хорошая неделя",
                es: "Buena semana"
            )
        case 2...3:
            return TL(
                pl: "Tydzień w kratkę",
                en: "A bit of a mixed week",
                uk: "Тиждень вийшов різним",
                ru: "Неделя вышла разной",
                es: "Semana irregular"
            )
        default:
            return TL(
                pl: "Łapiemy rytm",
                en: "Let's find a rhythm",
                uk: "Входимо в ритм",
                ru: "Входим в ритм",
                es: "Vamos cogiendo el ritmo"
            )
        }
    }

    private static var proteinDaysCaption: String {
        TL(
            pl: "z 7 dni z normą białka",
            en: "of 7 days hitting protein",
            uk: "із 7 днів із нормою білка",
            ru: "из 7 дней с нормой белка",
            es: "de 7 días con la proteína cumplida"
        )
    }

    private static var calorieDaysCaption: String {
        TL(
            pl: "z 7 dni w normie kalorii",
            en: "of 7 days on calorie goal",
            uk: "із 7 днів у нормі калорій",
            ru: "из 7 дней в норме калорий",
            es: "de 7 días con las calorías en su punto"
        )
    }

    private static func stats(for context: CoachContext) -> [Stat] {
        let calorieAvg = average(context.week.dailyCalorieAverages)
        let waterAvg = average(context.week.dailyWaterMl.map(Double.init))
        let workoutMinutes = context.week.workoutMinutes.reduce(0, +)
        return [
            Stat(
                kind: .avgCalories,
                value: "\(Int(calorieAvg)) kcal",
                caption: TL(
                    pl: "średnio na dzień", en: "a day on average", uk: "у середньому на день", ru: "в среднем в день",
                    es: "al día de media")
            ),
            Stat(
                kind: .calorieDaysOnTarget,
                value: "\(context.week.daysWithinCalorieGoal)",
                caption: calorieDaysCaption
            ),
            Stat(
                kind: .proteinDaysHit,
                value: "\(context.week.daysHittingProteinGoal)",
                caption: proteinDaysCaption
            ),
            Stat(
                kind: .daysLogged,
                value: "\(context.week.daysWithAnyEntry)",
                caption: TL(
                    pl: "dni z wpisami", en: "days with entries", uk: "днів із записами", ru: "дней с записями",
                    es: "días con registros")
            ),
            Stat(
                kind: .currentStreak,
                value: "\(context.streak.current)",
                caption: TL(
                    pl: "dzień z rzędu", en: "day streak", uk: "день поспіль", ru: "день подряд", es: "día seguido")
            ),
            Stat(
                kind: .avgWater,
                value: "\(Int(waterAvg)) ml",
                caption: TL(
                    pl: "wody średnio", en: "water on average", uk: "води в середньому", ru: "воды в среднем",
                    es: "de agua de media")
            ),
            Stat(
                kind: .workoutMinutes,
                value: "\(workoutMinutes) min",
                caption: TL(
                    pl: "treningów w tym tygodniu", en: "of training this week", uk: "тренувань цього тижня",
                    ru: "тренировок на этой неделе", es: "de entrenamiento esta semana")
            ),
        ]
    }

    private static func sections(for context: CoachContext) -> [Section] {
        [
            weightSection(context),
            calorieSection(context),
            proteinSection(context),
            waterSection(context),
            trainingSection(context),
            patternSection(context),
        ].compactMap { $0 }
    }

    private static func weightSection(_ context: CoachContext) -> Section? {
        guard let delta = context.weight.deltaKg30Days else { return nil }
        let body: String
        if delta < -0.2 {
            body = String.localizedStringWithFormat(
                TL(
                    pl:
                        "W 30 dni waga spadła o %@. Jeśli masz energię, to dobre tempo.",
                    en:
                        "You're down %@ in 30 days. If your energy is good, so is the pace.",
                    uk:
                        "Мінус %@ за 30 днів. Якщо сил вистачає, темп хороший.",
                    ru: "Минус %@ за 30 дней. Если сил хватает, темп хороший.",
                    es: "Has bajado %@ en 30 días. Si tienes energía, el ritmo es bueno."
                ),
                formatKg(abs(delta))
            )
        } else if delta > 0.2 {
            body = String.localizedStringWithFormat(
                TL(
                    pl:
                        "W 30 dni waga wzrosła o %@. Jeśli budujesz masę, to w porządku. Jeśli chudniesz, sprawdź "
                        + "kalorie i weekendy.",
                    en:
                        "You're up %@ in 30 days. Fine if you're bulking. If you're losing weight, check your "
                        + "calories and weekends.",
                    uk:
                        "Плюс %@ за 30 днів. Якщо набираєш масу — усе гаразд. Якщо худнеш, перевір калорії та "
                        + "вихідні.",
                    ru:
                        "Плюс %@ за 30 дней. Если набираешь массу — всё в порядке. Если худеешь, проверь калории и "
                        + "выходные.",
                    es:
                        "Has subido %@ en 30 días. Si buscas ganar masa, bien. Si quieres bajar, revisa las calorías "
                        + "y los fines de semana."
                ),
                formatKg(delta)
            )
        } else {
            body = TL(
                pl: "Waga stoi w miejscu, czyli jesz mniej więcej tyle, ile spalasz.",
                en: "Your weight is steady, so you're eating about as much as you burn.",
                uk: "Вага стоїть на місці — тобто ти їси приблизно стільки, скільки витрачаєш.",
                ru: "Вес стоит на месте — то есть ты ешь примерно столько, сколько тратишь.",
                es: "Tu peso se mantiene, así que comes más o menos lo que gastas."
            )
        }
        return Section(
            id: "weight",
            title: TL(
                pl: "Co mówi waga", en: "What your weight says", uk: "Що показує вага", ru: "Что показывает вес",
                es: "Qué dice tu peso"),
            body: body,
            symbol: "scalemass.fill"
        )
    }

    private static func calorieSection(_ context: CoachContext) -> Section {
        let avg = Int(average(context.week.dailyCalorieAverages).rounded())
        let body = String.localizedStringWithFormat(
            TL(
                pl:
                    "Średnio %lld kcal dziennie. %lld z 7 dni wyszło blisko celu.",
                en:
                    "You averaged %lld kcal a day. %lld of 7 days were close to your goal.",
                uk:
                    "У середньому %lld ккал на день. %lld із 7 днів — близько до норми.",
                ru:
                    "В среднем %lld ккал в день. %lld из 7 дней — близко к норме.",
                es:
                    "De media, %lld kcal al día. %lld de 7 días cerca de tu objetivo."
            ),
            avg,
            context.week.daysWithinCalorieGoal
        )
        return Section(
            id: "calories",
            title: TL(pl: "Kalorie", en: "Calories", uk: "Калорії", ru: "Калории", es: "Calorías"),
            body: body,
            symbol: "flame.fill"
        )
    }

    private static func proteinSection(_ context: CoachContext) -> Section {
        let avg = Int(average(context.week.dailyProteinAverages).rounded())
        let body: String
        if context.week.daysHittingProteinGoal >= 5 {
            body = String.localizedStringWithFormat(
                TL(
                    pl:
                        "Średnio %lld g białka, norma osiągnięta w %lld dni. To poszło Ci najlepiej.",
                    en: "%lld g of protein on average, goal hit on %lld days. This went best.",
                    uk: "У середньому %lld г білка, днів із нормою: %lld. Це вдалося найкраще.",
                    ru: "В среднем %lld г белка, дней с нормой: %lld. Это получилось лучше всего.",
                    es: "%lld g de proteína de media, objetivo cumplido %lld días. Es lo que mejor te ha ido."
                ),
                avg,
                context.week.daysHittingProteinGoal
            )
        } else {
            body = String.localizedStringWithFormat(
                TL(
                    pl: "Średnio %lld g białka. Zjedz 25-35 g już w pierwszym posiłku, a będzie lepiej.",
                    en: "%lld g of protein on average. Get 25-35 g into your first meal and it'll go up.",
                    uk: "У середньому %lld г білка. З'їдай 25-35 г уже зранку — і стане краще.",
                    ru: "В среднем %lld г белка. Съедай 25-35 г уже утром — и станет лучше.",
                    es: "%lld g de proteína de media. Toma 25-35 g ya en la primera comida y mejorará."
                ),
                avg
            )
        }
        return Section(
            id: "protein",
            title: TL(pl: "Białko", en: "Protein", uk: "Білок", ru: "Белок", es: "Proteína"),
            body: body,
            symbol: "bolt.heart.fill"
        )
    }

    private static func waterSection(_ context: CoachContext) -> Section {
        let avg = Int(average(context.week.dailyWaterMl.map(Double.init)).rounded())
        let body = String.localizedStringWithFormat(
            TL(
                pl:
                    "Średnio %lld ml wody. Jeśli wieczorem ciągnie Cię do przekąsek, pij więcej w ciągu dnia.",
                en: "%lld ml of water on average. If you snack in the evenings, drink more during the day.",
                uk: "У середньому %lld мл води. Якщо ввечері тягне перекусити, пий більше вдень.",
                ru:
                    "В среднем %lld мл воды. Если вечером тянет перекусить, пей больше днём.",
                es: "%lld ml de agua de media. Si por la noche te da por picar, bebe más durante el día."
            ),
            avg
        )
        return Section(
            id: "water",
            title: TL(pl: "Woda", en: "Water", uk: "Вода", ru: "Вода", es: "Agua"),
            body: body,
            symbol: "drop.fill"
        )
    }

    private static func trainingSection(_ context: CoachContext) -> Section {
        let minutes = context.week.workoutMinutes.reduce(0, +)
        let kcal = Int(context.week.workoutCalories.reduce(0, +).rounded())
        let body =
            minutes > 0
            ? String.localizedStringWithFormat(
                TL(
                    pl:
                        "Treningi: %lld minut i około %lld kcal. Nie musisz ich od razu „odjadać”.",
                    en:
                        "Workouts: %lld minutes and about %lld kcal. No need to eat them back.",
                    uk:
                        "Тренування: %lld хв і близько %lld ккал. Не обов'язково їх одразу «від'їдати».",
                    ru:
                        "Тренировки: %lld мин и около %lld ккал. Не обязательно сразу их «отъедать».",
                    es:
                        "Entrenamientos: %lld minutos y unas %lld kcal. No hace falta «recuperarlas» comiendo."
                ),
                minutes,
                kcal
            )
            : TL(
                pl:
                    "W tym tygodniu bez treningów. Już dwa krótkie spacery zrobią różnicę.",
                en: "No workouts this week. Even two short walks make a difference.",
                uk: "Цього тижня без тренувань. Навіть дві короткі прогулянки щось змінять.",
                ru:
                    "На этой неделе без тренировок. Даже две короткие прогулки уже помогут.",
                es:
                    "Esta semana sin entrenamientos. Con dos paseos cortos ya se nota."
            )
        return Section(
            id: "training",
            title: TL(pl: "Aktywność", en: "Activity", uk: "Активність", ru: "Активность", es: "Actividad"),
            body: body,
            symbol: "figure.run.circle.fill"
        )
    }

    private static func patternSection(_ context: CoachContext) -> Section {
        let foods = context.week.frequentFoods.prefix(3).joined(separator: ", ")
        let foodText =
            foods.isEmpty
            ? TL(
                pl: "Na razie nic się nie powtarza", en: "No repeats yet", uk: "Поки нічого не повторюється",
                ru: "Пока ничего не повторяется", es: "Aún no se repite nada")
            : foods
        let body = String.localizedStringWithFormat(
            TL(
                pl: "Najczęściej jesz: %@. To dobrze, łatwiej wtedy przewidzieć kalorie.",
                en: "You eat these most: %@. That's good, it makes calories easier to predict.",
                uk: "Найчастіше ти їси: %@. Це добре — легше передбачити калорії.",
                ru: "Чаще всего ты ешь: %@. Это хорошо — проще предсказать калории.",
                es: "Lo que más comes: %@. Está bien, así es más fácil calcular las calorías."
            ),
            foodText
        )
        return Section(
            id: "pattern",
            title: TL(
                pl: "Co się powtarza", en: "What repeats", uk: "Що повторюється", ru: "Что повторяется",
                es: "Lo que se repite"),
            body: body,
            symbol: "point.3.connected.trianglepath.dotted"
        )
    }

    private static func nextWeekRules(for context: CoachContext) -> [String] {
        var rules: [String] = []
        if context.week.daysHittingProteinGoal < 5 {
            rules.append(
                TL(
                    pl: "Zjedz 25-35 g białka już w pierwszym posiłku.",
                    en: "Get 25-35 g of protein into your first meal.",
                    uk: "З'їдай 25-35 г білка вже в перший прийом їжі.",
                    ru: "Съедай 25-35 г белка уже в первый приём пищи.",
                    es: "Toma 25-35 g de proteína ya en la primera comida."))
        } else {
            rules.append(
                TL(
                    pl: "Z białkiem jest dobrze, nic nie zmieniaj.",
                    en: "Protein is on point, keep doing what you're doing.",
                    uk: "З білком усе добре, нічого не змінюй.",
                    ru: "С белком всё хорошо, ничего не меняй.", es: "Con la proteína vas bien, no cambies nada."))
        }
        if context.week.daysWithinCalorieGoal < 4 {
            rules.append(
                TL(
                    pl: "Nie goń za idealnymi dniami, trzymaj się mniej więcej celu.",
                    en: "Don't chase perfect days, just stay near your goal.",
                    uk: "Не женися за ідеальними днями, просто тримайся близько до норми.",
                    ru: "Не гонись за идеальными днями, просто держись близко к норме.",
                    es: "No busques días perfectos, quédate cerca de tu objetivo."))
        } else {
            rules.append(
                TL(
                    pl: "Powtórz to, co było w dni bliskie celu.",
                    en: "Repeat what you ate on the days close to your goal.",
                    uk: "Повтори те, що було в дні, близькі до норми.",
                    ru: "Повтори то, что было в дни, близкие к норме.",
                    es: "Repite lo que comiste los días que estuviste cerca."))
        }
        if average(context.week.dailyWaterMl.map(Double.init)) < Double(context.goals.waterGoalMl) * 0.75 {
            rules.append(
                TL(
                    pl: "Wypij jedną szklankę wody więcej przed obiadem.",
                    en: "Drink one more glass of water before lunch.",
                    uk: "Випивай на одну склянку води більше до обіду.",
                    ru: "Выпивай на один стакан воды больше до обеда.",
                    es: "Bebe un vaso de agua más antes de comer."))
        } else if context.week.workoutMinutes.reduce(0, +) == 0 {
            rules.append(
                TL(
                    pl: "Zrób jeszcze dwa 20-minutowe spacery w tym tygodniu.",
                    en: "Fit in two more 20-minute walks this week.",
                    uk: "Вийди ще на дві 20-хвилинні прогулянки цього тижня.",
                    ru: "Сходи ещё на две 20-минутные прогулки на этой неделе.",
                    es: "Da dos paseos más de 20 minutos esta semana."))
        } else {
            rules.append(
                TL(
                    pl: "Ruszaj się lekko, ale regularnie.", en: "Move a little, but often.",
                    uk: "Рухайся потроху, але регулярно.", ru: "Двигайся понемногу, но регулярно.",
                    es: "Muévete poco, pero a menudo."))
        }
        return Array(rules.prefix(3))
    }

    private static func average(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.reduce(0, +) / Double(values.count)
    }

    private static func formatKg(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: LocalizationStore.currentLanguageCode())
        formatter.maximumFractionDigits = 1
        formatter.minimumFractionDigits = 0
        return (formatter.string(from: NSNumber(value: value)) ?? "0") + " kg"
    }
}
