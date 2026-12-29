import SwiftUI

/// Dark hero shared by the in-app and onboarding paywalls: benefit-led
/// headline and value pills. No trial banner: it would outshine the billed
/// price (guideline 3.1.2(c)).
struct PaywallHero: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                MonoLabel(text: L("FITGRAM PRO"), onHero: true)
                Spacer()
                Image(systemName: "crown.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Tokens.Mono.onHi)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Tokens.Mono.hi))
            }
            Text(L("Jedz normalnie. Chudnij mądrze."))
                .font(Tokens.Font.monoDisplay(32))
                .textCase(.uppercase)
                .foregroundStyle(Tokens.Mono.onHero)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Text(L("AI policzy kalorie z jednego zdjęcia, a Ola poprowadzi Cię do celu — bez liczenia w głowie."))
                .font(Tokens.Font.manrope(14, weight: 600))
                .foregroundStyle(Tokens.Mono.heroMuted)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                pill(symbol: "camera.viewfinder", title: L("Skan w 5 s"))
                pill(
                    symbol: "bolt.fill",
                    title: TL(pl: "Więcej AI", en: "More AI", uk: "Більше ШІ", ru: "Больше ИИ", es: "Más IA"))
                pill(symbol: "sparkles", title: L("Coach Ola"))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Mono.Radius.hero, style: .continuous)
                .fill(Tokens.Mono.hero)
        )
    }

    private func pill(symbol: String, title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(Tokens.Font.manrope(12, weight: 800))
        .foregroundStyle(Tokens.Mono.onHero)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 32)
        .background(Capsule().fill(Tokens.Mono.heroLine))
    }
}

/// "What you get in Pro" — outcome-led benefit rows.
struct PaywallBenefitList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaywallSectionTitle(title: L("Co dostajesz w Pro"))
            VStack(spacing: 14) {
                row(
                    symbol: "camera.viewfinder",
                    title: SubscriptionOffering.photoScansBenefit,
                    text: L("Zrób zdjęcie talerza — kalorie i makro w kilka sekund."))
                row(
                    symbol: "sparkles",
                    title: L("Ola — Twój osobisty coach AI"),
                    text: L("Codzienne porady i tygodniowe podsumowania pod Twój cel."))
                row(
                    symbol: "book",
                    title: L("Przepisy i Kuchnia Oli"),
                    text: L("Gotowe dania z policzonym makro, dopasowane do diety."))
                row(
                    symbol: "chart.line.uptrend.xyaxis",
                    title: L("Pełna historia i eksport"),
                    text: L("Wykresy postępów oraz CSV i ZIP dla dietetyka."))
                row(
                    symbol: "text.bubble",
                    title: TL(
                        pl: "Posty dla znajomych", en: "Posts for friends", uk: "Пости для друзів",
                        ru: "Посты для друзей", es: "Publicaciones para amigos"),
                    text: TL(
                        pl:
                            "Do \(PostLimits.dailyMax) postów dziennie ze zdjęciem i makro, plus znaczek Premium przy imieniu.",
                        en:
                            "Up to \(PostLimits.dailyMax) posts a day with photos and macros, plus a Premium mark by your name.",
                        uk: "До \(PostLimits.dailyMax) постів на день з фото й БЖВ та значок Premium біля імені.",
                        ru: "До \(PostLimits.dailyMax) постов в день с фото и БЖУ, плюс значок Premium рядом с именем.",
                        es: "Hasta \(PostLimits.dailyMax) publicaciones al día con fotos y macros, y la marca Premium.")
                )
            }
            .monoCard(padding: 16)
        }
    }

    private func row(symbol: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            MonoIconBox(systemName: symbol, style: .dark, size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Tokens.Font.manrope(14, weight: 800))
                    .foregroundStyle(Tokens.Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(text)
                    .font(Tokens.Font.manrope(12, weight: 600))
                    .foregroundStyle(Tokens.Mono.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Tokens.Mono.accent)
        }
    }
}

