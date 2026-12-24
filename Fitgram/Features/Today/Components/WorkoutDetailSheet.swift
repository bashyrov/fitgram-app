import SwiftUI

struct WorkoutDetailSheet: View {
    let workout: WorkoutEntry
    let onToggleCountsTowardGoal: (Bool) -> Void
    let onDelete: () -> Void
    let onDismiss: () -> Void

    @State private var isDeleteConfirmationPresented = false
    @State private var countsTowardDailyGoal: Bool
    @AppStorage(AppAccentPalette.storageKey) private var accentRaw = AppAccentPalette.rose.rawValue

    init(
        workout: WorkoutEntry,
        onToggleCountsTowardGoal: @escaping (Bool) -> Void,
        onDelete: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.workout = workout
        self.onToggleCountsTowardGoal = onToggleCountsTowardGoal
        self.onDelete = onDelete
        self.onDismiss = onDismiss
        self._countsTowardDailyGoal = State(initialValue: workout.countsTowardDailyGoal)
    }

    private var palette: AppAccentPalette {
        AppAccentPalette(rawValue: accentRaw) ?? .rose
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    hero
                    detailsGrid
                    goalImpactCard
                    sourceNote
                }
                .padding(.horizontal, Tokens.Space.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, Tokens.Space.lg)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Tokens.Palette.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                MonoBottomBar {
                    MonoButton(title: deleteTitle, kind: .danger, icon: "trash") {
                        isDeleteConfirmationPresented = true
                    }
                }
            }
            .monoNavigationTitle(L("Activity details"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MonoNavText(title: L("Close"), action: onDismiss)
                }
            }
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: $isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button(deleteTitle, role: .destructive) {
                Haptics.warning()
                onDelete()
            }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }
}

