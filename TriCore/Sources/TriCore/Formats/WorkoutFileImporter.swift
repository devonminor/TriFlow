import Foundation

/// Unified structured cycling workout file importer supporting:
/// - Zwift XML (`.zwo`)
/// - TrainingPeaks / TrainerRoad / Intervals.icu ERG (`.erg` — absolute watts + `[COURSE TEXT]` cues)
/// - TrainingPeaks / Intervals.icu MRC (`.mrc` — % FTP + `[COURSE TEXT]` cues)
/// - Native TriFlow JSON (`.json`)
public enum WorkoutFileImporter {
    public enum ImportError: Error, LocalizedError {
        case unsupportedOrEmpty
        case invalidCourseData

        public var errorDescription: String? {
            switch self {
            case .unsupportedOrEmpty:
                return "Could not read this workout file. Supported formats: .zwo, .erg, .mrc, and .json."
            case .invalidCourseData:
                return "Workout file did not contain any valid time/power steps."
            }
        }
    }

    /// Parses raw file bytes using filename extension and content sniffing.
    public static func importWorkout(
        data: Data,
        fileName: String,
        athleteFTPWatts: Int = 220
    ) throws -> StructuredWorkout {
        let ext = URL(fileURLWithPath: fileName).pathExtension.lowercased()
        let fallbackTitle = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else { throw ImportError.unsupportedOrEmpty }

        // 1) JSON
        if ext == "json" || trimmed.hasPrefix("{") {
            if let decoded = try? JSONDecoder().decode(StructuredWorkout.self, from: data) {
                return decoded
            }
        }

        // 2) Zwift XML (.zwo / .xml)
        if ext == "zwo" || ext == "xml" || trimmed.hasPrefix("<") {
            return try ZWOParser.parse(data: data)
        }

        // 3) TrainingPeaks / TrainerRoad / Intervals.icu .erg / .mrc
        if ext == "erg" || ext == "mrc" || trimmed.uppercased().contains("[COURSE DATA]") {
            return try parseERGMrc(
                text: trimmed,
                fallbackTitle: fallbackTitle.isEmpty ? "Imported Workout" : fallbackTitle,
                defaultIsPercent: ext == "mrc",
                athleteFTPWatts: max(50, athleteFTPWatts)
            )
        }

        throw ImportError.unsupportedOrEmpty
    }

    /// Parses standard `.erg` (`MINUTES WATTS`) and `.mrc` (`MINUTES PERCENT`) structured cycling workout files,
    /// including `[COURSE HEADER]`, `[COURSE DATA]` steady/ramp pairs, and `[COURSE TEXT]` on-screen prompts.
    public static func parseERGMrc(
        text: String,
        fallbackTitle: String,
        defaultIsPercent: Bool,
        athleteFTPWatts: Int
    ) throws -> StructuredWorkout {
        var title = fallbackTitle
        var description = ""
        var fileFTP: Int?
        var isPercent = defaultIsPercent

        enum Section { case none, header, data, text }
        var section: Section = .none

        var points: [(minutes: Double, value: Double)] = []
        var textCues: [(seconds: TimeInterval, message: String)] = []

        let lines = text.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }

            let upper = line.uppercased()
            if upper == "[COURSE HEADER]" { section = .header; continue }
            if upper == "[END COURSE HEADER]" { section = .none; continue }
            if upper == "[COURSE DATA]" { section = .data; continue }
            if upper == "[END COURSE DATA]" { section = .none; continue }
            if upper == "[COURSE TEXT]" { section = .text; continue }
            if upper == "[END COURSE TEXT]" { section = .none; continue }

