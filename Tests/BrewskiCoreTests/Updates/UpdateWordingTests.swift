import Testing

@testable import BrewskiCore

/// What the question says beforehand, and what the activity area says afterwards.
struct UpdateWordingTests {
    private func part(_ name: String, _ kind: CatalogItem.Kind = .commandLineTool) -> ChangePart {
        ChangePart(name: name, kind: kind, item: nil, version: "2.0", oldVersion: "1.0")
    }

    private func plan(_ names: String...) -> UpdatePlan {
        var plan = UpdatePlan()
        plan.updates = names.map { part($0) }
        return plan
    }

    // MARK: Beforehand

    @Test func aPlainUpdate() {
        #expect(plan("a").consequences(for: "a") == ["Nothing else changes.", "The old version goes once the new one is there."])
        #expect(plan("a", "b").consequences(for: nil).last == "The old versions go once the new ones are there.")
    }

    @Test func whatComesAlong() {
        var one = plan("a")
        one.extras = [part("x")]
        one.needed = [part("y")]
        one.followers = [part("z")]
        one.held = [part("h")]
        #expect(one.consequences(for: "a") == [
            "1 extra comes along, because a needs it.",
            "y gets a newer version too, because a needs that.",
            "z uses a and is outdated too. Homebrew may update it as well.",
            "h is held and stays as it is. It uses a, and may not work properly with the newer version.",
            "The old versions go once the new ones are there.",
        ])
        var many = plan("a", "b")
        many.extras = [part("x"), part("y")]
        many.followers = [part("z"), part("w")]
        #expect(many.consequences(for: nil).prefix(2) == [
            "2 extras come along, because a newer version needs them.",
            "2 other things use something that is updated and are outdated too. Homebrew may update those as well.",
        ])
    }

    /// Homebrew only finds out afterwards, so all Brewski can do is say so.
    @Test func repairsAfterAnUnofficialUpdate() {
        #expect(plan("someone/tools/a").consequences(for: "a").contains { $0.hasPrefix("If something stops working") })
        #expect(!plan("a").consequences(for: "a").contains { $0.hasPrefix("If something stops working") })
    }

    @Test func theAdminPasswordComesFirst() {
        var plan = plan("a")
        plan.apps = [.init(id: .init(kind: .app, token: "a"), displayName: "A", appNames: ["A.app"], isReopened: true, password: .certain)]
        #expect(plan.consequences(for: "A", account: .administrator)[0]
            == "This needs the admin password. Brewski asks for it when it is time.")
        #expect(plan.consequences(for: nil, account: .administrator)[0].hasPrefix("A needs the admin password."))
    }

    @Test func openApps() {
        var plan = UpdatePlan()
        plan.apps = [
            .init(id: .init(kind: .app, token: "a"), displayName: "A", appNames: ["A.app"], isReopened: true, password: .notKnown),
            .init(id: .init(kind: .app, token: "b"), displayName: "B", appNames: ["B.app"], isReopened: false, password: .notKnown),
        ]
        #expect(plan.warnings(openApps: []).isEmpty)
        #expect(plan.warnings(openApps: ["A.app"])
            == ["A is open. Homebrew closes it for the update and opens the new version. Save what you are doing first."])
        #expect(plan.warnings(openApps: ["B.app", "C.app"]) == ["B is open. Save what you are doing and close it first."])
    }

    // MARK: Afterwards

    private func report(_ outcome: BrewOutcome, _ lines: String..., now: String??) -> JobReport {
        var output = BrewOutput()
        output.lines = lines
        return JobReport(updating: "A", BrewResult(outcome: outcome, output: output), old: "1.0", versionNow: now)
    }

    @Test func whatIsThereNowCounts() {
        #expect(report(.succeeded, "done", now: "2.0") == JobReport("A is updated from 1.0 to 2.0."))
        #expect(report(.succeeded, "done", now: "1.0").message.contains("that isn't so"))
        #expect(report(.succeeded, "Warning: a 1.0 already installed", now: "1.0").message
            == "Homebrew found nothing newer after all. A is still at version 1.0.")
        #expect(report(.failed(exitCode: 1), "Error: odd", now: "2.0").message
            == "A is updated from 1.0 to 2.0. But not everything went well. Homebrew says: “odd”.")
        #expect(report(.failed(exitCode: 1), "Error: odd", now: .some(nil)).message
            == "Homebrew says: “odd”. A isn't among what is installed any more.")
        #expect(report(.failed(exitCode: 1), "Error: odd", now: .none).message.hasSuffix("couldn't check which version of A is here now."))
        #expect(report(.cancelled, "==> Done", now: "2.0").message.hasPrefix("A is updated"))
        #expect(report(.cancelled, now: "1.0").message == "It wasn't started. A is still at version 1.0.")
        #expect(report(.cancelled, "==> Downloading x", now: "1.0") == JobReport("It was stopped halfway. A is still at version 1.0."))
    }

    @Test func progressInWords() {
        func text(_ total: Int, _ updated: Int, _ failed: Int, _ notStarted: Int, stopping: Bool = false) -> String {
            UpdateProgress(total: total, updated: updated, failed: failed, notStarted: notStarted, isStopping: stopping).text
        }
        #expect(text(1, 0, 0, 0) == "Updating…")
        #expect(text(12, 2, 1, 0) == "Updating 4 of 12…")
        #expect(text(12, 2, 1, 4, stopping: true) == "Stopping…")
        #expect(text(12, 8, 1, 3, stopping: true) == "8 updated, 1 didn't work, 3 not started")
    }
}
