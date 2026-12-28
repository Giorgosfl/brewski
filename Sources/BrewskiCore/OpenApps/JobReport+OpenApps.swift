extension JobReport {
    /// For what wasn't started, because Homebrew would have ended an open app by force.
    init(stillOpen name: String) {
        self.init(
            "\(name) is open, and Homebrew would have ended it by force. So nothing was changed.",
            advice: "Save what you are doing, quit it and try again.")
    }
}
