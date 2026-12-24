import Foundation

enum DailyOlaPlanBuilder {
    static func build(context: CoachContext, now: Date = Date()) -> DailyOlaPlan {
        let moment = moment(for: context)
        let calorieGoal = max(0, context.goals.calorieGoalKcal)
        let proteinGoal = max(0, context.goals.proteinGoalGrams)
        let consumed = Int(context.today.caloriesKcal.rounded())
        let protein = Int(context.today.proteinGrams.rounded())
        let remainingCalories = max(0, calorieGoal - consumed)
        let remainingProtein = max(0, proteinGoal - protein)
        let yesterdayCalories = context.week.dailyCalorieAverages.dropLast().last ?? 0
        let yesterdayProtein = context.week.dailyProteinAverages.dropLast().last ?? 0
        let yesterdayWater = context.week.dailyWaterMl.dropLast().last ?? 0
        let todayWorkoutCalories = Int(todayWorkoutCalories(context, now: now).rounded())

        return DailyOlaPlan(
            dateKey: planDateKey(now),
            moment: moment,
            headline: headline(
                moment: moment,
                calorieGoal: calorieGoal,
                consumed: consumed,
                remainingCalories: remainingCalories
            ),
            body: body(
                moment: moment,
                calorieGoal: calorieGoal,
                remainingCalories: remainingCalories,
                remainingProtein: remainingProtein,
                todayWorkoutCalories: todayWorkoutCalories
            ),
            todayGoal: String.localizedStringWithFormat(
                TL(
                    pl: "Na dziś: %lld kcal i %lld g białka.",
                    en: "For today: %lld kcal and %lld g of protein.",
                    uk: "На сьогодні: %lld ккал і %lld г білка.",
                    ru: "На сегодня: %lld ккал и %lld г белка.",
                    es: "Para hoy: %lld kcal y %lld g de proteína."
                ),
                calorieGoal,
                proteinGoal
            ),
            firstMealSuggestion: firstMealSuggestion(for: context),
            risk: risk(
                context: context,
                yesterdayCalories: yesterdayCalories,
                yesterdayProtein: yesterdayProtein,
                yesterdayWater: yesterdayWater
            ),
            focuses: focuses(
                context: context,
                today: TodayNumbers(
                    consumed: consumed,
                    protein: protein,
                    remainingCalories: remainingCalories,
                    remainingProtein: remainingProtein,
                    workoutCalories: todayWorkoutCalories
                ),
                now: now
            ),
            generatedAt: now
        )
    }
}

// MARK: - Plan sections
extension DailyOlaPlanBuilder {
    private static func moment(for context: CoachContext) -> DailyOlaPlan.Moment {
        if context.goals.calorieGoalKcal > 0,
            context.today.caloriesKcal >= Double(context.goals.calorieGoalKcal) * 1.12
        {
            return .overshoot
        }
        switch context.hourOfDay {
        case 0..<12: return .morning
        case 12..<18: return .midday
        default: return .evening
        }
    }

    private static func headline(
        moment: DailyOlaPlan.Moment,
        calorieGoal: Int,
        consumed: Int,
        remainingCalories: Int
    ) -> String {
        switch moment {
        case .morning:
            return TL(
                pl: "Plan na dziś",
                en: "Your plan for today",
                uk: "План на сьогодні",
                ru: "План на сегодня",
                es: "Plan de hoy"
            )
        case .midday:
            return String.localizedStringWithFormat(
                TL(
                    pl: "Na razie %lld / %lld kcal",
                    en: "%lld / %lld kcal so far",
                    uk: "Поки %lld / %lld ккал",
                    ru: "Пока %lld / %lld ккал",
                    es: "%lld / %lld kcal por ahora"
                ),
                consumed,
                calorieGoal
            )
        case .evening:
            return String.localizedStringWithFormat(
                TL(
                    pl: "Na wieczór zostało %lld kcal",
                    en: "%lld kcal left for the evening",
                    uk: "На вечір залишилось %lld ккал",
                    ru: "На вечер осталось %lld ккал",
                    es: "Quedan %lld kcal para la noche"
                ),
                remainingCalories
            )
        case .overshoot:
            return TL(
                pl: "Spokojnie, nic się nie stało",
                en: "No stress, it's fine",
                uk: "Спокійно, нічого страшного",
                ru: "Спокойно, ничего страшного",
                es: "Tranquilidad, no pasa nada"
            )
        }
    }

