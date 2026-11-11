import SwiftUI

/// Contenu du widget « Pensée du jour » (même rendu que le widget Android
/// `thought_widget.xml`). Vue SwiftUI pure : aucune dépendance WidgetKit.
struct ThoughtContent {
    static let fallbackThought = "Ouvre Auryel pour découvrir ta pensée du jour."

    var thought: String = ThoughtContent.fallbackThought
    var moon: String = ""
    var guide: String = "Auryel"
    var skyLabel: String = "TON CIEL DU JOUR"
    var skyText: String = ""

    /// Lit les données écrites par l'app (`HomeWidget.saveWidgetData`) dans
    /// l'App Group partagé. Textes de repli identiques à l'Android.
    static func load(
        suiteName: String = "group.com.auryel.auryel",
        now: Date = Date()
    ) -> ThoughtContent {
        let defaults = UserDefaults(suiteName: suiteName)
        func value(_ key: String) -> String? {
            guard let raw = defaults?.string(forKey: key)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !raw.isEmpty
            else { return nil }
            return raw
        }
        var content = ThoughtContent()
        content.thought = value("thought_text") ?? fallbackThought
        content.moon = value("thought_moon") ?? ""
        content.guide = value("thought_guide") ?? "Auryel"
        content.skyLabel = value("sky_label") ?? "TON CIEL DU JOUR"
        // Horoscope daté (`sky_day`, AAAA-MM-JJ) : masqué s'il n'est pas du jour.
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        if value("sky_day") == formatter.string(from: now) {
            content.skyText = value("sky_text") ?? ""
        } else {
            content.skyText = ""
        }
        return content
    }

    static let sample = ThoughtContent(
        thought: "Ce que tu cherches avec douceur finit toujours par te trouver.",
        moon: "",
        guide: "Raphaël · 4 jours de suite",
        skyLabel: "TON CIEL DU JOUR · GÉMEAUX",
        skyText: "Une conversation éclaire une décision que tu repoussais. "
            + "Écoute ton intuition en fin de journée : elle voit juste."
    )
}

enum ThoughtPalette {
    static let gold = Color(red: 0xE4 / 255, green: 0xCE / 255, blue: 0x88 / 255)
    static let thought = Color(red: 0xF0 / 255, green: 0xE9 / 255, blue: 0xDA / 255)
    static let sky = Color(red: 0xCF / 255, green: 0xC6 / 255, blue: 0xD8 / 255)
    static let guide = Color(red: 0x9A / 255, green: 0x8F / 255, blue: 0xA6 / 255)
    static let top = Color(red: 0x1B / 255, green: 0x12 / 255, blue: 0x38 / 255)
    static let bottom = Color(red: 0x12 / 255, green: 0x0E / 255, blue: 0x17 / 255)
    /// Liseré doré #59C6A24E (35 % d'opacité).
    static let stroke = Color(red: 0xC6 / 255, green: 0xA2 / 255, blue: 0x4E / 255)
        .opacity(0x59 / 255)

    static let background = LinearGradient(
        colors: [top, bottom],
        startPoint: .top,
        endPoint: .bottom
    )
}

struct ThoughtWidgetView: View {
    let content: ThoughtContent
    /// Grand format (systemLarge) : plus de lignes et texte un peu plus grand.
    var large: Bool = false

    private var hasSky: Bool { !content.skyText.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("PENSÉE DU JOUR")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                    .foregroundColor(ThoughtPalette.gold)
                Spacer(minLength: 4)
                Text(content.moon)
                    .font(.system(size: 16))
            }

            Text(content.thought)
                .font(.system(size: large ? 19 : 15, design: .serif))
                .foregroundColor(ThoughtPalette.thought)
                .lineLimit(large ? 6 : 3)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, large ? 12 : 6)
                .layoutPriority(2)

            Spacer(minLength: 0)

            if hasSky {
                VStack(alignment: .leading, spacing: 0) {
                    Rectangle()
                        .fill(ThoughtPalette.gold.opacity(0.2))
                        .frame(height: 1)
                        .padding(.bottom, large ? 10 : 6)
                    Text(content.skyLabel)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(2)
                        .foregroundColor(ThoughtPalette.gold)
                        .lineLimit(1)
                    Text(content.skyText)
                        .font(.system(size: large ? 14 : 12.5))
                        .foregroundColor(ThoughtPalette.sky)
                        .lineLimit(large ? 6 : 2)
                        .padding(.top, 3)
                }
                .padding(.top, large ? 12 : 6)
                .padding(.bottom, large ? 10 : 4)
                .layoutPriority(1)
            }

            Text(content.guide)
                .font(.system(size: 11))
                .foregroundColor(ThoughtPalette.guide)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
