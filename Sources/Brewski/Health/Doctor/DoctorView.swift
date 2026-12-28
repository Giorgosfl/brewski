import BrewskiCore
import SwiftUI

/// Homebrew itself, as an area of Health: its check of itself, and which one Brewski uses.
struct DoctorView: View {
    let doctor: Doctor
    let homebrew: HomebrewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let result = doctor.result {
                    DoctorResultView(result: result)
                    DoctorButton(doctor: doctor, title: "Check Again")
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Is Homebrew itself all right?").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                        Text("Homebrew can check itself for problems. It only looks, and changes nothing. That mostly takes a few seconds.")
                    }
                    DoctorButton(doctor: doctor).buttonStyle(.borderedProminent)
                }
                Divider()
                HomebrewPlaceView(homebrew: homebrew)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Starts the check, and shows that it is going on.
struct DoctorButton: View {
    let doctor: Doctor
    var title = "Check My Homebrew"

    var body: some View {
        if let activity = doctor.activity {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(words(of: activity))
                    Button("Stop", action: doctor.stop).disabled(activity == .stopping)
                }
                SlowNote(advice: "You can wait, or stop it.")
            }
        } else {
            Button(title, action: doctor.check)
                .disabled(!doctor.canCheck)
                .help("Let Homebrew check itself. This changes nothing.")
        }
    }

    private func words(of activity: Doctor.Activity) -> String {
        switch activity {
        case .waiting: "Waiting until Homebrew is done with something else…"
        case .checking: "Homebrew is checking itself…"
        case .stopping: "Stopping…"
        }
    }
}
