import Foundation

/// The result of a read-only health check, parsed from what the module prints through
/// `fsck_fskit` ("crossmount: <severity> <code> <message>" lines and one summary line).
public struct HealthReport: Sendable, Equatable {
    public enum Severity: String, Sendable, Comparable {
        case info, warning, problem
        public static func < (a: Severity, b: Severity) -> Bool { a.rank < b.rank }
        var rank: Int { switch self { case .info: 0; case .warning: 1; case .problem: 2 } }
    }

    public struct Finding: Sendable, Equatable, Identifiable {
        public var id: String { "\(code)|\(message)" }
        public let severity: Severity
        public let code: String
        public let message: String

        public init(severity: Severity, code: String, message: String) {
            self.severity = severity
            self.code = code
            self.message = message
        }
    }

    public var findings: [Finding] = []
    public var directories: UInt64 = 0
    public var files: UInt64 = 0
    public var symlinks: UInt64 = 0
    public var bytes: UInt64 = 0
    public var complete = false
    public var hasSummary = false

    public init() {}

    public var problems: [Finding] { findings.filter { $0.severity == .problem } }
    public var warnings: [Finding] { findings.filter { $0.severity == .warning } }

    public enum Verdict: Sendable, Equatable {
        case healthy, warnings, problems, incomplete
    }

    public var verdict: Verdict {
        if !problems.isEmpty { return .problems }
        if !hasSummary || !complete { return .incomplete }
        return warnings.isEmpty ? .healthy : .warnings
    }

    public var headline: String {
        switch verdict {
        case .healthy: "No problems found"
        case .warnings: warnings.count == 1 ? "1 thing to look at" : "\(warnings.count) things to look at"
        case .problems: problems.count == 1 ? "1 problem found" : "\(problems.count) problems found"
        case .incomplete: "The check did not finish"
        }
    }

    /// Parses the full output of `fsck_fskit`. Lines that are not Crossmount's are ignored.
    public static func parse(_ output: String) -> HealthReport {
        var report = HealthReport()
        for rawLine in output.split(whereSeparator: \.isNewline) {
            guard let range = rawLine.range(of: "crossmount: ") else { continue }
            let line = rawLine[range.upperBound...]
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard let first = parts.first else { continue }
            if first == "summary" {
                report.hasSummary = true
                for pair in line.split(separator: " ").dropFirst() {
                    let kv = pair.split(separator: "=", maxSplits: 1)
                    guard kv.count == 2, let value = UInt64(kv[1]) else { continue }
                    switch kv[0] {
                    case "directories": report.directories = value
                    case "files": report.files = value
                    case "symlinks": report.symlinks = value
                    case "bytes": report.bytes = value
                    case "complete": report.complete = value != 0
                    default: break
                    }
                }
                continue
            }
            guard parts.count == 3, let severity = Severity(rawValue: String(first)) else { continue }
            report.findings.append(Finding(severity: severity, code: String(parts[1]), message: String(parts[2])))
        }
        report.findings.sort { $0.severity > $1.severity }
        return report
    }
}
