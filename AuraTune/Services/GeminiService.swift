import Foundation

/// Writes the words around a recommendation and helps choose a song.
/// Groq answers first; Gemini takes over when it cannot.
class GeminiService {
    static let shared = GeminiService()

    /// Groq shut `llama-3.3-70b-versatile` down on 16 August 2026 and names
    /// this model as its replacement.
    private let groqModel = "openai/gpt-oss-120b"
    private let geminiModel = "gemini-2.5-flash-lite"
    private let requestTimeout: TimeInterval = 15

    private func debugLog(_ message: String) {
        #if DEBUG
        print("[AIService] \(message)")
        #endif
    }

    // MARK: - Public

    /// Chooses the song that suits a mood best from real songs and says why.
    /// The model only points at the list, so it cannot invent a song.
    func chooseSong(
        from songs: [SongSuggestion],
        mood: String,
        responseLanguage: String = "Turkish"
    ) async throws -> SongSuggestion {
        struct Choice: Decodable {
            let number: Int
            let message: String
        }

        let list = songs.enumerated()
            .map { "\($0.offset + 1). \($0.element.title) — \($0.element.artist)" }
            .joined(separator: "\n")
        let prompt = """
        A listener feels: \(mood).
        From the numbered list below, choose the one song that fits this feeling best.
        Judge how each song really sounds: tempo, energy, voice and lyrics. Choose only from the list.

        \(list)

        Then write one warm, natural sentence in \(responseLanguage), at most 18 words, about why this song suits the feeling.
        Talk to the listener directly, the way a close friend would (in Turkish use "sen", never "siz" or "dinleyici").
        Describe its sound or atmosphere. Do not state facts you are not sure of.
        Do not repeat the song title or the artist. No quotation marks, emojis or hashtags.

        Return ONLY this JSON:
        {"number": 1, "message": "the sentence in \(responseLanguage)"}
        """

        let choice = try await complete(prompt, isJSON: true, temperature: 0.6) {
            try self.decodeJSON(Choice.self, from: $0)
        }
        guard songs.indices.contains(choice.number - 1) else { throw AIError.parseFailure }

        let song = songs[choice.number - 1]
        return SongSuggestion(
            title: song.title,
            artist: song.artist,
            message: sanitizeMessage(choice.message, responseLanguage: responseLanguage)
        )
    }

    func getSongSuggestion(
        genres: [String],
        time: Date,
        responseLanguage: String = "Turkish",
        songLanguagePreference: SongLanguagePreference = .random,
        excluding excludedSongs: [SongSuggestion] = [],
        checkedIn catalogues: [any SongCatalogue]
    ) async throws -> SongSuggestion {
        try await verifiedSuggestion(
            attempts: 8,
            excluding: excludedSongs,
            checkedIn: catalogues,
            responseLanguage: responseLanguage
        ) { attempt in
            self.buildPrompt(
                genres: genres,
                time: time.addingTimeInterval(Double(attempt) * 31),
                responseLanguage: responseLanguage,
                songLanguagePreference: songLanguagePreference,
                excludedSongs: excludedSongs
            )
        }
    }

    func getSongSuggestionForMood(
        mood: String,
        genres: [String],
        responseLanguage: String = "Turkish",
        songLanguagePreference: SongLanguagePreference = .random,
        excluding excludedSongs: [SongSuggestion] = [],
        checkedIn catalogues: [any SongCatalogue]
    ) async throws -> SongSuggestion {
        try await verifiedSuggestion(
            attempts: 5,
            excluding: excludedSongs,
            checkedIn: catalogues,
            responseLanguage: responseLanguage
        ) { _ in
            self.buildMoodPrompt(
                mood: mood,
                genres: genres,
                responseLanguage: responseLanguage,
                songLanguagePreference: songLanguagePreference
            )
        }
    }

