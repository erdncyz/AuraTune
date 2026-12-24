import Foundation

/// The streaming services a listener can choose. Raw values are the strings
/// stored in the profile.
enum MusicPlatform: String, CaseIterable, Identifiable {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"
    case youtubeMusic = "YouTube Music"

    var id: String { rawValue }

    init(profileValue: String?) {
        self = MusicPlatform(rawValue: profileValue ?? "") ?? .spotify
    }

    var name: String { rawValue }
}
