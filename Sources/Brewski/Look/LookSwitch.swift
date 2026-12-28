import SwiftUI

/// A switch in the colours of the window. The words are up to the view around it.
struct LookSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reducesMotion

        var body: some View {
            let isOn = configuration.isOn
            Button { configuration.isOn.toggle() } label: {
                HStack(spacing: 10) {
                    configuration.label
                    Capsule()
                        .fill(isOn ? Look.ink : Look.strongFill)
                        .overlay { Capsule().strokeBorder(isOn ? .clear : Look.tubeEdge) }
                        .overlay(alignment: isOn ? .trailing : .leading) {
                            Circle()
                                .fill(isOn ? Look.onInk : .white)
                                .shadow(color: .black.opacity(isOn ? 0 : 0.3), radius: 1.5, y: 1)
                                .padding(2.5)
                        }
                        .frame(width: 38, height: 22)
                        // Only the switch, so that what it says stays readable.
                        .opacity(isEnabled ? 1 : 0.45)
                        .animation(reducesMotion ? nil : .easeOut(duration: 0.15), value: isOn)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Still())
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
            }
        }
    }
}

/// As it is, also when disabled. `.plain` makes the words paler too.
private struct Still: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

extension ToggleStyle where Self == LookSwitch {
    static var look: LookSwitch { LookSwitch() }
}