    /// Asks for a song until one is new and a catalogue has it.
    private func verifiedSuggestion(
        attempts: Int,
        excluding excludedSongs: [SongSuggestion],
        checkedIn catalogues: [any SongCatalogue],
        responseLanguage: String,
        prompt: (_ attempt: Int) -> String
    ) async throws -> SongSuggestion {
        let excludedKeys = Set(excludedSongs.map(\.stableKey))
        var failures = 0

        for attempt in 1...attempts {
            try Task.checkCancellation()

            do {
                let suggestion = try await complete(prompt(attempt), isJSON: true, temperature: 0.8) {
                    try self.decodeJSON(SongSuggestion.self, from: $0)
                }
                if !excludedKeys.contains(suggestion.stableKey),
                   !UnsuitableSongs.contains(
                       title: suggestion.title,
                       artists: [SongFilter.leadArtist(suggestion.artist)]
                   ),
                   await exists(suggestion, in: catalogues) != false {
                    return sanitizeSuggestion(suggestion, responseLanguage: responseLanguage)
                }
                debugLog("Rejected duplicate, unsuitable or unverified suggestion: \(suggestion.stableKey)")
            } catch {
                debugLog("Suggestion attempt \(attempt) failed: \(error.localizedDescription)")
                failures += 1
                // Offline, or with both services refusing, asking again only costs time.
                if error.stopsEverySource || failures == 2 { throw error }
            }
        }

        throw AIError.badResponse
    }

    /// The word of the first catalogue that answers, or nil when none does: a
    /// song must not be turned down because of a bad connection.
    private func exists(_ song: SongSuggestion, in catalogues: [any SongCatalogue]) async -> Bool? {
        for catalogue in catalogues {
            if let answer = await catalogue.hasSong(title: song.title, artist: song.artist) { return answer }
        }
        return nil
    }