    private static func body(
        moment: DailyOlaPlan.Moment,
        calorieGoal: Int,
        remainingCalories: Int,
        remainingProtein: Int,
        todayWorkoutCalories: Int
    ) -> String {
        if todayWorkoutCalories > 0 {
            return activityBody(workoutCalories: todayWorkoutCalories)
        }
        switch moment {
        case .morning:
            return String.localizedStringWithFormat(
                TL(
                    pl: "Na dziś masz około %lld kcal. Zacznij od białka, będzie łatwiej.",
                    en: "You have about %lld kcal today. Start with protein, it makes the day easier.",
                    uk: "На сьогодні в тебе близько %lld ккал. Почни з білка — буде легше.",
                    ru: "На сегодня у тебя около %lld ккал. Начни с белка — будет проще.",
                    es: "Hoy tienes unas %lld kcal. Empieza con proteína y será más fácil."
                ),
                calorieGoal
            )
        case .midday:
            if remainingProtein >= 30 {
                return String.localizedStringWithFormat(
                    TL(
                        pl:
                            "Brakuje jeszcze około %lld g białka. Skyr, kurczak, jajka albo tofu załatwią sprawę.",
                        en: "You're about %lld g short on protein. Skyr, chicken, eggs or tofu will sort that out.",
                        uk: "Бракує ще близько %lld г білка. Скір, курка, яйця або тофу швидко це виправлять.",
                        ru: "Не хватает ещё около %lld г белка. Скир, курица, яйца или тофу быстро это исправят.",
                        es:
                            "Te faltan unos %lld g de proteína. Con skyr, pollo, huevos o tofu lo arreglas."
                    ),
                    remainingProtein
                )
            }
            return TL(
                pl: "Dzień idzie dobrze. Zjedz teraz coś prostego i trzymaj się planu.",
                en: "The day's going well. Keep your next meal simple and stick to the plan.",
                uk: "День іде добре. З'їж щось просте й тримайся плану.",
                ru: "День идёт хорошо. Съешь что-нибудь простое и держись плана.",
                es: "El día va bien. Come algo sencillo y sigue con el plan."
            )
        case .evening:
            return String.localizedStringWithFormat(
                TL(
                    pl:
                        "Zostało około %lld kcal. Lekka kolacja wystarczy. Nie musisz jeść na siłę, jeśli nie masz "
                        + "ochoty.",
                    en: "You have about %lld kcal left. A light dinner is plenty. Don't force it if you're full.",
                    uk: "Залишилось близько %lld ккал. Легкої вечері досить. Якщо не голодно — не змушуй себе.",
                    ru: "Осталось около %lld ккал. Лёгкого ужина хватит. Если не хочется есть — не заставляй себя.",
                    es: "Quedan unas %lld kcal. Con una cena ligera basta. Si no tienes hambre, no te obligues."
                ),
                remainingCalories
            )
        case .overshoot:
            return TL(
                pl: "Nie głodź się jutro. Po jednym większym dniu wystarczy wrócić do normalnego jedzenia.",
                en: "Don't starve yourself tomorrow. After one bigger day, just go back to eating normally.",
                uk: "Не голодуй завтра. Після одного ситного дня досить просто повернутися до звичної норми.",
                ru: "Не голодай завтра. После одного сытного дня достаточно просто вернуться к обычной норме.",
                es: "No pases hambre mañana. Tras un día de más, basta con volver a comer como siempre."
            )
        }
    }

    /// Plan body on days with logged activity — the burn is context,
    /// not a reason to eat it back.
    private static func activityBody(workoutCalories: Int) -> String {
        String.localizedStringWithFormat(
            TL(
                pl:
                    "Widzę dzisiejszy ruch: około %lld kcal. Super! Teraz pilnuj białka, wody i kalorii.",
                en:
                    "I can see you've been moving: about %lld kcal. Nice! Now keep an eye on protein, water and "
                    + "calories.",
                uk:
                    "Бачу сьогоднішній рух: близько %lld ккал. Супер! Тепер стеж за білком, водою й калоріями.",
                ru:
                    "Вижу сегодняшнее движение: около %lld ккал. Супер! Теперь следи за белком, водой и калориями.",
                es:
                    "Veo que hoy te has movido: unas %lld kcal. ¡Genial! Ahora atención a la proteína, el agua y las "
                    + "calorías."
            ),
            workoutCalories
        )
    }

