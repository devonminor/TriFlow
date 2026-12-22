import Foundation

/// Parses and exports standard Zwift `.zwo` XML workout files.
public enum ZWOParser {
    public enum ParseError: Error, LocalizedError {
        case invalidUTF8
        case malformedXML(String)
        case emptyWorkout

        public var errorDescription: String? {
            switch self {
            case .invalidUTF8: return "Could not read .zwo file text."
            case .malformedXML(let msg): return "Invalid .zwo XML: \(msg)"
            case .emptyWorkout: return "No workout intervals found in .zwo file."
            }
        }
    }

    public static func parse(data: Data) throws -> StructuredWorkout {
        let delegate = ZWOXMLDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else {
            throw ParseError.malformedXML(parser.parserError?.localizedDescription ?? "Unknown XML error")
        }
        guard !delegate.steps.isEmpty else {
            throw ParseError.emptyWorkout
        }
        return StructuredWorkout(
            title: delegate.title.isEmpty ? "Imported ZWO Workout" : delegate.title,
            author: delegate.author.isEmpty ? "Imported" : delegate.author,
            description: delegate.workoutDescription,
            tags: delegate.tags,
            steps: delegate.steps
        )
    }

    public static func parse(xmlString: String) throws -> StructuredWorkout {
        guard let data = xmlString.data(using: .utf8) else {
            throw ParseError.invalidUTF8
        }
        return try parse(data: data)
    }

