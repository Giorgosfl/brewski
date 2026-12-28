extension SourceCheck {
    static let unchecked = "Homebrew didn't make this source, and nobody at Homebrew has checked what is in it."

    /// The same without what is said in other places in the question: under the title, and in the warning.
    public func furtherExplanation(of source: SourceDetails) -> [String] {
        explanation(of: source).filter { $0 != Self.unchecked && $0 != source.warning }
    }

    /// Under the title.
    public var introduction: String { "\(item.name) is offered by someone else. \(Self.unchecked)" }

    /// Whose it is and what approving means, most important first.
    /// - Parameter name: Of the item, as people know it.
    public func explanation(of source: SourceDetails) -> [String] {
        guard source.isHere else {
            return ["This source isn't on this Mac any more, so there is nothing to approve. Homebrew can't update "
                + "\(item.name), but what is on this Mac keeps working for now."]
        }
        return [
            hasChanged ? "The source has changed since you were asked, so nothing was approved. Look at it again." : nil,
            Self.unchecked,
            source.warning,
            "If you approve this, Homebrew runs code from this source on your Mac. That code can do anything you can do, "
                + "also when it is changed later. Only approve it if you know who this is and trust them.",
            source.isApprovedAsWhole
                ? "Everything from this source is approved already."
                : "This is only about \(item.name). Everything else from \(source.name) stays blocked. "
                    + "You can take it back at any time.",
        ].compactMap(\.self)
    }
}

extension SourceDetails {
    /// When the name and the address don't belong together.
    public var warning: String? {
        guard isHere else { return nil }
        guard let address else {
            return "Homebrew has no web address for this source. It may have been made on this Mac."
        }
        if address.hasPrefix("/") || address.lowercased().hasPrefix("file:") {
            return "This source comes from a folder and not from the internet, so nothing says who made it."
        }
        return isAtUsualAddress
            ? nil
            : "Watch out: this isn't the address that belongs to the name \(name). Anyone can choose a name. Go by the address."
    }
}

extension ItemSource {
    /// Whether it is approved and what that means, for on the page about the item.
    public var explanation: String {
        switch approval {
        case .item: "You approved \(item.name) from this source. Homebrew may run its code on this Mac."
        case .wholeSource:
            "Everything from this source is approved, now and in the future. Homebrew may run its code on this Mac."
        case .missing:
            "This source isn't approved, so Homebrew leaves \(item.name) alone. It gets no updates and isn't checked for "
                + "security problems. What is on this Mac keeps working, and you can uninstall it."
        case .sourceIsGone:
            "This source isn't on this Mac any more, so Homebrew can't update \(item.name). What is on this Mac keeps "
                + "working for now, and you can uninstall it."
        case .unknown: "Brewski couldn't find out whether this source is approved."
        }
    }

    /// What taking the approval back is about. `nil` when there is none.
    public var withdrawalText: String? {
        switch approval {
        case .item: "Homebrew then no longer updates \(item.name)."
        case .wholeSource: "This is about everything from \(item.source), not only \(item.name). Homebrew then no longer updates any of it."
        case .missing, .sourceIsGone, .unknown: nil
        }
    }
}

extension JobReport {
    /// What became of approving something.
    /// - Parameters:
    ///   - approval: Looked up afterwards.
    ///   - hasChanged: The source wasn't the one that was on screen any more.
    init(approving item: UnofficialItem, _ result: BrewResult, _ approval: ItemSource.Approval?, hasChanged: Bool) {
        let isApproved = approval == .item || approval == .wholeSource
        if isApproved {
            let done = "\(item.fullName) is approved."
            self.init(
                result.outcome == .cancelled ? "\(done) That was already done when it was stopped." : done,
                advice: "You can take that back at any time.",
                remedy: approval == .item ? .withdrawApproval(item) : nil)
            return
        }
        let isHere = approval == .missing || approval == .sourceIsGone
            ? "\(item.fullName) is not approved." : "Brewski couldn't check whether \(item.fullName) is approved."
        let reason: String? = switch result.outcome {
        case _ where hasChanged: "The source has changed since you were asked."
        case .succeeded: "Homebrew says it is done, but that isn't so."
        case .failed, .couldNotStart: result.cause?.message
        case .cancelled: nil
        }
        self.init(
            [reason, isHere].compactMap(\.self).joined(separator: " "), advice: result.cause?.advice, remedy: result.cause?.remedy)
    }

    /// What became of taking an approval back.
    /// - Parameter name: Of the item, or of the source if it was about everything from it.
    init(withdrawing name: String, _ result: BrewResult, _ approval: ItemSource.Approval?) {
        switch approval {
        case .missing, .sourceIsGone:
            self.init("\(name) is no longer approved. Homebrew leaves it alone from now on.")
        case .item, .wholeSource, .unknown, nil:
            let isHere = approval == .unknown || approval == nil
                ? "Brewski couldn't check whether \(name) is still approved." : "\(name) is still approved."
            let reason: String? = switch result.outcome {
            case .succeeded where approval == .wholeSource: "Everything from its source is approved."
            case .succeeded, .cancelled: nil
            case .failed, .couldNotStart: result.cause?.message
            }
            self.init(
                [reason, isHere].compactMap(\.self).joined(separator: " "), advice: result.cause?.advice, remedy: result.cause?.remedy)
        }
    }
}
