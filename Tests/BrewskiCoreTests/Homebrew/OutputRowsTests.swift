import Testing

@testable import BrewskiCore

@Suite struct OutputRowsTests {
    @Test func breaksLongLinesAfterASpace() {
        #expect(OutputRows.split("a short line", columns: 20) == ["a short line"])
        #expect(OutputRows.split("Error: something went wrong", columns: 12) == ["Error: ", "something ", "went wrong"])
        #expect(OutputRows.split("https://example.com/x", columns: 10) == ["https://ex", "ample.com/", "x"])
        #expect(OutputRows.split("", columns: 10) == [""])
    }

    @Test func countsWideCharactersTwice() {
        #expect(OutputRows.split("日本日本日本", columns: 10) == ["日本日本日", "本"])
        #expect(OutputRows.split("ééééééééé", columns: 10) == ["ééééééééé"])
    }

    @Test func splittingLosesNothing() {
        let line = "one two  three-four-five-six-seven 🍺🍺 eight nine ten eleven   twelve"
        for columns in 10...80 {
            #expect(OutputRows.split(line, columns: columns).joined() == line)
        }
    }

    /// Following the output step by step has to give the same rows as looking at the end.
    @Test func followingGivesTheSameAsStartingOver() {
        var assembler = OutputAssembler(limits: .init(lines: 40, bytes: 100_000, bytesPerLine: 200))
        var following = OutputRows()
        var dropped = 0
        for step in 1...300 {
            let text = step % 3 == 0 ? "\r\(step)% of a line that is long enough to be split" : "line \(step)\npart \(step)"
            Array(text.utf8).withUnsafeBytes { assembler.append($0) }
            let columns = step < 200 ? 20 : 33
            dropped += following.show(assembler.snapshot, columns: columns)

            var fresh = OutputRows()
            fresh.show(assembler.snapshot, columns: columns)
            #expect(following.rows == fresh.rows, "step \(step)")
        }
        #expect(dropped > 0)
    }

    @Test func startsOverForAnotherOutput() {
        var rows = OutputRows()
        var long = BrewOutput()
        long.lines = ["a", "b", "c"]
        rows.show(long, columns: 20)
        var short = BrewOutput()
        short.lines = ["x"]
        rows.show(short, columns: 20)
        #expect(rows.rows == ["x"])
    }
}
