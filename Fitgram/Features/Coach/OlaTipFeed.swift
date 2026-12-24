import Foundation

/// Assembles the tip lists on Ola's screen from the coach insights,
/// today's plan and the stored recommendations. Pure — no view state.
struct OlaTipFeed {
    let coachInsights: [CoachInsight]
    let dailyPlan: DailyOlaPlan?

    func tips(for category: OlaAdviceCategory, in recs: Recommendations?) -> [RecommendationTip] {
        let keywords = category.keywords
        let allTips = todayTips(from: recs)
        guard !keywords.isEmpty else { return allTips }
        let matched = allTips.filter { tip in
            let haystack = "\(tip.title) \(tip.description)".lowercased()
            return keywords.contains { haystack.localizedCaseInsensitiveContains($0) }
        }
        return matched.isEmpty ? Array(allTips.prefix(2)) : matched
    }

    func todayTips(from recs: Recommendations?) -> [RecommendationTip] {
        var tips = insightTips
        if let dailyPlan {
            tips.append(
                RecommendationTip(
                    icon: "✨",
                    title: L("Plan na dziś"),
                    description: dailyPlan.body
                )
            )
            tips.append(
                RecommendationTip(
                    icon: "🍽️",
                    title: L("Pierwszy posiłek"),
                    description: dailyPlan.firstMealSuggestion
                )
            )
            if let risk = dailyPlan.risk {
                tips.append(RecommendationTip(icon: "⚠️", title: L("Ryzyko dnia"), description: risk))
            }
        }
        tips.append(contentsOf: recs?.tips ?? [])
        if tips.isEmpty {
            tips = Self.fallbackTips
        }
        return Array(tips.prefix(10))
    }

    var insightTips: [RecommendationTip] {
        coachInsights.map(Self.recommendationTip(from:))
    }

    private static func recommendationTip(from insight: CoachInsight) -> RecommendationTip {
        RecommendationTip(
            icon: icon(for: insight),
            title: insight.headline,
            description: insight.body
        )
    }

    private static func icon(for insight: CoachInsight) -> String {
        if insight.actionKind == .openWeightLog { return "⚖️" }
        if insight.actionKind == .openRecipes { return "🍽️" }
        if insight.actionKind == .openQuickDB { return "🥚" }
        switch insight.tone {
        case .celebration:
            return "✨"
        case .nudge:
            return "⚠️"
        case .suggestion:
            return "💡"
        case .encouragement:
            return "🌿"
        }
    }

    private static var fallbackTips: [RecommendationTip] {
        [
            RecommendationTip(
                icon: "🥚",
                title: TL(
                    pl: "Białko najpierw", en: "Protein first", uk: "Спочатку білок", ru: "Сначала белок",
                    es: "Proteína primero"),
                description: TL(
                    pl: "Zacznij od białka, wtedy łatwiej zmieścić się w kaloriach do wieczora.",
                    en: "Start with protein and it's easier to stay on track until evening.",
                    uk: "Почни з білка — тоді легше вкластися в калорії до вечора.",
                    ru: "Начни с белка — тогда проще уложиться в калории до вечера.",
                    es: "Empieza con proteína y te será más fácil llegar bien a la noche.")
            ),
            RecommendationTip(
                icon: "💧",
                title: TL(
                    pl: "Pij wodę wcześniej", en: "Drink water earlier", uk: "Пий воду раніше", ru: "Пей воду пораньше",
                    es: "Bebe agua antes"),
                description: TL(
                    pl: "Szklanka wody przed obiadem często pomaga nie podjadać wieczorem.",
                    en: "A glass of water before lunch often means less snacking at night.",
                    uk: "Склянка води до обіду часто допомагає не перекушувати ввечері.",
                    ru: "Стакан воды до обеда часто помогает не перекусывать вечером.",
                    es: "Un vaso de agua antes de comer suele ayudarte a picar menos por la noche.")
            ),
            RecommendationTip(
                icon: "🍽️",
                title: TL(
                    pl: "Prosty posiłek", en: "Keep it simple", uk: "Проста страва", ru: "Простое блюдо",
                    es: "Un plato sencillo"),
                description: TL(
                    pl: "Białko, warzywa i trochę węglowodanów. Tyle wystarczy na dobry posiłek.",
                    en: "Protein, veg and some carbs. That's all a good meal needs.",
                    uk: "Білок, овочі й трохи вуглеводів. Для хорошої страви цього досить.",
                    ru: "Белок, овощи и немного углеводов. Для хорошей еды этого достаточно.",
                    es: "Proteína, verdura y algo de carbohidratos. Con eso basta para comer bien.")
            ),
        ]
    }
}
