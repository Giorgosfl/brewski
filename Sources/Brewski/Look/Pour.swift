import BrewskiCore
import SwiftUI

/// How far something is: a tube for each step, that fills up when it is its turn.
///
///     Pour(steps: PourStep.steps(["Download", "Install", "Finish up"], at: 1))
///
/// Amber on a plain background, white on a coloured one. For work without steps, use `PouringTube`.
struct Pour: View {
    let steps: [PourStep]
    var isOnColor = false
    /// Without them it is only as high as the tubes.
    var showsTitles = true

    var body: some View {
        HStack(spacing: 5) {
            // By place, so a tube goes on filling when its state changes.
            ForEach(steps.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 5) {
                    if showsTitles { title(of: steps[index]) }
                    Tube(state: steps[index].state, isOnColor: isOnColor)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(PourStep.summary(of: steps))
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func title(of step: PourStep) -> some View {
        HStack(spacing: 5) {
            switch step.state {
            case .done: Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy))
            case .stopped: Image(systemName: "xmark").font(.system(size: 10, weight: .heavy))
            case .waiting, .underWay: EmptyView()
            }
            Text(step.title)
        }
        .look(.status)
        .foregroundStyle(isOnColor ? .white.opacity(step.state == .waiting ? 0.85 : 1)
            : step.state == .waiting ? Look.thirdText : Look.text)
        .lineLimit(1)
        .frame(height: 16)
    }
}

/// One tube that keeps moving, for work of which Homebrew doesn't report steps, such as looking for
/// updates.
struct PouringTube: View {
    var isOnColor = false
    /// For VoiceOver: what is going on.
    let label: String

    @ViewState private var isAtTheEnd = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        TubeBack(isOnColor: isOnColor)
            .overlay(alignment: .leading) {
                GeometryReader { place in
                    TubeFill(isOnColor: isOnColor)
                        .frame(width: place.size.width * 0.4)
                        .offset(x: reducesMotion ? place.size.width * 0.3 : place.size.width * (isAtTheEnd ? 1 : -0.4))
                }
            }
            .clipShape(.capsule)
            .onAppear {
                guard !reducesMotion else { return }
                withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: false)) { isAtTheEnd = true }
            }
            .accessibilityElement()
            .accessibilityLabel(label)
    }
}

private struct Tube: View {
    let state: PourStep.State
    let isOnColor: Bool

    @ViewState private var isHigh = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        TubeBack(isOnColor: isOnColor)
            .overlay(alignment: .leading) {
                GeometryReader { place in
                    TubeFill(isOnColor: isOnColor, isStopped: state == .stopped)
                        .frame(width: place.size.width * level)
                }
            }
            .clipShape(.capsule)
            .animation(.easeOut(duration: 0.25), value: state)
            .onChange(of: state, initial: true) { _, state in
                guard state == .underWay, !reducesMotion else {
                    // Ends the movement: a new animation of the same value takes its place.
                    withAnimation(.easeOut(duration: 0.25)) { isHigh = false }
                    return
                }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { isHigh = true }
            }
    }

    /// How much of it is filled. Goes up and down while it is under way, because it isn't known how
    /// far that is.
    private var level: CGFloat {
        switch state {
        case .waiting: 0
        case .underWay: reducesMotion ? 0.5 : isHigh ? 0.72 : 0.34
        case .stopped: 0.5
        case .done: 1
        }
    }
}

private struct TubeBack: View {
    let isOnColor: Bool

    var body: some View {
        Capsule()
            .fill(isOnColor ? .white.opacity(0.24) : Look.tube)
            .overlay { Capsule().strokeBorder(isOnColor ? .white.opacity(0.55) : Look.tubeEdge) }
            .frame(height: 10)
    }
}

private struct TubeFill: View {
    let isOnColor: Bool
    var isStopped = false

    var body: some View {
        Capsule()
            .fill(isOnColor ? .white : isStopped ? Look.thirdText : Look.amber)
            .overlay { Capsule().strokeBorder(isOnColor || isStopped ? .clear : Look.amberEdge) }
    }
}
