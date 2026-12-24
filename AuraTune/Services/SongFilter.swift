import Foundation

/// Decides which catalogue results may be suggested, and how their titles read.
enum SongFilter {
    /// Karaoke and tribute recordings, children's compilations, altered-speed
    /// uploads and stock audio turn up in every catalogue search.
    private static let unwantedPhrases = [
        "karaoke", "tribute to", "tribute band", "made famous by", "originally performed by",
        "in the style of", "sound alike", "soundalike",
        "cocuk sarkisi", "cocuk sarkilari", "bebek sarkisi", "bebek sarkilari", "cocuklar icin",
        "nursery rhyme", "nursery rhymes", "kids songs", "songs for kids", "kidz bop", "cocomelon",
        "baby sleep", "sleep sounds", "white noise",
        "sped up", "speed up", "slowed", "nightcore", "8d audio",
        "royalty free", "no copyright", "background music", "fon muzigi",
        "ringtone", "zil sesi", "podcast", "muzik ai", "ai cover"
    ]

    private static let seasonalPhrases = ["christmas", "xmas", "santa claus", "santa baby", "jingle"]

    /// Words that, next to a title, mark another version of the song.
    private static let versionWords = [
        "live", "canli", "remix", "rmx", "instrumental", "enstrumantal", "enstrumental", "acapella",
        "a cappella",
        "demo", "mixed", "mix cut", "club mix", "megamix", "skit", "interlude", "commentary",
        "workout", "fitness", "cover"
    ]

    /// Words that, next to a title, only describe the release.
    private static let editionWords = [
        "remaster", "remastered", "version", "versiyon", "versiyonu", "edit", "mono", "stereo", "single",
        "original mix", "extended mix", "extended", "deluxe", "bonus track", "soundtrack"
    ]

    private static let creditWords: Set<String> = ["feat", "ft", "featuring", "with", "from"]
    private static let fragments: Set<String> = [
        "intro", "outro", "skit", "interlude", "prologue", "epilogue"
    ]

    // MARK: - Rules

    static func isRealRecording(title: String, artist: String, album: String? = nil) -> Bool {
        let text = words([title, artist, album ?? ""].joined(separator: " | "))
        return !unwantedPhrases.contains { contains($0, in: text) }
    }

    /// Christmas records crowd every genre in December and please few in June.
    static func isSeasonal(title: String, album: String? = nil) -> Bool {
        let text = words("\(title) | \(album ?? "")")
        return seasonalPhrases.contains { contains($0, in: text) }
    }

    /// False for live cuts, remixes, intros and the like. Only notes next to
    /// the title count, so "Live Forever" is still a song.
    static func isOriginalVersion(_ title: String) -> Bool {
        let base = words(displayTitle(title)).split(separator: " ").map(String.init)
        if let first = base.first, let last = base.last,
           fragments.contains(first) || fragments.contains(last) {
            return false
        }
        return !notes(in: title).contains { note in
            let text = words(note)
            // "Terrace Mix" is somebody's remix; "Original Mix" is the song itself.
            let isRemix = text.hasSuffix(" mix") && text != "original mix" && text != "extended mix"
            return isRemix || versionWords.contains { contains($0, in: text) }
        }
    }

    /// Whether what stands around a title, as plain words, speaks of a live
    /// cut, a remix, karaoke or an altered copy.
    static func marksAnotherVersion(_ text: String) -> Bool {
        (versionWords + unwantedPhrases).contains { contains($0, in: text) }
    }

    /// The title without credits and edition notes: "Virtual Insanity -
    /// Remastered 2013" is "Virtual Insanity". Brackets that belong to the
    /// name, as in "Doo Wop (That Thing)", stay.
    static func displayTitle(_ title: String) -> String {
        var value = title

        for note in notes(in: title) where isEditionOrCredit(note) {
            for wrapped in ["(\(note))", "[\(note)]", " - \(note)", " – \(note)"] {
                value = value.replacingOccurrences(of: wrapped, with: " ")
            }
        }

        value = value
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? title : value
    }

    /// Identifies a song across releases, spellings and guest credits.
    static func matchKey(title: String, artist: String) -> String {
        "\(words(displayTitle(title)))|\(artistKey(artist))"
    }

    /// Identifies the lead artist, whatever the spelling and guests.
    static func artistKey(_ artist: String) -> String {
        words(leadArtist(artist))
    }

    /// The app speaks Turkish and English, so names have to be in Latin letters.
    static func isLatin(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { scalar in
            !scalar.properties.isAlphabetic
                || scalar.value < 0x02B0
                || (0x1E00...0x1EFF).contains(scalar.value)
        }
    }

    // MARK: - Text

    /// Lowercased words without accents or punctuation.
    static func words(_ value: String) -> String {
        let folded = value
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "İ", with: "i")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        let cleaned = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(cleaned).split(separator: " ").joined(separator: " ")
    }

    /// The first name in a list of artists.
    static func leadArtist(_ artist: String) -> String {
        var value = artist
        for separator in [",", ";", " feat. ", " feat ", " ft. ", " ft "] {
            if let range = value.range(of: separator, options: .caseInsensitive) {
                value = String(value[..<range.lowerBound])
            }
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? artist : trimmed
    }

    /// Looks for whole words: "can" is not in "tarkan".
    static func contains(_ phrase: String, in text: String) -> Bool {
        " \(text) ".contains(" \(phrase) ")
    }

    /// What stands next to the title: bracketed parts and the part after a dash.
    private static func notes(in title: String) -> [String] {
        var found: [String] = []

        if let brackets = try? NSRegularExpression(pattern: "[\\(\\[]([^\\)\\]]+)[\\)\\]]") {
            let range = NSRange(title.startIndex..., in: title)
            for match in brackets.matches(in: title, range: range) {
                if let part = Range(match.range(at: 1), in: title) { found.append(String(title[part])) }
            }
        }

        for dash in [" - ", " – "] {
            if let range = title.range(of: dash) { found.append(String(title[range.upperBound...])) }
        }
        return found
    }

    private static func isEditionOrCredit(_ note: String) -> Bool {
        let text = words(note)
        // Re-recordings that carry the artist's name are releases of their own.
        if contains("taylor s version", in: text) { return false }
        if let first = text.split(separator: " ").first, creditWords.contains(String(first)) { return true }
        return editionWords.contains { contains($0, in: text) }
    }
}
