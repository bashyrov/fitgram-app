import SwiftUI

struct AIQuotaBadge: View {
    let remaining: Int?

    var body: some View {
        Text(label)
            .font(Tokens.Font.manrope(10, weight: 800))
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(Capsule().stroke(Tokens.Mono.line2, lineWidth: 1))
            .accessibilityLabel(Text(accessibilityLabel))
    }

    private var label: String {
        guard let remaining else { return "Pro" }
        // "4/10" — what is left of the free weekly AI pool.
        guard let cap = FreeTierLimits.aiActionsPerWeek else {
            return String.localizedStringWithFormat(L("%lld left"), remaining)
        }
        return "\(remaining)/\(cap)"
    }

    private var accessibilityLabel: String {
        guard let remaining else {
            return TL(
                pl: "Pro: duże limity AI",
                en: "Pro: high AI limits",
                uk: "Pro: великі ліміти ШІ",
                ru: "Pro: большие лимиты ИИ",
                es: "Pro: límites altos de IA"
            )
        }
        return String.localizedStringWithFormat(
            TL(
                pl: "Użycia AI w tym tygodniu: %lld",
                en: "AI uses left this week: %lld",
                uk: "Залишилось використань ШІ цього тижня: %lld",
                ru: "Осталось использований ИИ на этой неделе: %lld",
                es: "Usos de IA esta semana: te quedan %lld"
            ),
            remaining
        )
    }

    private var tint: Color {
        guard let remaining else { return Tokens.Palette.ink }
        return remaining == 0 ? Tokens.Palette.error : Tokens.Palette.ink
    }
}

struct AIProductLookupButton: View {
    let isLoading: Bool
    let remaining: Int?
    let isDisabled: Bool
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            Button(action: action) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Tokens.Mono.hero)
                        .frame(width: 34, height: 34)
                    if isLoading {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(Tokens.Mono.hi)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Tokens.Mono.hi)
                    }
                }
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.pressable)
            .disabled(isDisabled)

            AIQuotaBadge(remaining: remaining)
                .fixedSize(horizontal: true, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(accessibilityLabel))
    }
}

struct AIRequestHint: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "lightbulb.min.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Tokens.Palette.ink)
                .frame(width: 16, height: 16)
            Text(text)
                .font(Tokens.Font.caption)
                .foregroundStyle(Tokens.Palette.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Tokens.Mono.line2, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        )
    }

    static var mealRefresh: AIRequestHint {
        AIRequestHint(
            text: TL(
                pl:
                    "Popraw nazwę i odśwież AI. Możesz podać tylko kalorie albo wagę, resztę AI uzupełni.",
                en:
                    "Edit the name and refresh the AI. Just calories or weight is enough, AI fills in the rest.",
                uk: "Виправ назву й онови ШІ. Можна вказати лише калорії або вагу, решту ШІ заповнить.",
                ru:
                    "Поправь название и обнови ИИ. Можно указать только калории или вес, остальное ИИ заполнит.",
                es:
                    "Corrige el nombre y actualiza la IA. Basta con las calorías o el peso, la IA rellena el resto."
            )
        )
    }

    static var productNutrition: AIRequestHint {
        AIRequestHint(
            text: TL(
                pl:
                    "Wystarczy nazwa i waga. Możesz też podać same kalorie, a AI policzy białko, węgle i tłuszcz.",
                en:
                    "A name and weight are enough. Or enter just calories and AI works out protein, carbs and fat.",
                uk:
                    "Досить назви й ваги. Або вкажи лише калорії, а ШІ порахує білки, вуглеводи й жири.",
                ru:
                    "Достаточно названия и веса. Или укажи только калории, а ИИ посчитает белки, углеводы и жиры.",
                es:
                    "Basta con el nombre y el peso. O pon solo las calorías y la IA calcula proteína, carbohidratos "
                    + "y grasa."
            )
        )
    }
}

/// Above a save button: tells a free user that saving fills missing
/// nutrition with AI and spends one action of the weekly pool. Hidden for
/// Pro (`remaining == nil`) and when nothing is missing.
struct AISaveCostNote: View {
    let remaining: Int?

    var body: some View {
        if let remaining, let cap = FreeTierLimits.aiActionsPerWeek {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .bold))
                Text(
                    String.localizedStringWithFormat(
                        TL(
                            pl: "AI uzupełni brakujące makro · 1 użycie (zostało %lld z %lld)",
                            en: "AI fills in missing macros · 1 use (%lld of %lld left)",
                            uk: "ШІ заповнить БЖВ, яких бракує · 1 використання (залишилось %lld з %lld)",
                            ru: "ИИ заполнит недостающие БЖУ · 1 использование (осталось %lld из %lld)",
                            es: "La IA completa los macros que faltan · 1 uso (quedan %lld de %lld)"
                        ),
                        remaining,
                        cap
                    )
                )
                .font(Tokens.Font.caption)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            }
            .foregroundStyle(remaining == 0 ? Tokens.Palette.error : Tokens.Palette.inkMuted)
            .frame(maxWidth: .infinity)
        }
    }
}