    /// Exports any TriFlow `StructuredWorkout` back into a clean `.zwo` file compatible with Zwift & zwo-trainer.
    public static func exportXML(workout: StructuredWorkout, ftpWatts: Int) -> String {
        var lines: [String] = []
        lines.append(#"<?xml version="1.0" encoding="UTF-8"?>"#)
        lines.append("<workout_file>")
        lines.append("  <author>\(escapeXML(workout.author))</author>")
        lines.append("  <name>\(escapeXML(workout.title))</name>")
        lines.append("  <description>\(escapeXML(workout.description))</description>")
        lines.append("  <sportType>bike</sportType>")
        if !workout.tags.isEmpty {
            lines.append("  <tags>")
            for tag in workout.tags {
                lines.append(#"    <tag name="\#(escapeXML(tag))"/>"#)
            }
            lines.append("  </tags>")
        }
        lines.append("  <workout>")
        let safeFTP = max(50.0, Double(ftpWatts))
        for step in workout.steps {
            let dur = Int(step.durationSeconds.rounded())
            let cadAttr = step.targetCadenceRPM.map { #" Cadence="\#($0)""# } ?? ""
            let startFrac = step.startPowerFractionFTP ?? step.fixedWatts.map { Double($0) / safeFTP } ?? 0.65
            let endFrac = step.endPowerFractionFTP ?? startFrac
            switch step.kind {
            case .warmup:
                lines.append(String(format: #"    <Warmup Duration="%d" PowerLow="%.3f" PowerHigh="%.3f"%@/>"#, dur, startFrac, endFrac, cadAttr))
            case .cooldown:
                lines.append(String(format: #"    <Cooldown Duration="%d" PowerLow="%.3f" PowerHigh="%.3f"%@/>"#, dur, startFrac, endFrac, cadAttr))
            case .ramp:
                lines.append(String(format: #"    <Ramp Duration="%d" PowerLow="%.3f" PowerHigh="%.3f"%@/>"#, dur, startFrac, endFrac, cadAttr))
            case .freeRide:
                lines.append(String(format: #"    <FreeRide Duration="%d"%@/>"#, dur, cadAttr))
            case .steady, .intervalOn, .intervalOff:
                lines.append(String(format: #"    <SteadyState Duration="%d" Power="%.3f"%@/>"#, dur, startFrac, cadAttr))
            }
        }
        lines.append("  </workout>")
        lines.append("</workout_file>")
        return lines.joined(separator: "\n")
    }

    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private final class ZWOXMLDelegate: NSObject, XMLParserDelegate {
    var title = ""
    var author = ""
    var workoutDescription = ""
    var tags: [String] = []
    var steps: [WorkoutStep] = []

    private var currentElement = ""
    private var currentText = ""
    private var activeStepCues: [WorkoutStep.TextCue] = []
    private var lastStepIndexRange: Range<Int>?

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        currentText = ""

        let lower = elementName.lowercased()
        switch lower {
        case "tag":
            if let name = attributeDict["name"], !name.isEmpty {
                tags.append(name)
            }

        case "warmup":
            let dur = parseDouble(attributeDict, "Duration") ?? 300
            let low = parseDouble(attributeDict, "PowerLow") ?? 0.45
            let high = parseDouble(attributeDict, "PowerHigh") ?? 0.75
            let cad = parseInt(attributeDict, "Cadence")
            let idx = steps.count
            steps.append(WorkoutStep(kind: .warmup, name: "Warm-up", durationSeconds: dur, startPowerFractionFTP: low, endPowerFractionFTP: high, targetCadenceRPM: cad))
            lastStepIndexRange = idx..<(idx + 1)

        case "cooldown":
            let dur = parseDouble(attributeDict, "Duration") ?? 300
            let low = parseDouble(attributeDict, "PowerLow") ?? 0.65
            let high = parseDouble(attributeDict, "PowerHigh") ?? 0.45
            let cad = parseInt(attributeDict, "Cadence")
            let idx = steps.count
            steps.append(WorkoutStep(kind: .cooldown, name: "Cool-down", durationSeconds: dur, startPowerFractionFTP: low, endPowerFractionFTP: high, targetCadenceRPM: cad))
            lastStepIndexRange = idx..<(idx + 1)

        case "ramp":
            let dur = parseDouble(attributeDict, "Duration") ?? 300
            let low = parseDouble(attributeDict, "PowerLow") ?? 0.60
            let high = parseDouble(attributeDict, "PowerHigh") ?? 0.90
            let cad = parseInt(attributeDict, "Cadence")
            let idx = steps.count
            steps.append(WorkoutStep(kind: .ramp, name: "Ramp", durationSeconds: dur, startPowerFractionFTP: low, endPowerFractionFTP: high, targetCadenceRPM: cad))
            lastStepIndexRange = idx..<(idx + 1)

        case "steadystate":
            let dur = parseDouble(attributeDict, "Duration") ?? 300
            let power = parseDouble(attributeDict, "Power") ?? 0.70
            let cad = parseInt(attributeDict, "Cadence")
            let idx = steps.count
            steps.append(WorkoutStep(kind: .steady, name: "Steady \(Int((power * 100).rounded()))%", durationSeconds: dur, startPowerFractionFTP: power, targetCadenceRPM: cad))
            lastStepIndexRange = idx..<(idx + 1)

        case "freeride":
            let dur = parseDouble(attributeDict, "Duration") ?? 300
            let cad = parseInt(attributeDict, "Cadence")
            let idx = steps.count
            steps.append(WorkoutStep(kind: .freeRide, name: "Free Ride", durationSeconds: dur, targetCadenceRPM: cad))
            lastStepIndexRange = idx..<(idx + 1)

        case "intervalst":
            let repeatCount = max(1, parseInt(attributeDict, "Repeat") ?? 1)
            let onDur = parseDouble(attributeDict, "OnDuration") ?? 60
            let offDur = parseDouble(attributeDict, "OffDuration") ?? 60
            let onPower = parseDouble(attributeDict, "OnPower") ?? 1.0
            let offPower = parseDouble(attributeDict, "OffPower") ?? 0.55
            let onCad = parseInt(attributeDict, "Cadence")
            let offCad = parseInt(attributeDict, "CadenceResting")
            let startIdx = steps.count
            for i in 1...repeatCount {
                steps.append(WorkoutStep(kind: .intervalOn, name: "Interval \(i)/\(repeatCount)", durationSeconds: onDur, startPowerFractionFTP: onPower, targetCadenceRPM: onCad))
                steps.append(WorkoutStep(kind: .intervalOff, name: "Recovery \(i)/\(repeatCount)", durationSeconds: offDur, startPowerFractionFTP: offPower, targetCadenceRPM: offCad))
            }
            lastStepIndexRange = startIdx..<steps.count

        case "textevent":
            let offset = parseDouble(attributeDict, "timeoffset") ?? 0
            if let message = attributeDict["message"], !message.isEmpty, let range = lastStepIndexRange, let first = range.first {
                steps[first].textCues.append(.init(timeOffsetSeconds: offset, message: message))
            }

        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName.lowercased() {
        case "name":
            if !trimmed.isEmpty { title = trimmed }
        case "author":
            if !trimmed.isEmpty { author = trimmed }
        case "description":
            if !trimmed.isEmpty { workoutDescription = trimmed }
        default:
            break
        }
        currentText = ""
    }

    private func parseDouble(_ dict: [String: String], _ key: String) -> Double? {
        if let val = dict[key] ?? dict.first(where: { $0.key.caseInsensitiveCompare(key) == .orderedSame })?.value {
            return Double(val)
        }
        return nil
    }

    private func parseInt(_ dict: [String: String], _ key: String) -> Int? {
        guard let d = parseDouble(dict, key) else { return nil }
        return Int(d.rounded())
    }
}