    private static func firstMealSuggestion(for context: CoachContext) -> String {
        switch GoalKind(rawValue: context.goals.goalKindRaw) ?? .maintain {
        case .lose:
            return TL(
                pl: "Na start: 30 g białka i warzywa albo owoce.",
                en: "To start: 30 g of protein plus veg or fruit.",
                uk: "На початок: 30 г білка й овочі або фрукти.",
                ru: "Для начала: 30 г белка и овощи или фрукты.",
                es: "Para empezar: 30 g de proteína y verdura o fruta."
            )
        case .gain:
            return TL(
                pl: "Na start: białko i porządna porcja węglowodanów.",
                en: "To start: protein and a good portion of carbs.",
                uk: "На початок: білок і добра порція вуглеводів.",
                ru: "Для начала: белок и хорошая порция углеводов.",
                es: "Para empezar: proteína y una buena ración de carbohidratos."
            )
        case .maintain:
            return TL(
                pl: "Na start: normalny, zbilansowany posiłek z białkiem.",
                en: "To start: a balanced meal with some protein.",
                uk: "На початок: збалансована страва з білком.",
                ru: "Для начала: сбалансированное блюдо с белком.",
                es: "Para empezar: un plato equilibrado con proteína."
            )
        case .healthCondition:
            return TL(
                pl: "Na start: trochę białka i błonnika, bez przesady.",
                en: "To start: some protein and fiber, nothing extreme.",
                uk: "На початок: трохи білка й клітковини, без крайнощів.",
                ru: "Для начала: немного белка и клетчатки, без крайностей.",
                es: "Para empezar: algo de proteína y fibra, sin pasarse."
            )
        case .justTracking:
            return TL(
                pl: "Na start: po prostu zapisz, co jesz.",
                en: "To start: just log what you eat.",
                uk: "На початок: просто запиши, що їси.",
                ru: "Для начала: просто запиши, что ешь.",
                es: "Para empezar: apunta lo que comas, sin más."
            )
        }
    }

    private static func risk(
        context: CoachContext,
        yesterdayCalories: Double,
        yesterdayProtein: Double,
        yesterdayWater: Int
    ) -> String? {
        if context.goals.proteinGoalGrams > 0,
            yesterdayProtein > 0,
            yesterdayProtein < Double(context.goals.proteinGoalGrams) * 0.65
        {
            return TL(
                pl: "Wczoraj było mało białka. Zjedz 30 g na start, a wieczorem będzie łatwiej.",
                en: "You were low on protein yesterday. Start with 30 g and the evening gets easier.",
                uk: "Учора було замало білка. З'їж 30 г зранку — і ввечері буде легше.",
                ru: "Вчера было мало белка. Съешь 30 г утром — и вечером будет легче.",
                es: "Ayer te faltó proteína. Empieza con 30 g y la noche será más fácil."
            )
        }
        if context.goals.calorieGoalKcal > 0,
            yesterdayCalories > Double(context.goals.calorieGoalKcal) * 1.2
        {
            return TL(
                pl: "Wczoraj było trochę ponad normę. Nic się nie stało, dziś jemy normalnie.",
                en: "You went a bit over yesterday. No big deal, today is a normal day.",
                uk: "Учора вийшло трохи більше норми. Нічого страшного, сьогодні їмо як завжди.",
                ru: "Вчера вышло чуть больше нормы. Ничего страшного, сегодня едим как обычно.",
                es: "Ayer te pasaste un poco. No pasa nada, hoy es un día normal."
            )
        }
        if context.goals.waterGoalMl > 0, yesterdayWater > 0,
            yesterdayWater < Int(Double(context.goals.waterGoalMl) * 0.6)
        {
            return TL(
                pl: "Wczoraj było mało wody. Wypij pierwszą szklankę jeszcze przed kawą albo śniadaniem.",
                en: "You didn't drink much water yesterday. Have a glass before coffee or breakfast.",
                uk: "Учора було мало води. Випий першу склянку ще до кави чи сніданку.",
                ru: "Вчера было мало воды. Выпей первый стакан ещё до кофе или завтрака.",
                es: "Ayer bebiste poca agua. Toma un vaso antes del café o el desayuno."
            )
        }
        if context.streak.atRiskToday {
            return TL(
                pl: "Zapisz dziś choć jeden posiłek, żeby nie stracić serii. Może być coś prostego.",
                en: "Log one meal today to keep your streak. Anything counts.",
                uk: "Запиши сьогодні хоча б одну страву, щоб не втратити серію. Підійде будь-що.",
                ru: "Запиши сегодня хотя бы одно блюдо, чтобы не потерять серию. Подойдёт что угодно.",
                es: "Registra una comida hoy para no perder la racha. Vale cualquier cosa."
            )
        }
        return nil
    }

