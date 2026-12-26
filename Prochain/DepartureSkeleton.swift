import SwiftUI

/// Même carte que `DepartureCard`, avec des blocs à la place des horaires pendant le chargement.
struct DepartureSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String
    let stop: StopChoice
    let isMain: Bool

    var body: some View {
        let now = Date.now
        DepartureCard(
            title: title,
            departure: Departure(direction: "", time: now.addingTimeInterval(300), isRealtime: true),
            now: now,
            stop: stop,
            isMain: isMain
        )
        .redacted(reason: .placeholder)
        .phaseAnimator(reduceMotion ? [1] : [1, 0.55]) { card, opacity in
            card.opacity(opacity)
        } animation: { _ in
            .easeInOut(duration: 0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) : chargement")
    }
}