    /// One sentence about a song, or nil when no service could write it.
    func generateSongCommentary(
        title: String,
        artist: String,
        responseLanguage: String = "Turkish",
        mood: String? = nil
    ) async -> String? {
        let prompt = buildCommentaryPrompt(
            title: title,
            artist: artist,
            responseLanguage: responseLanguage,
            mood: mood
        )

        do {
            let message = try await complete(prompt, isJSON: false, temperature: 0.7) { $0 }
            return sanitizeMessage(message, responseLanguage: responseLanguage)
        } catch {
            debugLog("Commentary failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Water Motivations

    /// Fetches a batch of motivational water-drinking messages from AI (Groq → Gemini fallback)
    func getWaterMotivationMessages(
        count: Int = 12,
        language: String = "Turkish",
        dailyGoalLiters: Double = 2.0
    ) async throws -> [String] {
        let targetGlasses = max(1, Int((dailyGoalLiters / 0.25).rounded()))
        let litersText = String(format: "%.1f", dailyGoalLiters)
        let varietySeed = Int.random(in: 10_000...99_999)
        let prompt = """
        Write exactly \(count) polished water-break notification messages in \(language) for a premium wellness app.
        Variety seed: \(varietySeed).
        The user's daily plan is \(litersText) liters (~\(targetGlasses) glasses), but mention the exact number in at most 2 messages.
        Each message must be one natural sentence between 45 and 110 characters.
        Build a genuinely varied set: calm, warm, lightly playful, focused, poetic, and practical.
        Cover morning, afternoon, and evening contexts without writing time labels.
        Do not reuse the same opening words, sentence structure, metaphor, call to action, or emoji.
        Use an emoji in no more than half of the messages, placed naturally at either end.
        Avoid generic slogans, exclamation-heavy copy, guilt, pressure, medical claims, detox claims, or promises about energy, skin, metabolism, focus, and weight.
        Never say that missing water is harmful. Never diagnose or prescribe.
        In Turkish, address the reader as "sen", never "siz".
        Return ONLY a valid JSON array of strings with no other text, no markdown, no code blocks:
        ["message1", "message2", ...]
        """
        return try await complete(prompt, isJSON: false, temperature: 0.95, topP: 0.9, maxTokens: 4000) {
            try self.parseMessagesArray(from: $0, expected: count)
        }
    }

    private func parseMessagesArray(from text: String, expected: Int) throws -> [String] {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = cleaned.firstIndex(of: "["),
              let end = cleaned.lastIndex(of: "]"), start < end else {
            throw AIError.parseFailure
        }
        let jsonStr = String(cleaned[start...end])
        guard let jsonData = jsonStr.data(using: .utf8),
              let array = try? JSONDecoder().decode([String].self, from: jsonData) else {
            throw AIError.parseFailure
        }

        var unique: [String] = []
        for rawMessage in array {
            let message = rawMessage
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !message.isEmpty, message.count <= 115 else { continue }
            guard !unique.contains(where: { waterMessagesAreTooSimilar(message, $0) }) else { continue }
            unique.append(message)
            if unique.count == expected { break }
        }

        guard unique.count >= min(expected, 6) else {
            throw AIError.parseFailure
        }
        return unique
    }

    private func waterMessagesAreTooSimilar(_ lhs: String, _ rhs: String) -> Bool {
        let leftTokens = waterMessageTokens(lhs)
        let rightTokens = waterMessageTokens(rhs)
        guard !leftTokens.isEmpty, !rightTokens.isEmpty else {
            return lhs.caseInsensitiveCompare(rhs) == .orderedSame
        }

        let overlap = leftTokens.intersection(rightTokens).count
        let total = leftTokens.union(rightTokens).count
        return Double(overlap) / Double(total) >= 0.68
    }

    private func waterMessageTokens(_ message: String) -> Set<String> {
        Set(
            message
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
                .filter { $0.count > 2 }
        )
    }

    func getDailyMix(
        genres: [String],
        responseLanguage: String = "Turkish",
        songLanguagePreference: SongLanguagePreference = .random,
        excluding excludedSongs: [SongSuggestion],
        count: Int = 5,
        checkedIn catalogues: [any SongCatalogue]
    ) async throws -> [SongSuggestion] {
        var mix: [SongSuggestion] = []

        while mix.count < count {
            do {
                mix.append(try await getSongSuggestion(
                    genres: genres,
                    time: Date().addingTimeInterval(Double(mix.count) * 97),
                    responseLanguage: responseLanguage,
                    songLanguagePreference: songLanguagePreference,
                    excluding: excludedSongs + mix,
                    checkedIn: catalogues
                ))
            } catch {
                // A short mix is better than none, as long as it is still a mix.
                if mix.count >= 3 { break }
                throw error
            }
        }
        return mix
    }

    // MARK: - Prompts

    private func buildPrompt(
        genres: [String],
        time: Date,
        responseLanguage: String,
        songLanguagePreference: SongLanguagePreference,
        excludedSongs: [SongSuggestion]
    ) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .long
        formatter.timeStyle = .short
        let timeString = formatter.string(from: time)
        let genreString = genres.joined(separator: ", ")
        let seed = Int.random(in: 1...9999)
        let moods = ["uplifting", "chill", "energetic", "soulful", "nostalgic", "powerful", "dreamy", "warm", "vibrant", "peaceful"]
        let randomMood = moods.randomElement() ?? "uplifting"
        let avoidInstruction = makeAvoidedSongsInstruction(from: excludedSongs)
        return """
        User's local time: \(timeString).
        User's favorite genres: \(genreString).
        Variety seed: \(seed). Use this to ensure a unique, non-repeated recommendation.
        Pick a song with a \(randomMood) feel.
                \(songLanguagePreference.promptInstruction)
        Recommend a DIFFERENT specific song each time.
        The song and artist MUST be real, correctly spelled, officially released, and available on major streaming services.
        Never invent a title, artist, collaboration, remix, or release.
        Prioritize a strong match to the user's favorite genres, balancing trusted favorites with worthwhile discovery.
        \(avoidInstruction)
        Write the message ONLY in \(responseLanguage), with no words from another language or alphabet. Title and artist keep their original spelling.
        Please return ONLY in this JSON format:
        {
          "title": "Song Title",
          "artist": "Artist name",
                    "message": "One short, warm sentence in \(responseLanguage) on why this song suits the listener; no greeting, no time of day"
        }
        """
    }

    private func buildCommentaryPrompt(
        title: String,
        artist: String,
        responseLanguage: String,
        mood: String?
    ) -> String {
        let moodText = mood?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let moodInstruction = moodText.isEmpty ? "" : "Mood context: \(moodText). Use it naturally if it helps the line feel more relevant."
        // Only in the wanted language: the model answers in that of the examples.
        let examples = responseLanguage == "English"
            ? """
            - The guitar riff lingers like a memory you can't shake, and the chorus hits even harder the second time.
            - A slow burn that builds into something unexpectedly beautiful by the final verse.
            """
            : """
            - Piyanonun ilk notasından itibaren içini bir hüzün saracak, ama hoş bir hüzün.
            - Bas gitar omurganı titretirken vokal sanki kulağına fısıldıyor, garip ama bağımlılık yapıyor.
            - Sözleri basit ama tam kalbine dokunan cinsten, yalnız bir akşam için biçilmiş kaftan.
            """

        return """
        You are a music-savvy friend writing a short, soulful recommendation line for a mobile music app.
        Song title: \(title)
        Artist: \(artist)
        \(moodInstruction)
        Language: \(responseLanguage)

        Rules:
        - Maximum 20 words.
        - One sentence only.
        - Capture the soul and emotional essence of this specific song.
        - If you know the song: describe what makes it special — its emotional turning point, the feeling in the vocals, the atmosphere it creates, or the story it tells. Be specific to THIS song.
        - If you don't know the song well: describe the artist's signature style and what kind of emotional journey to expect.
        - Use sensory, evocative language — describe sounds, feelings, imagery the song evokes.
        - Sound like a friend who truly loves this song sharing why it matters to them.
        - Be warm, intimate, and genuine — not like a critic or a review.
        - Avoid generic praise: no "harika", "efsane", "masterpiece", "must listen", "kesinlikle dinle", "mutlaka".
        - Write the way a native speaker talks: everyday words, correct grammar, one clear image at most, no forced metaphors.
        - Speak to the listener as "you" (in Turkish "sen"). Do not name the song or the artist; they are shown right above.
        - Do not use hashtags or emojis.
        - Do not use quotation marks.
        - Return only the sentence.

        Style examples:
        \(examples)

        Write the sentence in \(responseLanguage).
        """
    }

    private func makeAvoidedSongsInstruction(from excludedSongs: [SongSuggestion]) -> String {
        let uniqueSongs = Dictionary(grouping: excludedSongs, by: \ .stableKey)
            .compactMap { $0.value.first }
            .prefix(10)

        guard !uniqueSongs.isEmpty else {
            return "Avoid exact repeats from recent suggestions and favorites."
        }

        let items = uniqueSongs
            .map { "- \($0.title) — \($0.artist)" }
            .joined(separator: "\n")

        return """
        NEVER recommend any of these songs exactly:
        \(items)
        """
    }

        private func buildMoodPrompt(
                mood: String,
                genres: [String],
                responseLanguage: String,
                songLanguagePreference: SongLanguagePreference
        ) -> String {
        let genreString = genres.isEmpty ? "any genre" : genres.joined(separator: ", ")
        let seed = Int.random(in: 1...9999)
        let eras = ["60s", "70s", "80s", "90s", "2000s", "2010s", "recent"]
        let randomEra = eras.randomElement() ?? "recent"
        return """
        The user is currently feeling: \(mood).
        User's favorite genres: \(genreString).
        Variety seed: \(seed). Use this to ensure a unique, non-repeated recommendation.
                \(songLanguagePreference.promptInstruction)
        Try recommending a track from the \(randomEra) era if it fits the mood.
        Pick a DIFFERENT song each time — avoid repeating the same artist or song. Explore unexpected, creative choices.
        The song and artist MUST be real, correctly spelled, officially released, and available on major streaming services.
        Never invent a title, artist, collaboration, remix, or release.
        Write the message ONLY in \(responseLanguage), with no words from another language or alphabet. Title and artist keep their original spelling.
        Please return ONLY in this JSON format:
        {
          "title": "Song Title",
          "artist": "Artist name",
                    "message": "A short personalized message matching the mood in \(responseLanguage)"
        }
        """
    }

    // MARK: - Requests

    private enum AIError: Error {
        case rateLimited
        case badResponse
        case parseFailure
    }

    /// Sends the prompt to Groq, then to Gemini if Groq fails or its answer
    /// cannot be used.
    private func complete<Answer>(
        _ prompt: String,
        isJSON: Bool,
        temperature: Double,
        topP: Double? = nil,
        maxTokens: Int = 1500,
        parse: (String) throws -> Answer
    ) async throws -> Answer {
        do {
            return try parse(try await askGroq(
                prompt, isJSON: isJSON, temperature: temperature, topP: topP, maxTokens: maxTokens
            ))
        } catch {
            if error.stopsEverySource { throw error }
            debugLog("Groq failed (\(error.localizedDescription)) → Gemini")
            return try parse(try await askGemini(
                prompt, isJSON: isJSON, temperature: temperature, topP: topP, maxTokens: maxTokens
            ))
        }
    }

    private func askGroq(
        _ prompt: String,
        isJSON: Bool,
        temperature: Double,
        topP: Double?,
        maxTokens: Int
    ) async throws -> String {
        guard let url = URL(string: "https://api.groq.com/openai/v1/chat/completions") else {
            throw URLError(.badURL)
        }

        var body: [String: Any] = [
            "model": groqModel,
            "messages": [["role": "user", "content": prompt]],
            "temperature": temperature,
            // The model thinks before it answers, and that counts as output.
            "max_completion_tokens": maxTokens,
            "reasoning_effort": "low",
            "include_reasoning": false
        ]
        if isJSON { body["response_format"] = ["type": "json_object"] }
        if let topP { body["top_p"] = topP }

        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.setValue("Bearer \(Secrets.groqAPIKey)", forHTTPHeaderField: "Authorization")
        let data = try await post(body, with: request, to: "Groq")

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }
        return try nonEmpty(JSONDecoder().decode(Response.self, from: data).choices.first?.message.content)
    }

    private func askGemini(
        _ prompt: String,
        isJSON: Bool,
        temperature: Double,
        topP: Double?,
        maxTokens: Int
    ) async throws -> String {
        let address = "https://generativelanguage.googleapis.com/v1beta/models/\(geminiModel):generateContent"
        guard let url = URL(string: address) else { throw URLError(.badURL) }

        // In a header the key cannot end up in a log: errors carry the whole address.
        var request = URLRequest(url: url, timeoutInterval: requestTimeout)
        request.setValue(Secrets.geminiAPIKey, forHTTPHeaderField: "x-goog-api-key")

        var settings: [String: Any] = [
            "responseMimeType": isJSON ? "application/json" : "text/plain",
            "temperature": temperature,
            "maxOutputTokens": maxTokens
        ]
        if let topP { settings["topP"] = topP }

        let data = try await post(
            ["contents": [["parts": [["text": prompt]]]], "generationConfig": settings],
            with: request,
            to: "Gemini"
        )

        struct Response: Decodable {
            struct Candidate: Decodable {
                struct Content: Decodable {
                    struct Part: Decodable { let text: String }
                    let parts: [Part]
                }
                let content: Content
            }
            let candidates: [Candidate]
        }
        return try nonEmpty(
            JSONDecoder().decode(Response.self, from: data).candidates.first?.content.parts.first?.text
        )
    }

    private func post(_ body: [String: Any], with request: URLRequest, to service: String) async throws -> Data {
        var request = request
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            debugLog("\(service) error: status=\(status) body=\(String(data: data, encoding: .utf8)?.prefix(600) ?? "")")
            throw status == 429 ? AIError.rateLimited : AIError.badResponse
        }
        return data
    }

