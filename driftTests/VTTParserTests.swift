import Foundation
import Testing

@testable import drift

struct VTTParserTests {

    @Test func parsesBasicCues() {
        let raw = """
        WEBVTT

        00:00:01.000 --> 00:00:02.000
        Hello world

        00:00:03.500 --> 00:00:04.250
        Second line
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 2)
        #expect(cues[0].start == 1.0)
        #expect(cues[0].end == 2.0)
        #expect(cues[0].text == "Hello world")
        #expect(cues[1].start == 3.5)
        #expect(cues[1].end == 4.25)
        #expect(cues[1].text == "Second line")
    }

    @Test func parsesMinutesSecondsTimestamps() {
        let raw = """
        00:01.000 --> 00:02.000
        Short timestamps
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].start == 1.0)
        #expect(cues[0].end == 2.0)
    }

    @Test func stripsInlineTags() {
        let raw = """
        00:00:01.000 --> 00:00:02.000
        <b>Bold</b> and <c.colorClass>colored</c> and <v Speaker>voice</v>
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Bold and colored and voice")
    }

    @Test func stripsKaraokeTimestampTags() {
        let raw = """
        00:00:01.000 --> 00:00:02.000
        <00:00:01.000>Hello <00:00:01.500>world
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Hello world")
    }

    @Test func decodesHTMLEntities() {
        let raw = """
        00:00:01.000 --> 00:00:02.000
        A &lt;tag&gt; &amp; nbsp &nbsp; entity
        """
        let cues = VTTParser.parse(raw)
        #expect(cues[0].text == "A <tag> & nbsp \u{00a0} entity")
    }

    @Test func ignoresNotesAndBlankLines() {
        let raw = """
        WEBVTT
        NOTE this is a note

        00:00:01.000 --> 00:00:02.000
        Visible

        NOTE another note
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Visible")
    }

    @Test func joinsMultiLineCueText() {
        let raw = """
        00:00:01.000 --> 00:00:02.000
        Line one
        Line two
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Line one\nLine two")
    }

    @Test func parsesFinalCueWithoutTrailingNewline() {
        let raw = """
        00:00:01.000 --> 00:00:02.000
        Last cue
        """
        let cues = VTTParser.parse(raw)
        #expect(cues.count == 1)
        #expect(cues[0].text == "Last cue")
    }

    @Test func handlesEmptyInput() {
        #expect(VTTParser.parse("").isEmpty)
        #expect(VTTParser.parse("WEBVTT\n").isEmpty)
    }
}
