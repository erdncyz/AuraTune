import FirebaseFirestore
import Foundation

/// The sentence under a song: a ready-made one from the shared collection if
/// there is one, otherwise a new one from AI.
///
/// The app only reads the collection, because everybody sees what is in it.
/// `song-notes/upload.py` fills it.
final class SongNotes {
    static let shared = SongNotes()

    /// How long to wait for a ready-made note before asking AI.
    private let patience: TimeInterval = 2

    private init() {}

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[SongNotes] \(message)")
        #endif
    }

    /// - Parameter language: "tr" or "en".
    /// - Returns: Nil when neither source has a sentence.
    func note(for song: SongSuggestion, in language: String) async -> String? {
        let isEnglish = language == "en"
        if let stored = await result(within: patience, of: { await self.storedNote(for: song, isEnglish: isEnglish) }) {
            debugLog("Ready-made note for \(song.stableKey)")
            return stored
        }

        return await GeminiService.shared.generateSongCommentary(
            title: song.title,
            artist: song.artist,
            responseLanguage: isEnglish ? "English" : "Turkish"
        )
    }

    private func storedNote(for song: SongSuggestion, isEnglish: Bool) async -> String? {
        guard let id = Self.documentID(title: song.title, artist: song.artist) else { return nil }
        do {
            let document = try await Firestore.firestore().collection("song_notes").document(id).getDocument()
            let note = (document.get(isEnglish ? "en" : "tr") as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return note?.isEmpty == false ? note : nil
        } catch {
            debugLog("Could not read the note: \(error.localizedDescription)")
            return nil
        }
    }

    /// The same for every spelling of a song: "Kiss - Remastered" by "Prince"
    /// is "kiss|prince". The uploaded notes carry this as their `id`.
    static func documentID(title: String, artist: String) -> String? {
        let title = SongFilter.words(SongFilter.displayTitle(title)).withoutSpaces
        let artist = SongFilter.words(SongFilter.leadArtist(artist)).withoutSpaces
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        return "\(title)|\(artist)"
    }
}
