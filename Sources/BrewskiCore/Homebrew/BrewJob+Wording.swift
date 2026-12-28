extension BrewJob {
    /// For when it has been silent for longer than usual. Only says what is known: that nothing was heard.
    public var quietText: String? {
        guard state == .running, let quietTime else { return nil }
        let minutes = quietTime.components.seconds / 60
        let time = switch minutes {
        case ..<1: "a while"
        case 1: "1 minute"
        default: "\(minutes) minutes"
        }
        return "Nothing heard from Homebrew for \(time). That can be normal: a big download or a build may say nothing until "
            + "it is done. Or macOS may be asking something in a window behind this one. You can wait, or cancel it."
    }
}
