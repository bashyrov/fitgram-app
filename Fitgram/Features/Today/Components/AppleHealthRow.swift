import SwiftUI

/// Names the Apple Health integration on Today (App Review guideline 2.5.1:
/// HealthKit use must be clearly identified in the interface). Opens the
/// Apple Health screen, where the user connects and sees what is read.
struct AppleHealthRow: View {
    let onTap: () -> Void

    @AppStorage(HealthWorkoutConnectionStore.enabledKey) private var isConnected = false

    var body: some View {
        Button {
            Haptics.light()
            onTap()
        } label: {
            MonoRow(icon: "heart.fill", iconStyle: .track, title: "Apple Health", sub: subtitle)
                .monoRowsCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("today.appleHealth")
    }

    private var subtitle: String {
        if isConnected {
            return TL(
                pl: "Połączono · treningi i waga z Apple Health",
                en: "Connected · workouts and weight from Apple Health",
                uk: "Підключено · тренування й вага з Apple Health",
                ru: "Подключено · тренировки и вес из Apple Health",
                es: "Conectado · entrenos y peso de Apple Health")
        }
        return TL(
            pl: "Połącz, a treningi i waga pojawią się same",
            en: "Connect to bring in workouts and weight",
            uk: "Підключи, і тренування та вага з'являться самі",
            ru: "Подключи, и тренировки с весом появятся сами",
            es: "Conéctalo y tus entrenos y peso llegarán solos")
    }
}