    /// Today's rounded intake against goals, as shown in the focus tiles.
    private struct TodayNumbers {
        let consumed: Int
        let protein: Int
        let remainingCalories: Int
        let remainingProtein: Int
        let workoutCalories: Int
    }

    private static func focuses(
        context: CoachContext,
        today: TodayNumbers,
        now: Date
    ) -> [DailyOlaPlan.Focus] {
        var items: [DailyOlaPlan.Focus] = [
            .init(
                title: TL(pl: "Kalorie", en: "Calories", uk: "Калорії", ru: "Калории", es: "Calorías"),
                value: "\(today.consumed) / \(context.goals.calorieGoalKcal)",
                detail: String.localizedStringWithFormat(
                    TL(
                        pl: "zostało %lld kcal",
                        en: "%lld kcal left",
                        uk: "залишилось %lld ккал",
                        ru: "осталось %lld ккал",
                        es: "quedan %lld kcal"
                    ),
                    today.remainingCalories
                )
            ),
            .init(
                title: TL(pl: "Białko", en: "Protein", uk: "Білок", ru: "Белок", es: "Proteína"),
                value: "\(today.protein) / \(context.goals.proteinGoalGrams) g",
                detail: String.localizedStringWithFormat(
                    TL(
                        pl: "zostało %lld g", en: "%lld g left", uk: "залишилось %lld г", ru: "осталось %lld г",
                        es: "quedan %lld g"),
                    today.remainingProtein
                )
            ),
            .init(
                title: TL(pl: "Woda", en: "Water", uk: "Вода", ru: "Вода", es: "Agua"),
                value: "\(todayWaterMl(context, now: now)) / \(context.goals.waterGoalMl) ml",
                detail: TL(
                    pl: "Małe szklanki też się liczą",
                    en: "Small glasses count too",
                    uk: "Маленькі склянки теж рахуються",
                    ru: "Маленькие стаканы тоже считаются",
                    es: "Los vasos pequeños también cuentan"
                )
            ),
        ]
        if today.workoutCalories > 0 {
            items.append(
                .init(
                    title: TL(pl: "Ruch", en: "Activity", uk: "Активність", ru: "Активность", es: "Actividad"),
                    value: "+\(today.workoutCalories) kcal",
                    detail: TL(
                        pl: "Trening jest już uwzględniony w planie",
                        en: "Your workout is already in the plan",
                        uk: "Тренування вже враховано в плані",
                        ru: "Тренировка уже учтена в плане",
                        es: "El entrenamiento ya cuenta en el plan"
                    )
                )
            )
        }
        return items
    }
}

// MARK: - Day totals
extension DailyOlaPlanBuilder {
    private static func todayWaterMl(_ context: CoachContext, now: Date) -> Int {
        let dayOffset =
            Calendar.current.dateComponents(
                [.day],
                from: context.week.startAt,
                to: Calendar.current.startOfDay(for: now)
            ).day ?? 0
        guard context.week.dailyWaterMl.indices.contains(dayOffset) else { return 0 }
        return context.week.dailyWaterMl[dayOffset]
    }

    private static func todayWorkoutCalories(_ context: CoachContext, now: Date) -> Double {
        let dayOffset =
            Calendar.current.dateComponents(
                [.day],
                from: context.week.startAt,
                to: Calendar.current.startOfDay(for: now)
            ).day ?? 0
        guard context.week.workoutCalories.indices.contains(dayOffset) else { return 0 }
        return context.week.workoutCalories[dayOffset]
    }

    static func planDateKey(_ date: Date, calendar: Calendar = .current) -> String {
        var localCalendar = calendar
        localCalendar.timeZone = .current
        let hour = localCalendar.component(.hour, from: date)
        let planDate =
            hour < 5
            ? (localCalendar.date(byAdding: .day, value: -1, to: date) ?? date)
            : date
        return dateKey(planDate)
    }

    private static func dateKey(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
