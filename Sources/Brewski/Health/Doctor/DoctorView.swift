import BrewskiCore
import SwiftUI

/// Homebrew itself, as an area of Health: its check of itself, and which one Brewski uses.
struct DoctorView: View {
    let doctor: Doctor
    let homebrew: HomebrewModel

    var body: some View {
        SectionPage(title: title, subtitle: subtitle) {
            if doctor.result != nil { DoctorButton(doctor: doctor, title: "Check Again") }
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if doctor.activity != nil {
                        DoctorProgress(doctor: doctor).padding(4).card(padding: 16)
                    } else if doctor.result == nil {
                        StateCard(
                            tone: .unknown, symbol: "stethoscope", title: "Nobody has looked yet",
                            message: "Homebrew can check itself for problems. It only looks, and changes nothing. "
                                + "That mostly takes a few seconds."
                        ) {
                            DoctorButton(doctor: doctor, title: "Check Now").buttonStyle(.look(.main, .sheet))
                        }
                    }
                    if let result = doctor.result {
                        if result.report.verdict == .ready {
                            StateCard(
                                tone: .good, symbol: "checkmark", title: result.report.headline,
                                message: result.report.summary
                            ) { EmptyView() }
                        }
                        DoctorFindings(result: result)
                    }
                    HomebrewPlaceView(homebrew: homebrew).card(padding: 16)
                }
                .padding(.trailing, Look.Space.trailing)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
        }
    }

    private var title: String {
        if doctor.activity != nil { return "Checking…" }
        guard let report = doctor.result?.report else { return "Not checked yet" }
        return report.verdict == .ready ? "Homebrew works" : report.headline
    }

    private var subtitle: String {
        guard let result = doctor.result else { return "Homebrew · Is Homebrew itself all right?" }
        let date = "Checked \(result.date.inWords)"
        return result.report.verdict == .ready ? "Homebrew · \(date)" : "\(result.report.summary) \(date)."
    }
}

/// Starts the check. Goes with a `DoctorProgress` somewhere near.
struct DoctorButton: View {
    let doctor: Doctor
    var title = "Check My Homebrew"

    var body: some View {
        if doctor.activity == nil {
            Button(title, systemImage: "stethoscope", action: doctor.check)
                .disabled(!doctor.canCheck)
                .help("Let Homebrew check itself. This changes nothing.")
        } else {
            Button("Stop", action: doctor.stop).disabled(doctor.activity == .stopping)
        }
    }
}

/// Shows that the check is going on. Takes no space otherwise.
struct DoctorProgress: View {
    let doctor: Doctor

    var body: some View {
        if let activity = doctor.activity {
            VStack(alignment: .leading, spacing: 10) {
                Text(words(of: activity)).look(.sectionTitle)
                PouringTube(label: words(of: activity))
                SlowNote(advice: "You can wait, or stop it.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