extension SubscriptionOffering {
    /// Pro keeps a daily safety cap on AI, so never promise "no limits" here.
    static var photoScansBenefit: String {
        TL(
            pl: "Dużo więcej skanów ze zdjęć",
            en: "Many more photo scans",
            uk: "Значно більше сканів за фото",
            ru: "Намного больше сканов по фото",
            es: "Muchos más escaneos con foto"
        )
    }

    /// Small print under the CTA: the trial (if any) and how to cancel. The
    /// billed amount itself is `PaywallBilledPrice`, above the button.
    var paywallCTACaption: String {
        let cancel = L("Anuluj kiedy chcesz")
        guard let trialDays else { return cancel }
        return String.localizedStringWithFormat(L("%lld dni za darmo"), trialDays) + " · " + cancel
    }

    /// "0 zł today. 22 zł a month after 7 days." Nil without a trial.
    /// Day forms fit 5 and more; the trial is 7 days.
    var trialPriceLine: String? {
        guard let days = trialDays, let zero = zeroPriceLabel else { return nil }
        let price = priceLabel
        if id == "annual" {
            return TL(
                pl: "Dziś \(zero). Za \(days) dni \(price) rocznie",
                en: "\(zero) today. \(price) a year after \(days) days",
                uk: "Сьогодні \(zero). Через \(days) днів \(price) на рік",
                ru: "Сегодня \(zero). Через \(days) дней \(price) в год",
                es: "Hoy \(zero). En \(days) días, \(price) al año")
        }
        return TL(
            pl: "Dziś \(zero). Za \(days) dni \(price) miesięcznie",
            en: "\(zero) today. \(price) a month after \(days) days",
            uk: "Сьогодні \(zero). Через \(days) днів \(price) на місяць",
            ru: "Сегодня \(zero). Через \(days) дней \(price) в месяц",
            es: "Hoy \(zero). En \(days) días, \(price) al mes")
    }
}

/// The amount Apple will charge, shown right above the buy button as the most
/// prominent price on the screen (guideline 3.1.2(c)). The trial line under it
/// stays in regular text.
struct PaywallBilledPrice: View {
    let offering: SubscriptionOffering

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(offering.priceLabel)
                    .font(Tokens.Font.monoNumber(28))
                Text(offering.periodLabel)
                    .font(Tokens.Font.manrope(16, weight: 800))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("paywall.billedPrice")

            if let trialPriceLine = offering.trialPriceLine {
                Text(trialPriceLine)
                    .font(Tokens.Font.manrope(14, weight: 600))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("paywall.trialPrice")
            }
        }
        .foregroundStyle(Tokens.Palette.ink)
        .frame(maxWidth: .infinity)
    }
}

/// "How the trial works": today full access, day N first charge.
struct PaywallTrialTimeline: View {
    let trialDays: Int
    let offering: SubscriptionOffering

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaywallSectionTitle(title: L("Jak działa okres próbny"))
            VStack(alignment: .leading, spacing: 0) {
                step(
                    symbol: "lock.open.fill",
                    title: L("Dziś"),
                    text: L("Pełny dostęp do wszystkiego w Pro."),
                    isLast: false)
                step(
                    symbol: "creditcard.fill",
                    title: String.localizedStringWithFormat(L("Dzień %lld"), trialDays),
                    text: String.localizedStringWithFormat(
                        L("Pierwsza płatność: %@. Anulujesz wcześniej — nic nie płacisz."),
                        "\(offering.priceLabel) \(offering.periodLabel)"),
                    isLast: true)
            }
            .monoCard(padding: 16)
        }
    }

    private func step(symbol: String, title: String, text: String, isLast: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Tokens.Mono.onHi)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Tokens.Mono.hi))
                if !isLast {
                    Rectangle()
                        .fill(Tokens.Mono.line2)
                        .frame(width: 2, height: 26)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(Tokens.Font.manrope(14, weight: 800))
                    .foregroundStyle(Tokens.Palette.ink)
                Text(text)
                    .font(Tokens.Font.manrope(12, weight: 600))
                    .foregroundStyle(Tokens.Mono.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
    }
}
