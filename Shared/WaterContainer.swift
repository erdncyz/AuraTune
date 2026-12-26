import Foundation

/// What the listener drinks from: its look and how much it holds. One tap logs a whole one.
nonisolated struct WaterContainer: Codable, Equatable {
    enum Style: String, Codable, CaseIterable, Identifiable {
        case glass, bottle, sport, flask, carafe, jug

        var id: String { rawValue }

        /// The amount suggested when the style is picked.
        var usualMillilitres: Int {
            switch self {
            case .glass: return 250
            case .bottle: return 500
            case .sport: return 750
            case .flask: return 600
            case .carafe: return 1000
            case .jug: return 2000
            }
        }

        func name(isEnglish: Bool) -> String {
            switch self {
            case .glass: return isEnglish ? "Glass" : "Bardak"
            case .bottle: return isEnglish ? "Water bottle" : "Su şişesi"
            case .sport: return isEnglish ? "Sports bottle" : "Matara"
            case .flask: return isEnglish ? "Flask" : "Termos"
            case .carafe: return isEnglish ? "Glass bottle" : "Cam şişe"
            case .jug: return isEnglish ? "Jug" : "Büyük şişe"
            }
        }
    }

    static let glassMillilitres = 250
    static let range = 200...2500
    static let step = 50

    var style = Style.glass
    var millilitres = glassMillilitres

    /// The classic 250 ml glass, for which counting glasses says more than litres.
    var isPlainGlass: Bool { self == WaterContainer() }

    /// How many of them make up `amount`.
    func count(for amount: Int) -> Int {
        max(0, Int((Double(amount) / Double(max(1, millilitres))).rounded(.up)))
    }

    /// "3 bottles", "3 şişe".
    func counted(_ count: Int, isEnglish: Bool) -> String {
        let unit: String
        switch style {
        case .glass: unit = isEnglish ? (count == 1 ? "glass" : "glasses") : "bardak"
        case .bottle, .carafe: unit = isEnglish ? (count == 1 ? "bottle" : "bottles") : "şişe"
        case .sport: unit = isEnglish ? (count == 1 ? "bottle" : "bottles") : "matara"
        case .flask: unit = isEnglish ? (count == 1 ? "flask" : "flasks") : "termos"
        case .jug: unit = isEnglish ? (count == 1 ? "jug" : "jugs") : "şişe"
        }
        return "\(count) \(unit)"
    }

    /// The words on the button that logs a whole one.
    func finishedTitle(isEnglish: Bool) -> String {
        switch style {
        case .glass: return isEnglish ? "Log a glass" : "Bir bardak içtim"
        case .bottle, .sport, .carafe:
            if isEnglish { return "I finished my bottle" }
            return style == .sport ? "Mataramı bitirdim" : "Şişemi bitirdim"
        case .flask: return isEnglish ? "I finished my flask" : "Termosumu bitirdim"
        case .jug: return isEnglish ? "I finished my jug" : "Şişemi bitirdim"
        }
    }

    /// "I finished my bottle · 750 ml"
    func logTitle(isEnglish: Bool) -> String {
        "\(finishedTitle(isEnglish: isEnglish)) · \(amountText(isEnglish: isEnglish))"
    }

    /// The answer to a reminder. A bottle is named with its amount, so nobody logs one
    /// after a few sips.
    func answerTitle(isEnglish: Bool) -> String {
        isPlainGlass ? (isEnglish ? "I drank it" : "İçtim") : logTitle(isEnglish: isEnglish)
    }

    /// "750 ml", "1.5 L".
    func amountText(isEnglish: Bool) -> String { Self.amountText(millilitres, isEnglish: isEnglish) }

    static func amountText(_ millilitres: Int, isEnglish: Bool) -> String {
        millilitres < 1000 ? "\(millilitres) ml" : "\(litres(millilitres, isEnglish: isEnglish)) L"
    }

    static func litres(_ millilitres: Int, isEnglish: Bool) -> String {
        (Double(millilitres) / 1000).formatted(
            .number.precision(.fractionLength(0...2)).locale(Locale(identifier: isEnglish ? "en_US" : "tr_TR"))
        )
    }
}

nonisolated extension WaterContainer {
    /// A style or amount this version does not know must not make the rest of the
    /// account's reminders unreadable.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let name = try values.decodeIfPresent(String.self, forKey: .style) ?? ""
        let style = Style(rawValue: name) ?? .bottle
        let amount = try values.decodeIfPresent(Int.self, forKey: .millilitres) ?? style.usualMillilitres
        self.init(style: style, millilitres: min(max(amount, Self.range.lowerBound), Self.range.upperBound))
    }
}
