import Foundation

extension Trouble {
    /// Why the list of everything there is couldn't be loaded. That doesn't go through Homebrew.
    init(loadingCatalog error: any Error) {
        let report = switch error {
        case let error as URLError: JobReport(error)
        case HomebrewCatalog.Failure.unexpectedStatus(429):
            JobReport("Homebrew's website has had too many requests from this network, and wants a break.", advice: "Try again later.")
        case HomebrewCatalog.Failure.unexpectedStatus(500...599):
            JobReport("Homebrew's website has a problem of its own right now.", advice: "Try again later.")
        case HomebrewCatalog.Failure.unexpectedStatus(407):
            JobReport(BrewProblem.proxy.explanation, advice: "Check the proxy in System Settings, under Network, then try again.")
        case HomebrewCatalog.Failure.unexpectedStatus, HomebrewCatalog.Failure.unreadable:
            JobReport(
                "Something else came back than Homebrew's list.",
                advice: "Some networks want you to sign in first: open any website in your browser to see. Then try again.")
        default:
            JobReport("Homebrew's list couldn't be loaded.", advice: "Check your internet connection, then try again.")
        }
        self.init(report, BrewOutput(lines: Self.details(of: error)))
    }

    private static func details(of error: any Error) -> [String] {
        switch error {
        case HomebrewCatalog.Failure.unexpectedStatus(let status): ["The website answered with status \(status)."]
        case HomebrewCatalog.Failure.unreadable: ["The website's answer wasn't a list that can be read."]
        case let error as URLError:
            [error.localizedDescription, "\(NSURLErrorDomain) \(error.code.rawValue)", error.failingURL?.absoluteString].compactMap(\.self)
        default: ["\(error)"]
        }
    }
}

extension JobReport {
    fileprivate init(_ error: URLError) {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            self.init("This Mac isn't connected to the internet.", advice: "Check your internet connection, then try again.")
        case .networkConnectionLost:
            self.init("The internet connection dropped before the list was complete.", advice: BrewProblem.connectionDropped.advice)
        case .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
             .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .clientCertificateRejected, .clientCertificateRequired:
            self.init(.connectionNotTrusted)
        default:
            self.init("Homebrew's website couldn't be reached.", advice: "Check your internet connection, then try again.")
        }
    }
}
