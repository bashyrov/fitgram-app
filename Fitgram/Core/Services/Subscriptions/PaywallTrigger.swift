import Foundation

/// Why the upgrade prompt is being shown. Drives the headline + body
/// copy on `UpgradeSheet` so the framing matches the feature the user
/// actually wanted, instead of a generic "upgrade now" pitch. Also
/// great for analytics — each kind has a stable rawValue.
enum PaywallTrigger: String, Equatable, Sendable {
    case photoScanQuota = "photo_scan_quota"
    case barcodeScanQuota = "barcode_scan_quota"
    case voiceEntryQuota = "voice_entry_quota"
    case mealAIRefreshQuota = "meal_ai_refresh_quota"
    case productNutritionQuota = "product_nutrition_quota"
    case olaChefQuota = "ola_chef_quota"
    case coachDebriefQuota = "coach_debrief_quota"
    case favoritesUnavailable = "favorites_unavailable"
    case customGoalsCap = "custom_goals_cap"
    case friendsCap = "friends_cap"
    case recipesCap = "recipes_cap"
    case exportCsv = "export_csv"
    case exportZip = "export_zip"
    case themePicker = "theme_picker"
    case goalTracking = "goal_tracking"
    case socialPosts = "social_posts"
    case firstMeals = "first_meals"
    case manual = "manual"
}

extension PaywallTrigger {
    /// Polish copy paired with the trigger. UI just consumes; localizing
    /// to EN/UK later means widening to a localized key, not touching
    /// every call site.
    struct Copy {
        let headline: String
        let body: String
        let badge: String?
    }

    var copy: Copy {
        switch self {
        case .photoScanQuota:
            return Self.weeklyAIPoolCopy(badge: L("Skanowanie AI"))
        case .barcodeScanQuota:
            return Copy(
                headline: L("Limit skanowania wykorzystany"),
                body: L("W bezpłatnej wersji masz bardzo dużo miejsca na testy, a Pro daje jeszcze większy zapas."),
                badge: L("Kody")
            )
        case .voiceEntryQuota:
            return Self.weeklyAIPoolCopy(badge: L("Voice"))
        case .mealAIRefreshQuota:
            return Self.weeklyAIPoolCopy(badge: L("AI refresh"))
        case .productNutritionQuota:
            return Self.weeklyAIPoolCopy(badge: L("Produkty"))
        case .olaChefQuota:
            return Copy(
                headline: L("Kuchnia Oli z dużym limitem w Pro"),
                body: L(
                    """
                    W bezpłatnej wersji Kuchnia Oli korzysta najpierw z lokalnej biblioteki dań, a AI tylko dopina szczegóły. \
                    Premium daje bardzo duże limity i więcej AI.
                    """
                ),
                badge: L("Kuchnia Oli")
            )
        case .coachDebriefQuota:
            return Copy(
                headline: L("Ola jest w Pro"),
                body: L(
                    "Free pokazuje podgląd. Pro odblokowuje porady Oli, fakty w kontekście i tygodniowe podsumowania."),
                badge: L("AI Coach")
            )
        case .favoritesUnavailable:
            return Copy(
                headline: L("Ulubione bez limitu"),
                body: L("Zapisuj regularne produkty i dodawaj je jednym tapnięciem bez limitów."),
                badge: L("Favorites")
            )
        case .customGoalsCap:
            return Copy(
                headline: L("Więcej celów = Premium"),
                body: L("W bezpłatnej wersji jeden aktywny cel. Premium pozwala mieć trzy jednocześnie."),
                badge: L("Goals")
            )
        case .friendsCap:
            return Copy(
                headline: L("Znajomi bez limitu"),
                body: L("Dodawaj znajomych i grupy bez sztucznych ograniczeń."),
                badge: L("Społeczność")
            )
        case .recipesCap:
            return Copy(
                headline: L("Limit 5 przepisów"),
                body: L(
                    "W bezpłatnej wersji zapiszesz 5 przepisów. Pro daje bardzo duże limity, całą bibliotekę i import z URL."
                ),
                badge: L("Recipes")
            )
        case .exportCsv, .exportZip:
            return Copy(
                headline: L("Eksport bez limitu"),
                body: L("JSON, CSV i pełny ZIP są dostępne dla każdego użytkownika."),
                badge: L("Eksport")
            )
        case .themePicker:
            return Copy(
                headline: L("Wybór motywu — Premium"),
                body: L("Tryb ciemny, jasny albo automatyczny. Premium pozwala ustawić sztywno."),
                badge: L("Motyw")
            )
        case .goalTracking:
            return Copy(
                headline: L("Śledzenie celu — Premium"),
                body: L("Daily weight, trend chart, and reminder. Premium unlocks full progress tracking."),
                badge: L("Goal")
            )
        case .socialPosts:
            return Copy(
                headline: TL(
                    pl: "Posty dla znajomych w Premium", en: "Posts for friends with Premium",
                    uk: "Пости для друзів у Premium", ru: "Посты для друзей в Premium",
                    es: "Publicaciones para amigos con Premium"),
                body: TL(
                    pl:
                        "Z Premium publikujesz do \(PostLimits.dailyMax) postów dziennie: tytuł, opis, zdjęcie i makro z dowolnego dnia. "
                        + "Przy Twoim imieniu pojawi się znaczek Premium.",
                    en:
                        "With Premium you can publish up to \(PostLimits.dailyMax) posts a day: "
                        + "title, description, photo and macros from any day. "
                        + "A Premium mark appears next to your name.",
                    uk:
                        "З Premium ти публікуєш до \(PostLimits.dailyMax) постів на день: заголовок, опис, фото й БЖВ за будь-який день. "
                        + "Біля імені з'явиться значок Premium.",
                    ru:
                        "С Premium ты публикуешь до \(PostLimits.dailyMax) постов в день: заголовок, описание, фото и БЖУ за любой день. "
                        + "Рядом с именем появится значок Premium.",
                    es:
                        "Con Premium publicas hasta \(PostLimits.dailyMax) veces al día: "
                        + "título, descripción, foto y macros de cualquier día. "
                        + "Junto a tu nombre aparecerá la marca Premium."
                ),
                badge: TL(pl: "Posty", en: "Posts", uk: "Пости", ru: "Посты", es: "Publicaciones")
            )
        case .firstMeals:
            return Copy(
                headline: TL(
                    pl: "Pierwsze posiłki już w dzienniku", en: "Your first meals are logged",
                    uk: "Перші страви вже в щоденнику", ru: "Первые блюда уже в дневнике",
                    es: "Ya tienes tus primeras comidas en el diario"),
                body: TL(
                    pl: "Wypróbuj Pro za darmo: dużo więcej skanów ze zdjęć i porady Oli do tego, co jesz.",
                    en: "Try Pro for free: many more photo scans, plus tips from Ola based on what you eat.",
                    uk: "Спробуй Pro безкоштовно: значно більше сканів за фото й поради Олі щодо твоєї їжі.",
                    ru: "Попробуй Pro бесплатно: намного больше сканов по фото и советы Оли по твоей еде.",
                    es: "Prueba Pro gratis: muchos más escaneos con foto y consejos de Ola según lo que comes."),
                badge: nil
            )
        case .manual:
            return Copy(
                headline: L("Wypróbuj Fitgram Premium"),
                body: TL(
                    pl: "Dużo większe limity AI, porady Oli i eksport danych.",
                    en: "Much higher AI limits, Ola's tips and data export.",
                    uk: "Значно більші ліміти ШІ, поради Олі та експорт даних.",
                    ru: "Намного больше лимиты ИИ, советы Оли и экспорт данных.",
                    es: "Límites de IA mucho mayores, consejos de Ola y exportación de datos."),
                badge: nil
            )
        }
    }