            switch section {
            case .header:
                if upper.contains("MINUTES") && upper.contains("PERCENT") {
                    isPercent = true
                } else if upper.contains("MINUTES") && upper.contains("WATTS") {
                    isPercent = false
                } else if let eqIdx = line.firstIndex(of: "=") {
                    let key = line[..<eqIdx].trimmingCharacters(in: .whitespaces).uppercased()
                    let val = line[line.index(after: eqIdx)...].trimmingCharacters(in: .whitespaces)
                    if key == "FILE NAME", !val.isEmpty {
                        title = URL(fileURLWithPath: val).deletingPathExtension().lastPathComponent
                    } else if key == "DESCRIPTION", !val.isEmpty {
                        description = val
                    } else if key == "FTP", let parsedFTP = Double(val), parsedFTP >= 50 {
                        fileFTP = Int(parsedFTP.rounded())
                    }
                }
            case .data:
                let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                if parts.count >= 2, let minVal = Double(parts[0]), let pwrVal = Double(parts[1]) {
                    points.append((minVal, pwrVal))
                }
            case .text:
                // Standard format: <seconds>\t<message>\t<duration>
                let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
                if parts.count >= 2, let sec = Double(parts[0].trimmingCharacters(in: .whitespaces)) {
                    let msg = parts[1].trimmingCharacters(in: .whitespaces)
                    if !msg.isEmpty {
                        textCues.append((sec, msg))
                    }
                }
            case .none:
                break
            }
        }

        guard points.count >= 2 else { throw ImportError.invalidCourseData }

        let referenceFTP = Double(fileFTP ?? athleteFTPWatts)
        var steps: [WorkoutStep] = []
        var stepCounter = 1

        for i in 0..<(points.count - 1) {
            let p0 = points[i]
            let p1 = points[i + 1]
            let durationSec = (p1.minutes - p0.minutes) * 60.0
            if durationSec < 1.0 { continue } // instant step boundary

            let startFrac: Double
            let endFrac: Double
            if isPercent {
                startFrac = max(0.25, p0.value / 100.0)
                endFrac = max(0.25, p1.value / 100.0)
            } else {
                startFrac = max(0.25, p0.value / referenceFTP)
                endFrac = max(0.25, p1.value / referenceFTP)
            }

            let isRamp = abs(endFrac - startFrac) > 0.02
            let kind: WorkoutStep.Kind
            let stepName: String
            if i == 0 && isRamp && endFrac > startFrac {
                kind = .warmup
                stepName = "Warmup"
            } else if i == points.count - 2 && isRamp && endFrac < startFrac {
                kind = .cooldown
                stepName = "Cooldown"
            } else if isRamp {
                kind = .ramp
                stepName = "Ramp \(stepCounter)"
            } else if startFrac >= 0.88 {
                kind = .intervalOn
                stepName = "Work \(stepCounter)"
            } else if startFrac <= 0.60 {
                kind = .intervalOff
                stepName = "Recovery \(stepCounter)"
            } else {
                kind = .steady
                stepName = "Steady \(stepCounter)"
            }

            // Attach any [COURSE TEXT] cues falling inside this step's time span
            let stepStartSec = p0.minutes * 60.0
            let stepEndSec = p1.minutes * 60.0
            let matchedCues = textCues
                .filter { $0.seconds >= stepStartSec && $0.seconds < stepEndSec }
                .map { WorkoutStep.TextCue(timeOffsetSeconds: $0.seconds - stepStartSec, message: $0.message) }

            let fixedW: Int? = (!isPercent && !isRamp && fileFTP == nil) ? Int(p0.value.rounded()) : nil

            steps.append(
                WorkoutStep(
                    kind: kind,
                    name: stepName,
                    durationSeconds: durationSec,
                    startPowerFractionFTP: startFrac,
                    endPowerFractionFTP: endFrac,
                    fixedWatts: fixedW,
                    textCues: matchedCues
                )
            )
            stepCounter += 1
        }

        guard !steps.isEmpty else { throw ImportError.invalidCourseData }

        return StructuredWorkout(
            title: title,
            author: isPercent ? "Imported .mrc" : "Imported .erg",
            description: description.isEmpty ? "Imported structured cycling workout (\(steps.count) steps)" : description,
            tags: ["Imported", isPercent ? "MRC" : "ERG"],
            steps: steps
        )
    }
}