    private func nonEmpty(_ text: String?) throws -> String {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            throw AIError.parseFailure
        }
        return text
    }

    /// Reads the JSON object in an answer, even with other text around it.
    private func decodeJSON<Value: Decodable>(_ type: Value.Type, from text: String) throws -> Value {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8) else {
            throw AIError.parseFailure
        }
        return try JSONDecoder().decode(type, from: data)
    }

    // MARK: - Cleaning up

    private func sanitizeSuggestion(_ suggestion: SongSuggestion, responseLanguage: String) -> SongSuggestion {
        SongSuggestion(
            title: suggestion.title,
            artist: suggestion.artist,
            message: sanitizeMessage(suggestion.message, responseLanguage: responseLanguage)
        )
    }

    private func sanitizeMessage(_ message: String, responseLanguage: String) -> String {
        guard ["turkish", "english"].contains(responseLanguage.lowercased()) else {
            return message
        }

        let tokens = message.split(whereSeparator: \ .isWhitespace)
        let cleanedTokens = tokens.filter { token in
            !containsUnexpectedScript(in: String(token))
        }

        let cleaned = cleanedTokens.joined(separator: " ")
            .replacingOccurrences(of: "\\s+([,.;:!?])", with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let last = cleaned.unicodeScalars.last else { return message }
        // Models leave out the full stop now and then.
        return CharacterSet.alphanumerics.contains(last) ? "\(cleaned)." : cleaned
    }

    private func containsUnexpectedScript(in token: String) -> Bool {
        token.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF,
                 0x3400...0x4DBF,
                 0x4E00...0x9FFF,
                 0xAC00...0xD7AF,
                 0x0600...0x06FF,
                 0x0400...0x04FF,
                 0x0900...0x097F:
                return true
            default:
                return false
            }
        }
    }
}