    /// Photo, voice, refresh and product lookups share one weekly free pool,
    /// so they share the copy too.
    private static func weeklyAIPoolCopy(badge: String) -> Copy {
        let cap = FreeTierLimits.aiActionsPerWeek ?? 0
        return Copy(
            headline: TL(
                pl: "Limit AI na ten tydzień się skończył",
                en: "You're out of AI requests this week",
                uk: "Ліміт ШІ на цей тиждень закінчився",
                ru: "Лимит ИИ на эту неделю закончился",
                es: "Se ha acabado el límite de IA de esta semana"
            ),
            body: String.localizedStringWithFormat(
                TL(
                    pl: "Za darmo masz %lld użyć AI na tydzień: zdjęcia, głos i poprawki. Kody kreskowe, baza "
                        + "produktów i wpisy ręczne są bez limitu. W Pro limity AI są dużo większe.",
                    en: "The free plan has %lld AI uses a week: photos, voice and fixes. Barcodes, the food database "
                        + "and manual entries are unlimited. Pro has much higher AI limits.",
                    uk: "Безкоштовно — %lld використань ШІ на тиждень: фото, голос і правки. Штрихкоди, база "
                        + "продуктів і записи вручну без ліміту. У Pro ліміти ШІ значно більші.",
                    ru: "Бесплатно — %lld использований ИИ в неделю: фото, голос и правки. Штрихкоды, база продуктов "
                        + "и записи вручную без лимита. В Pro лимиты ИИ намного больше.",
                    es: "Gratis tienes %lld usos de IA por semana: fotos, voz y correcciones. Los códigos de barras, "
                        + "la base de alimentos y las entradas manuales no tienen límite. Con Pro, los límites de IA "
                        + "son mucho mayores."
                ),
                cap
            ),
            badge: badge
        )
    }
}
