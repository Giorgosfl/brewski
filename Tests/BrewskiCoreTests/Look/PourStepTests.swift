import Testing

@testable import BrewskiCore

@Suite struct PourStepTests {
    private let titles = ["Download", "Install", "Finish up"]

    @Test(arguments: [
        (nil, false, [.waiting, .waiting, .waiting], "Not started yet"),
        (0, false, [.underWay, .waiting, .waiting], "Step 1 of 3, Download"),
        (1, false, [.done, .underWay, .waiting], "Step 2 of 3, Install"),
        (1, true, [.done, .stopped, .waiting], "Stopped at step 2 of 3, Install"),
        (3, false, [.done, .done, .done], "Done"),
    ] as [(Int?, Bool, [PourStep.State], String)])
    func fillsStepByStep(position: Int?, isStopped: Bool, states: [PourStep.State], summary: String) {
        let steps = PourStep.steps(titles, at: position, isStopped: isStopped)
        #expect(steps.map(\.title) == titles)
        #expect(steps.map(\.state) == states)
        #expect(PourStep.summary(of: steps) == summary)
    }

    @Test func nothingToDoSaysNothing() {
        #expect(PourStep.steps([], at: 0).isEmpty)
        #expect(PourStep.summary(of: []).isEmpty)
    }
}
