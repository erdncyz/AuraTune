import Foundation

/// Tells whether a search result is the song that was looked for.
enum SongMatch {
    enum Grade: Int {
        case none, partial, exact
    }

    /// How well a name fits the wanted one: equal, or one inside the other in
    /// whole words.
    static func grade(_ candidate: String, _ wanted: String) -> Grade {
        let candidate = SongFilter.words(candidate)
        let wanted = SongFilter.words(wanted)
        guard !candidate.isEmpty, !wanted.isEmpty else { return .none }

        if candidate.withoutSpaces == wanted.withoutSpaces { return .exact }
        guard min(candidate.count, wanted.count) >= 3 else { return .none }
        return SongFilter.contains(wanted, in: candidate) || SongFilter.contains(candidate, in: wanted)
            ? .partial
            : .none
    }

    /// The best grade any of the wanted names gets. A classical recording may
    /// be filed under its performer instead of its composer, so one will do.
    static func grade(_ candidate: String, anyOf wanted: [String]) -> Grade {
        wanted.map { grade(candidate, $0) }.max { $0.rawValue < $1.rawValue } ?? .none
    }

    /// True when neither is a live cut, remix or the like that the other is not.
    static func isSameVersion(_ title: String, _ other: String) -> Bool {
        SongFilter.words(SongFilter.displayTitle(title)).withoutSpaces
            == SongFilter.words(SongFilter.displayTitle(other)).withoutSpaces
    }

    /// Drops "(feat. …)", "[Remastered]" and " - 2011 Remaster" style suffixes.
    static func searchTitle(_ title: String) -> String {
        var value = title.replacingOccurrences(
            of: "\\s*[\\(\\[][^\\)\\]]*[\\)\\]]",
            with: "",
            options: .regularExpression
        )
        if let range = value.range(of: " - ") {
            value = String(value[..<range.lowerBound])
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title.trimmingCharacters(in: .whitespacesAndNewlines) : trimmed
    }

    /// The names in "Rema, Selena Gomez" or "Simon & Garfunkel", the first of
    /// which leads the search.
    static func artistNames(_ artist: String) -> [String] {
        var parts = [artist]
        for separator in [",", ";", " & ", " feat. ", " feat ", " ft. ", " ft ", " x ", " with "] {
            parts = parts.flatMap {
                $0.replacingOccurrences(of: separator, with: "\n", options: .caseInsensitive)
                    .components(separatedBy: "\n")
            }
        }
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

extension String {
    var withoutSpaces: String { replacingOccurrences(of: " ", with: "") }
}
