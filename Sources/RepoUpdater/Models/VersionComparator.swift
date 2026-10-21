import Foundation

enum VersionComparator {
    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        compare(candidate, installed) == .orderedDescending
    }

    static func compare(_ left: String, _ right: String) -> ComparisonResult? {
        guard let lhs = ParsedVersion(left), let rhs = ParsedVersion(right) else { return nil }
        let core = compareCore(lhs.core, rhs.core)
        guard core == .orderedSame else { return core }
        switch (lhs.suffix, rhs.suffix) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case (.some(let left), .some(let right)):
            let leftRank = prereleaseRank(left), rightRank = prereleaseRank(right)
            if leftRank != rightRank { return leftRank < rightRank ? .orderedAscending : .orderedDescending }
            return left.compare(right, options: [.numeric, .caseInsensitive])
        }
    }

    static func sameCore(_ left: String, _ right: String) -> Bool {
        guard let lhs = ParsedVersion(left), let rhs = ParsedVersion(right) else { return false }
        return compareCore(lhs.core, rhs.core) == .orderedSame
    }

    static func isPrerelease(_ value: String) -> Bool { ParsedVersion(value)?.suffix != nil }

    private static func compareCore(_ left: [String], _ right: [String]) -> ComparisonResult {
        for index in 0..<max(left.count, right.count) {
            let lhs = index < left.count ? left[index] : "0"
            let rhs = index < right.count ? right[index] : "0"
            let order = lhs.compare(rhs, options: .numeric)
            if order != .orderedSame { return order }
        }
        return .orderedSame
    }

    private static func prereleaseRank(_ suffix: String) -> Int {
        let label = suffix.prefix(while: \.isLetter).lowercased()
        switch label {
        case "dev", "snapshot": return 0
        case "alpha", "a": return 1
        case "beta", "b": return 2
        case "pre", "preview": return 3
        case "rc": return 4
        default: return 5
        }
    }

    private struct ParsedVersion {
        let core: [String]
        let suffix: String?

        init?(_ input: String) {
            let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
            let pattern = #"^[vV]?([0-9]+(?:\.[0-9]+)*)(?:[-._]?([a-zA-Z][0-9a-zA-Z.-]*))?(?:\+.*)?$"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
                  let coreRange = Range(match.range(at: 1), in: value) else { return nil }
            core = value[coreRange].split(separator: ".").map(String.init)
            suffix = Range(match.range(at: 2), in: value).map { String(value[$0]).lowercased() }
        }
    }
}
