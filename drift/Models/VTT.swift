import Foundation

struct VTTCue: Identifiable {
    let id: String
    let start: Double
    let end: Double
    let text: String
}

enum VTTParser {
    static func parse(_ raw: String) -> [VTTCue] {
        var cues: [VTTCue] = []
        let lines = raw.components(separatedBy: .newlines)
        var currentStart: Double = 0
        var currentEnd: Double = 0
        var currentText: [String] = []
        var inCue = false

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed == "WEBVTT" || trimmed.hasPrefix("NOTE") || trimmed.isEmpty {
                if inCue, !currentText.isEmpty {
                    cues.append(VTTCue(id: "\(currentStart)-\(currentEnd)", start: currentStart, end: currentEnd, text: currentText.joined(separator: "\n")))
                    currentText = []
                    inCue = false
                }
                continue
            }

            if trimmed.contains("-->") {
                if inCue, !currentText.isEmpty {
                    cues.append(VTTCue(id: "\(currentStart)-\(currentEnd)", start: currentStart, end: currentEnd, text: currentText.joined(separator: "\n")))
                    currentText = []
                }
                let parts = trimmed.components(separatedBy: "-->")
                if parts.count == 2 {
                    currentStart = parseTimestamp(parts[0].trimmingCharacters(in: .whitespaces))
                    let endStr = parts[1].trimmingCharacters(in: .whitespaces).components(separatedBy: .whitespaces).first ?? parts[1]
                    currentEnd = parseTimestamp(endStr.trimmingCharacters(in: .whitespaces))
                    inCue = true
                }
                continue
            }

            if inCue {
                // Strip all inline VTT markup before decoding entities: styling/class/voice tags
                // (<b>, <c.className>, <v Speaker>) and, notably, the per-word karaoke-style
                // timestamp tags auto-generated captions embed mid-cue (e.g. <00:22:24.720>),
                // which don't start with a letter and were previously left behind as visible text.
                // Decoding entities afterward keeps an escaped &lt;/&gt; in real caption text from
                // turning into a literal angle bracket that then gets mistaken for a tag.
                currentText.append(trimmed
                    .replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">")
                    .replacingOccurrences(of: "&nbsp;", with: "\u{00a0}")
                )
            }
        }

        if inCue, !currentText.isEmpty {
            cues.append(VTTCue(id: "\(currentStart)-\(currentEnd)", start: currentStart, end: currentEnd, text: currentText.joined(separator: "\n")))
        }

        return cues
    }

    private static func parseTimestamp(_ raw: String) -> Double {
        let cleaned = raw.trimmingCharacters(in: .whitespaces)
        let parts = cleaned.components(separatedBy: ":")
        switch parts.count {
        case 3:
            let h = Double(parts[0]) ?? 0
            let m = Double(parts[1]) ?? 0
            let s = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
            return h * 3600 + m * 60 + s
        case 2:
            let m = Double(parts[0]) ?? 0
            let s = Double(parts[1].replacingOccurrences(of: ",", with: ".")) ?? 0
            return m * 60 + s
        default:
            return 0
        }
    }
}
