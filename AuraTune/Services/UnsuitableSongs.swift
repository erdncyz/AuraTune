import Foundation

/// Songs that are no way to start a day: about killing, hatred, sex or drugs.
/// This only keeps them from being suggested; it says nothing about the music.
enum UnsuitableSongs {
    private static let phrases = [
        "suicide", "intihar", "intihari", "rape", "holocaust", "ku klux", "orgasm", "porn", "porno",
        "sextape", "sex drugs", "cocaine", "kokain", "heroin", "weed", "overdose", "bitches",
        "serefsiz", "kanser", "katliam", "murders", "bloody murder", "to kill", "killed by", "kill me",
        "kill everybody", "legalize it"
    ]

    /// Titles that do not give the subject away, or only together with the artist.
    private static let songs: Set<String> = Set([
        ("Strange Fruit", "Billie Holiday"), ("Die, Die My Darling", "Misfits"),
        ("Goodbye Earl", "The Chicks"), ("Can't Stand Losing You", "The Police"),
        ("Yaşamak İstemem", "Yavuz Çetin"), ("Morg", "Fikri Karayel"),
        ("Kaç Kere Öldün?", "Şanışer"), ("Ölüyorum", "Hayko Cepkin"),
        ("Yakın Ölüm Deneyimi", "Rashit"), ("İçimde Ölen Biri", "Can Gox"),
        ("Hey Daddy (Daddy's Home)", "USHER"), ("Bed Chem", "Sabrina Carpenter"),
        ("Tears", "Sabrina Carpenter"), ("The Giver", "Chappell Roan"),
        ("Untitled (How Does It Feel)", "D'Angelo"), ("Dirty Sexy", "Rusko"),
        ("One Of The Girls", "The Weeknd"), ("Love to Love You Baby", "Donna Summer"),
        ("My Humps", "Black Eyed Peas"), ("Sugar Daddy", "Mr Eazi"), ("Leg Over", "Mr Eazi"),
        ("Bush Doctor", "Peter Tosh"), ("E Trips", "Benga"), ("Opium", "Dead Can Dance"),
        ("Mary Jane", "Rick James"), ("Whitehouse Road", "Tyler Childers"),
        ("Why'd You Only Call Me When You're High?", "Arctic Monkeys"),
        ("Acid King (F.U.S.E. Bass Dub)", "Richie Hawtin"),
        ("Drunk (And I Don't Wanna Go Home)", "Miranda Lambert")
    ].map { key($0.0, $0.1) })

    static func contains(title: String, artists: [String]) -> Bool {
        let words = " \(SongFilter.words(title)) "
        return phrases.contains { words.contains(" \($0) ") }
            || artists.contains { songs.contains(key(title, $0)) }
    }

    private static func key(_ title: String, _ artist: String) -> String {
        "\(SongFilter.words(SongFilter.displayTitle(title)).withoutSpaces)|\(SongFilter.words(artist).withoutSpaces)"
    }
}
