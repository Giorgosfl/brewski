import Foundation
import Testing

@testable import BrewskiCore

struct SecretTests {
    @Test func itCanBeUsedOnce() throws {
        let secret = try #require(Secret("hunter2"))
        #expect(secret.use { String(decoding: $0, as: UTF8.self) } == "hunter2")
        #expect(secret.use { $0.count } == nil)
    }

    @Test func itCanBeWiped() throws {
        let secret = try #require(Secret("hunter2"))
        #expect(!secret.isWiped)
        secret.erase()
        #expect(secret.isWiped)
        #expect(secret.use { $0.count } == nil)
    }

    @Test(arguments: ["", "two\nlines", "end\r", "a\0b", String(repeating: "x", count: 1_024)])
    func notEverythingIsAPassword(_ text: String) {
        #expect(Secret(text) == nil)
    }

    @Test func itDoesNotShowInAnyDescription() throws {
        let secret = try #require(Secret("hunter2"))
        var dumped = ""
        dump(["key": secret], to: &dumped)
        for text in ["\(secret)", String(describing: secret), String(reflecting: secret), "\([secret])", dumped] {
            #expect(!text.contains("hunter2"))
        }
    }
}

struct PasswordWordingTests {
    @Test func onlyWhatIsKnownIsSaid() {
        #expect(PasswordNeed.notKnown.text(account: .administrator) == nil)
        #expect(PasswordNeed.notKnown.text(account: .standard) == nil)
        #expect(PasswordNeed.certain.text(account: .administrator)
            == "This needs the admin password. Brewski asks for it when it is time.")
        #expect(PasswordNeed.probable.text(for: ["Zoom", "Keka"], account: .administrator)
            == "Zoom and Keka will probably need the admin password. Brewski asks for it when it is time.")
    }

    @Test func aStandardAccountIsToldBeforeItStarts() {
        #expect(PasswordNeed.certain.refusal(for: .standard) != nil)
        #expect(PasswordNeed.probable.refusal(for: .standard) == nil)
        #expect(PasswordNeed.certain.refusal(for: .administrator) == nil)
        // Someone else's password doesn't help, so nothing may suggest it does.
        let text = PasswordNeed.certain.text(account: .standard) ?? ""
        #expect(text.contains(BrewProblem.needsAdministrator.explanation))
        #expect(!text.contains("asks for it"))
    }

    @Test func theBoxNamesWhatNeedsIt() {
        let first = PasswordRequest(isRetry: false, question: "Password:").words(for: "Install Zoom", user: "Ada")
        #expect(first.title == "Zoom needs your Mac password to finish installing")
        #expect(first.label == "Your Mac password")
        #expect(first.hint == "It is the password you use to log in to this Mac as Ada.")
        #expect(first.problem == nil)
        let another = PasswordRequest(isRetry: false, isAnotherStep: true, question: "Password:")
        #expect(another.words(for: "Install Zoom", user: "Ada").explanation.hasPrefix("It is needed once more, for another step."))
        #expect(first.cancelling == "Cancel stops “Install Zoom”.")
        let second = PasswordRequest(isRetry: true, question: "Password:").words(for: "Install Zoom", user: "Ada")
        #expect(second.problem == "That password wasn't right. Try again.")
        let odd = PasswordRequest(isRetry: false, question: "PIN for card").words(for: "Install Zoom", user: "Ada")
        #expect(odd.explanation == "What is asked for: “PIN for card”")
        #expect(odd.label == "Answer")
        #expect(odd.title == "“Install Zoom” needs an answer" && odd.hint == nil)
    }

    @Test func noTechnicalWords() {
        let problems: [BrewProblem] = [.needsPassword, .needsAdministrator, .wrongPassword]
        let texts = problems.flatMap { [$0.explanation, $0.advice ?? ""] }
            + [PasswordNeed.certain, .probable].flatMap { need in
                [Account.administrator, .standard].compactMap { need.text(account: $0) }
            }
        for text in texts {
            #expect(!text.localizedCaseInsensitiveContains("sudo") && !text.localizedCaseInsensitiveContains("askpass"))
        }
    }

    @Test func everyoneIsOneOrTheOther() {
        // Whoever runs the tests. It only has to give an answer without asking anything.
        #expect([Account.administrator, .standard].contains(.current))
    }
}