// MARK: - Sections
extension WorkoutDetailSheet {
    // Mockup hero: hi icon box + "RUCH · 07:30" / name, +kcal 64 pt, source badge.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MonoIconBox(systemName: activityIcon, style: .hi, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    MonoLabel(text: heroKicker, onHero: true)
                    Text(workout.activityName)
                        .font(Tokens.Font.manrope(20, weight: 800))
                        .foregroundStyle(Tokens.Mono.onHero)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: "+\(Int(workout.caloriesBurnedKcal.rounded()))")
                    .font(Tokens.Font.monoNumber(64))
                    .foregroundStyle(Tokens.Mono.onHero)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(verbatim: "kcal")
                    .font(Tokens.Font.manrope(16, weight: 800))
                    .foregroundStyle(Tokens.Mono.heroMuted)
            }

            HStack(spacing: 6) {
                Image(systemName: workout.source == .appleHealth ? "heart.fill" : "pencil")
                    .font(.system(size: 11, weight: .bold))
                Text(sourceLabel)
                    .font(Tokens.Font.manrope(12, weight: 700))
                    .lineLimit(1)
            }
            .foregroundStyle(Tokens.Mono.onHero)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Tokens.Mono.heroLine))
        }
        .monoHero(padding: 20)
    }

    private var detailsGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 8),
                GridItem(.flexible(), spacing: 8),
            ],
            spacing: 8
        ) {
            detailTile(title: L("Duration"), value: durationText)
            if workout.met > 0 {
                detailTile(title: "MET", value: String(format: "%.1f", workout.met))
            }
            detailTile(title: L("Time"), value: timeText)
            detailTile(title: L("Date"), value: dateText)
            if let distanceText {
                detailTile(title: distanceTitle, value: distanceText)
            }
            if let paceText {
                detailTile(title: paceTitle, value: paceText)
            }
            if workout.steps > 0 {
                detailTile(title: stepsTitle, value: "\(workout.steps)")
            }
            if workout.flightsClimbed > 0 {
                detailTile(title: flightsTitle, value: "\(workout.flightsClimbed)")
            }
            if let averageHeartRateText {
                detailTile(title: averageHeartRateTitle, value: averageHeartRateText)
            }
            if let heartRateRangeText {
                detailTile(title: heartRateRangeTitle, value: heartRateRangeText)
            }
        }
    }

    // Mockup: rows card with a single toggle row (no icon).
    private var goalImpactCard: some View {
        MonoRow(
            title: goalImpactTitle,
            sub: countsTowardDailyGoal ? goalImpactEnabledSubtitle : goalImpactDisabledSubtitle
        ) {
            Toggle(
                "",
                isOn: Binding(
                    get: { countsTowardDailyGoal },
                    set: { newValue in
                        countsTowardDailyGoal = newValue
                        onToggleCountsTowardGoal(newValue)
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

    // Mockup tile: upper-case label above a 20 pt italic number.
    private func detailTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MonoLabel(text: title)
            Text(value)
                .font(Tokens.Font.monoNumber(20))
                .foregroundStyle(Tokens.Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .monoTile()
        .accessibilityElement(children: .combine)
    }

    // Mockup: muted paragraph under the toggle card (18 pt text inset).
    private var sourceNote: some View {
        MonoHint(text: sourceDescription)
    }
}

// MARK: - Copy
extension WorkoutDetailSheet {
    private var activityIcon: String {
        if workout.activityID.contains("walk") { return "figure.walk.motion" }
        if workout.activityID.contains("run") { return "figure.run" }
        if workout.activityID.contains("bike") || workout.activityID.contains("cycling") { return "bicycle" }
        if workout.activityID.contains("swim") { return "figure.pool.swim" }
        if workout.activityID.contains("strength") || workout.activityID.contains("gym") { return "dumbbell.fill" }
        if workout.activityID.contains("yoga") { return "figure.mind.and.body" }
        return "bolt.heart.fill"
    }

    private var heroKicker: String {
        TL(pl: "Ruch", en: "Movement", uk: "Рух", ru: "Движение", es: "Movimiento") + " · " + timeText
    }

    private var sourceLabel: String {
        workout.source == .appleHealth
            ? (workout.sourceName?.isEmpty == false ? workout.sourceName ?? "Apple Health" : "Apple Health")
            : TL(
                pl: "Dodane ręcznie", en: "Added manually", uk: "Додано вручну", ru: "Добавлено вручную",
                es: "Añadido manualmente"
            )
    }

    private var sourceDescription: String {
        if !countsTowardDailyGoal {
            return TL(
                pl: "Trening jest w dzienniku, ale nie zmienia normy tego dnia.",
                en: "The workout is in your diary but doesn't change that day's goal.",
                uk: "Тренування є в щоденнику, але не змінює норму цього дня.",
                ru: "Тренировка есть в дневнике, но не меняет норму этого дня.",
                es: "El entreno está en el diario, pero no cambia el objetivo de ese día."
            )
        }
        if workout.source == .appleHealth {
            return TL(
                pl:
                    "Usuniesz trening tylko z Fitgram. W Apple Health zostanie.",
                en:
                    "This removes the workout from Fitgram only. It stays in Apple Health.",
                uk: "Тренування зникне лише з Fitgram. В Apple Health воно залишиться.",
                ru: "Тренировка исчезнет только из Fitgram. В Apple Health она останется.",
                es:
                    "Solo se borra de Fitgram. En Apple Health se queda."
            )
        }
        return TL(
            pl: "Ten trening podnosi normę kalorii w tym dniu. Możesz go usunąć w każdej chwili.",
            en: "This raises that day's calorie goal. You can delete it anytime.",
            uk: "Це тренування збільшує норму калорій того дня. Видалити можна будь-коли.",
            ru: "Эта тренировка увеличивает норму калорий того дня. Удалить можно в любой момент.",
            es: "Este entreno sube el objetivo de ese día. Puedes borrarlo cuando quieras."
        )
    }

    private var durationText: String {
        String.localizedStringWithFormat(
            TL(pl: "%lld min", en: "%lld min", uk: "%lld хв", ru: "%lld мин", es: "%lld min"),
            workout.durationMinutes
        )
    }

    private var rowSubtitle: String {
        var parts = [durationText]
        if let distanceText {
            parts.append(distanceText)
        } else if workout.met > 0 {
            parts.append(String(format: "MET %.1f", workout.met))
        }
        if let averageHeartRateText {
            parts.append(averageHeartRateText)
        }
        return parts.joined(separator: " · ")
    }

    private var distanceText: String? {
        guard let meters = workout.distanceMeters, meters >= 1 else { return nil }
        if meters >= 1000 {
            return String.localizedStringWithFormat("%.2f km", meters / 1000)
        }
        return String.localizedStringWithFormat(
            TL(pl: "%lld m", en: "%lld m", uk: "%lld м", ru: "%lld м", es: "%lld m"),
            Int(meters.rounded())
        )
    }

    private var paceText: String? {
        guard let meters = workout.distanceMeters, meters >= 100, workout.durationMinutes > 0 else { return nil }
        let minutesPerKm = Double(workout.durationMinutes) / max(0.1, meters / 1000)
        guard minutesPerKm.isFinite, minutesPerKm < 60 else { return nil }
        let minutes = Int(minutesPerKm)
        let seconds = Int(((minutesPerKm - Double(minutes)) * 60).rounded())
        return String(format: "%d:%02d /km", minutes, min(59, seconds))
    }

    private var averageHeartRateText: String? {
        guard let value = workout.averageHeartRateBpm, value > 0 else { return nil }
        return String.localizedStringWithFormat(
            TL(pl: "%lld bpm", en: "%lld bpm", uk: "%lld уд/хв", ru: "%lld уд/мин", es: "%lld ppm"),
            Int(value.rounded())
        )
    }

    private var heartRateRangeText: String? {
        guard let min = workout.minHeartRateBpm, let max = workout.maxHeartRateBpm, min > 0, max > 0 else { return nil }
        return "\(Int(min.rounded()))–\(Int(max.rounded()))"
    }

    private var distanceTitle: String {
        TL(pl: "Dystans", en: "Distance", uk: "Відстань", ru: "Расстояние", es: "Distancia")
    }

    private var paceTitle: String {
        TL(pl: "Tempo", en: "Pace", uk: "Темп", ru: "Темп", es: "Ritmo")
    }

    private var stepsTitle: String {
        TL(pl: "Kroki", en: "Steps", uk: "Кроки", ru: "Шаги", es: "Pasos")
    }

    private var flightsTitle: String {
        TL(pl: "Piętra", en: "Floors", uk: "Поверхи", ru: "Этажи", es: "Pisos")
    }

    private var averageHeartRateTitle: String {
        TL(pl: "Średnie tętno", en: "Avg HR", uk: "Середній пульс", ru: "Средний пульс", es: "Pulso medio")
    }

    private var heartRateRangeTitle: String {
        TL(pl: "Tętno min–maks", en: "HR min–max", uk: "Пульс мін–макс", ru: "Пульс мин–макс", es: "Pulso mín–máx")
    }

    private var goalImpactTitle: String {
        TL(
            pl: "Dolicz kcal do normy",
            en: "Add kcal to the goal",
            uk: "Додати ккал до норми",
            ru: "Добавить ккал к норме",
            es: "Sumar kcal al objetivo")
    }

    private var goalImpactEnabledSubtitle: String {
        TL(
            pl: "Norma kalorii w tym dniu będzie wyższa.",
            en: "That day's calorie goal goes up.",
            uk: "Норма калорій того дня буде вищою.",
            ru: "Норма калорий в этот день будет выше.",
            es: "El objetivo de ese día será mayor.")
    }

    private var goalImpactDisabledSubtitle: String {
        TL(
            pl: "Trening zostaje w historii, ale norma się nie zmienia.",
            en: "It stays in your history, but the goal doesn't change.",
            uk: "Тренування лишається в історії, але норма не змінюється.",
            ru: "Тренировка остаётся в истории, но норма не меняется.",
            es: "Se queda en el historial, pero el objetivo no cambia.")
    }

    private var timeText: String {
        workout.recordedAt.formatted(
            .dateTime.hour().minute().locale(Locale(identifier: LocalizationStore.currentLanguageCode()))
        )
    }

    private var dateText: String {
        workout.recordedAt.formatted(
            .dateTime.day().month(.abbreviated).locale(Locale(identifier: LocalizationStore.currentLanguageCode()))
        )
    }

    private var deleteTitle: String {
        TL(
            pl: "Usuń aktywność", en: "Delete activity", uk: "Видалити активність", ru: "Удалить активность",
            es: "Eliminar actividad")
    }

    private var deleteMessage: String {
        workout.source == .appleHealth
            ? TL(
                pl: "W Apple Health nic się nie zmieni.",
                en: "Nothing changes in Apple Health.",
                uk: "В Apple Health нічого не зміниться.",
                ru: "В Apple Health ничего не изменится.",
                es: "En Apple Health no cambia nada."
            )
            : TL(
                pl: "Norma kalorii w tym dniu znów będzie niższa.",
                en: "That day's calorie goal goes back down.",
                uk: "Норма калорій того дня знову стане нижчою.",
                ru: "Норма калорий в этот день снова станет ниже.",
                es: "El objetivo de ese día volverá a bajar."
            )
    }
}
