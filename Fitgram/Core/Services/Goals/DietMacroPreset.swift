import Foundation
import SwiftUI

/// Saved macro strategy used by the automatic goal calculator.
/// Percent values are kcal shares: protein / carbs / fat.
enum DietMacroPreset: String, Codable, CaseIterable, Sendable, Identifiable, Hashable {
    case balanced
    case highProtein = "high_protein"
    case highCarb = "high_carb"
    case lowCarb = "low_carb"
    case keto

    var id: String { rawValue }

    var proteinShare: Double {
        switch self {
        case .balanced: return 0.25
        case .highProtein: return 0.35
        case .highCarb: return 0.25
        case .lowCarb: return 0.30
        case .keto: return 0.20
        }
    }

    var carbsShare: Double {
        switch self {
        case .balanced: return 0.45
        case .highProtein: return 0.35
        case .highCarb: return 0.50
        case .lowCarb: return 0.25
        case .keto: return 0.05
        }
    }

    var fatShare: Double {
        switch self {
        case .balanced: return 0.30
        case .highProtein: return 0.30
        case .highCarb: return 0.25
        case .lowCarb: return 0.45
        case .keto: return 0.75
        }
    }

    var title: String {
        switch self {
        case .balanced:
            return TL(pl: "Zbalansowana", en: "Balanced", uk: "Збалансована", ru: "Сбалансированная", es: "Equilibrada")
        case .highProtein:
            return TL(
                pl: "Wysokobiałkowa", en: "High-protein", uk: "Високобілкова", ru: "Высокобелковая",
                es: "Alta en proteína")
        case .highCarb:
            return TL(
                pl: "Dużo węglowodanów", en: "High-carb", uk: "Багато вуглеводів", ru: "Много углеводов",
                es: "Alta en carbohidratos")
        case .lowCarb:
            return TL(
                pl: "Mało węglowodanów", en: "Low-carb", uk: "Низьковуглеводна", ru: "Низкоуглеводная",
                es: "Baja en carbohidratos")
        case .keto:
            return TL(pl: "Keto", en: "Keto", uk: "Кето", ru: "Кето", es: "Keto")
        }
    }

    var subtitle: String {
        switch self {
        case .balanced:
            return TL(
                pl: "Zdrowo i na co dzień.",
                en: "Healthy and easy to keep up.",
                uk: "Здорово й на щодень.",
                ru: "Здорово и на каждый день.",
                es: "Sana y para el día a día."
            )
        case .highProtein:
            return TL(
                pl: "Syci na dłużej i chroni mięśnie przy chudnięciu.",
                en: "Keeps you full and protects muscle while losing weight.",
                uk: "Довше ситість і захист м'язів під час схуднення.",
                ru: "Дольше сытость и защита мышц при похудении.",
                es: "Sacia más y protege el músculo al adelgazar."
            )
        case .highCarb:
            return TL(
                pl: "Energia na treningi i budowanie masy.",
                en: "Energy for training and building muscle.",
                uk: "Енергія для тренувань і набору маси.",
                ru: "Энергия для тренировок и набора массы.",
                es: "Energía para entrenar y ganar masa."
            )
        case .lowCarb:
            return TL(
                pl: "Mniej pieczywa i makaronu, mniej napadów głodu.",
                en: "Less bread and pasta, fewer cravings.",
                uk: "Менше хліба й макаронів, менше нападів голоду.",
                ru: "Меньше хлеба и макарон, меньше приступов голода.",
                es: "Menos pan y pasta, menos antojos."
            )
        case .keto:
            return TL(
                pl: "Prawie bez węglowodanów. Dla osób, które już to znają.",
                en: "Almost no carbs. For people who know keto.",
                uk: "Майже без вуглеводів. Для тих, хто вже знає кето.",
                ru: "Почти без углеводов. Для тех, кто уже знает кето.",
                es: "Casi sin carbohidratos. Para quien ya conoce la dieta keto."
            )
        }
    }

    var splitLabel: String {
        "\(Int((proteinShare * 100).rounded())) / \(Int((carbsShare * 100).rounded())) / \(Int((fatShare * 100).rounded()))"
    }

    var symbol: String {
        switch self {
        case .balanced: return "scale.3d"
        case .highProtein: return "figure.strengthtraining.traditional"
        case .highCarb: return "bolt.fill"
        case .lowCarb: return "leaf.fill"
        case .keto: return "flame.fill"
        }
    }

    var tint: Color {
        switch self {
        case .balanced: return Tokens.Palette.primary
        case .highProtein: return Tokens.Palette.accent
        case .highCarb: return Tokens.Palette.warning
        case .lowCarb: return Tokens.Palette.success
        case .keto: return Tokens.Palette.ink
        }
    }

    static func recommended(for goal: GoalKind) -> DietMacroPreset {
        switch goal {
        case .lose: return .highProtein
        case .gain: return .highCarb
        case .maintain, .healthCondition, .justTracking: return .balanced
        }
    }
}
