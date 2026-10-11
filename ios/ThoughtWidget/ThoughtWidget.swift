import SwiftUI
import WidgetKit

/// Widget iOS « Pensée du jour » (équivalent de `ThoughtWidgetProvider` Android).
/// L'app écrit les textes via `HomeWidget.saveWidgetData` dans l'App Group
/// `group.com.auryel.auryel` puis appelle `HomeWidget.updateWidget(iOSName:
/// 'ThoughtWidget')`, qui recharge la timeline. Toucher le widget ouvre Auryel.
struct ThoughtEntry: TimelineEntry {
    let date: Date
    let content: ThoughtContent
}

struct ThoughtProvider: TimelineProvider {
    func placeholder(in context: Context) -> ThoughtEntry {
        ThoughtEntry(date: Date(), content: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (ThoughtEntry) -> Void) {
        let stored = ThoughtContent.load()
        // Galerie des widgets : exemple si l'app n'a encore rien écrit.
        let content = (context.isPreview && stored.thought == ThoughtContent.fallbackThought)
            ? ThoughtContent.sample : stored
        completion(ThoughtEntry(date: Date(), content: content))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ThoughtEntry>) -> Void) {
        let now = Date()
        let entry = ThoughtEntry(date: now, content: ThoughtContent.load())
        // Rechargé à la demande par l'app ; sinon relecture juste après minuit
        // (la pensée de la veille reste affichée jusqu'à la prochaine ouverture).
        let calendar = Calendar.current
        let midnight = calendar.nextDate(
            after: now,
            matching: DateComponents(hour: 0, minute: 5),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(6 * 3600)
        completion(Timeline(entries: [entry], policy: .after(midnight)))
    }
}

struct ThoughtWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ThoughtEntry

    var body: some View {
        let view = ThoughtWidgetView(content: entry.content, large: family == .systemLarge)
        if #available(iOSApplicationExtension 17.0, *) {
            view.containerBackground(for: .widget) {
                ZStack {
                    ThoughtPalette.background
                    ContainerRelativeShape()
                        .strokeBorder(ThoughtPalette.stroke, lineWidth: 1)
                }
            }
        } else {
            view
                .padding(16)
                .background(
                    ZStack {
                        ThoughtPalette.background
                        ContainerRelativeShape()
                            .strokeBorder(ThoughtPalette.stroke, lineWidth: 1)
                    }
                )
        }
    }
}

@main
struct ThoughtWidget: Widget {
    let kind: String = "ThoughtWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ThoughtProvider()) { entry in
            ThoughtWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Pensée du jour")
        .description("Ta pensée du jour, ton ciel du jour et ton guide Auryel.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

#if DEBUG
@available(iOS 17.0, *)
#Preview("Moyen", as: .systemMedium) {
    ThoughtWidget()
} timeline: {
    ThoughtEntry(date: .now, content: .sample)
    ThoughtEntry(date: .now, content: ThoughtContent())
}

@available(iOS 17.0, *)
#Preview("Grand", as: .systemLarge) {
    ThoughtWidget()
} timeline: {
    ThoughtEntry(date: .now, content: .sample)
}
#endif
