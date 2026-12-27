import Testing

@testable import BrewskiCore

@Suite struct OutputAssemblerTests {
    private func assemble(_ pieces: [[UInt8]], limits: OutputAssembler.Limits = .init(), finish: Bool = true) -> BrewOutput {
        var assembler = OutputAssembler(limits: limits)
        for piece in pieces { piece.withUnsafeBytes { assembler.append($0) } }
        if finish { assembler.finish() }
        return assembler.snapshot
    }

    private func assemble(_ text: String...) -> BrewOutput { assemble(text.map { Array($0.utf8) }) }

    @Test func joinsPartialLines() {
        #expect(assemble("==> Pou", "ring fire", "fox\n==> Do", "ne\n").lines == ["==> Pouring firefox", "==> Done"])
    }

    @Test func keepsEmptyLinesAndALastLineWithoutAnEnding() {
        #expect(assemble("one\n\nthree").lines == ["one", "", "three"])
        #expect(assemble("").isEmpty)
    }

    @Test func showsTheUnfinishedLine() {
        let output = assemble([Array("done\nbusy".utf8)], finish: false)
        #expect(output.lines == ["done"])
        #expect(output.unfinishedLine == "busy")
        #expect(output.lastLine == "busy")
        #expect(output.text == "done\nbusy")
    }

    @Test func aCarriageReturnRewritesTheLine() {
        #expect(assemble("# 10%\r## 20%\r", "### 30%\nnext\n").lines == ["### 30%", "next"])
        // Nothing after it: the text is still there, as in a terminal.
        #expect(assemble("100%\r").lines == ["100%"])
    }

    @Test func windowsLineEndingsAreOrdinaryOnes() {
        #expect(assemble("one\r", "\ntwo\r\n").lines == ["one", "two"])
    }

    /// Cuts the same text at every possible place, and into single bytes.
    @Test func whereAReadEndsMakesNoDifference() {
        let text = "✔︎ Zoë 🍺👩‍💻\n\u{1B}[1;32m==>\u{1B}[0m grün\n\u{1B}]0;title\u{7}10%\r20%\n日本\n"
        let expected = ["✔︎ Zoë 🍺👩‍💻", "==> grün", "20%", "日本"]
        let bytes = Array(text.utf8)
        #expect(assemble([bytes]).lines == expected)
        #expect(assemble(bytes.map { [$0] }).lines == expected)
        for cut in 1..<bytes.count {
            #expect(assemble([Array(bytes[..<cut]), Array(bytes[cut...])]).lines == expected, "cut at \(cut)")
        }
    }

    @Test func anIncompleteCharacterIsNotShownYet() {
        let beer = Array("a🍺".utf8)
        for count in 2..<beer.count {
            #expect(assemble([Array(beer[..<count])], finish: false).unfinishedLine == "a")
        }
        #expect(assemble([beer], finish: false).unfinishedLine == "a🍺")
    }

    @Test func bytesThatAreNotTextDoNoHarm() {
        #expect(assemble([[0x61, 0xFF, 0xC3, 0x0A, 0x62, 0x0A]]).lines == ["a\u{FFFD}\u{FFFD}", "b"])
    }

    @Test func aBrokenCodeDoesNotSwallowTheNextLine() {
        #expect(assemble("a\u{1B}[12\nb\u{1B}]x\nc\n").lines == ["a", "b", "c"])
    }

    @Test func dropsTheOldestLines() {
        let limits = OutputAssembler.Limits(lines: 100, bytes: 1_000_000, bytesPerLine: 4096)
        let output = assemble((1...1000).map { Array("line \($0)\n".utf8) }, limits: limits)
        #expect((100...125).contains(output.lines.count))
        #expect(output.omittedLineCount + output.lines.count == 1000)
        #expect(output.lines.first == "line \(output.omittedLineCount + 1)")
        #expect(output.lines.last == "line 1000")
    }

    @Test func limitsTheAmountOfTextToo() {
        let limits = OutputAssembler.Limits(lines: 10_000, bytes: 10_000, bytesPerLine: 4096)
        let output = assemble((1...1000).map { _ in Array((String(repeating: "x", count: 99) + "\n").utf8) }, limits: limits)
        #expect(output.text.utf8.count <= 13_000)
        #expect(output.lines.count >= 100)
        #expect(output.omittedLineCount + output.lines.count == 1000)
    }

    @Test func continuesAVeryLongLineOnTheNext() {
        let limits = OutputAssembler.Limits(lines: 100, bytes: 1_000_000, bytesPerLine: 10)
        let output = assemble([Array(String(repeating: "é", count: 12).utf8)], limits: limits)
        #expect(output.lines == ["ééééé", "ééééé", "éé"])
        #expect(assemble([Array("0123456789\nab\n".utf8)], limits: limits).lines == ["0123456789", "ab"])
    }

    @Test func theRevisionTellsWhetherAnythingChanged() {
        var assembler = OutputAssembler()
        let before = assembler.snapshot.revision
        #expect(assembler.snapshot.revision == before)
        Array("a".utf8).withUnsafeBytes { assembler.append($0) }
        #expect(assembler.snapshot.revision != before)
    }
}
