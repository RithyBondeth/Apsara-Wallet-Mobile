import CoreText
import SwiftUI
import WidgetKit

private struct QuickAddEntry: TimelineEntry {
    let date: Date
    var snapshot: QuickAddSnapshot? = nil
}

private struct QuickAddProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickAddEntry {
        QuickAddEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuickAddEntry) -> Void) {
        completion(QuickAddEntry(date: .now, snapshot: context.isPreview ? nil : QuickAddSnapshot.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickAddEntry>) -> Void) {
        let snapshot = QuickAddSnapshot.read()
        var entries = [QuickAddEntry(date: .now, snapshot: snapshot)]
        if let expiration = snapshot?.expiration, expiration > entries[0].date {
            entries.append(QuickAddEntry(date: expiration))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

private enum QuickAddAction {
    case expense
    case income

    var url: URL {
        switch self {
        case .expense: URL(string: "apsarawallet://add-transaction/expense")!
        case .income: URL(string: "apsarawallet://add-transaction/income")!
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .expense: "expense"
        case .income: "income"
        }
    }

    var accessibilityTitle: LocalizedStringKey {
        switch self {
        case .expense: "add_expense"
        case .income: "add_income"
        }
    }

    var symbol: String {
        switch self {
        case .expense: "arrow.up.right"
        case .income: "arrow.down.left"
        }
    }
}

private struct QuickAddView: View {
    @Environment(\.widgetFamily) private var family
    let snapshot: QuickAddSnapshot?

    private static let registerUbuntu: Void = {
        if let resource = Bundle.main.url(forResource: "Ubuntu-Medium", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(resource as CFURL, .process, nil)
        }
    }()

    private func ubuntu(_ size: CGFloat = 12, relativeTo style: Font.TextStyle = .caption) -> Font {
        _ = Self.registerUbuntu
        return .custom("Ubuntu-Medium", size: size, relativeTo: style)
    }

    private let emeraldDeep = Color(red: 6 / 255, green: 61 / 255, blue: 40 / 255)
    private let gold = Color(red: 246 / 255, green: 231 / 255, blue: 168 / 255)
    private let ivory = Color(red: 255 / 255, green: 253 / 255, blue: 244 / 255)

    var body: some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) { backdrop }
        } else {
            content.padding(16).background(backdrop)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let snapshot {
                amountView(snapshot)
            } else if family == .systemSmall {
                emblem(size: 38)
            } else {
                HStack(spacing: 6) {
                    emblem(size: 28)
                    Text(verbatim: "Apsara Wallet")
                        .font(ubuntu())
                        .foregroundStyle(ivory)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .padding(.leading, 3)
                .padding(.trailing, 10)
                .background(emeraldDeep.opacity(0.90), in: Capsule())
                .accessibilityAddTraits(.isHeader)
            }

            Spacer(minLength: 0)
            if family == .systemSmall {
                action(.expense, title: "add_expense")
                    .frame(maxWidth: .infinity)
            } else {
                HStack(spacing: 8) {
                    shortcut(.expense)
                    shortcut(.income)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(QuickAddAction.expense.url)
    }

    private func amountView(_ snapshot: QuickAddSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: snapshot.label)
                .font(ubuntu(10))
                .foregroundStyle(gold)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(verbatim: snapshot.amount)
                .font(ubuntu(19, relativeTo: .title3))
                .foregroundStyle(ivory)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(emeraldDeep.opacity(0.92), in: RoundedRectangle(cornerRadius: 9))
        .accessibilityElement(children: .combine)
        .privacySensitive()
    }

    private var backdrop: some View {
        GeometryReader { geometry in
            Image(family == .systemSmall ? "WidgetAngkorCompact" : "WidgetAngkorWide")
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .clipped()
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: emeraldDeep.opacity(0.12), location: 0.55),
                            .init(color: emeraldDeep.opacity(0.90), location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
        .background(emeraldDeep)
        .accessibilityHidden(true)
    }

    private func emblem(size: CGFloat) -> some View {
        Image("WidgetEmblem")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private func shortcut(_ shortcut: QuickAddAction) -> some View {
        Link(destination: shortcut.url) {
            action(shortcut, title: shortcut.title)
        }
        .accessibilityLabel(Text(shortcut.accessibilityTitle))
    }

    private func action(_ shortcut: QuickAddAction, title: LocalizedStringKey) -> some View {
        let emphasized = shortcut == .expense
        return Label(title, systemImage: shortcut.symbol)
            .font(ubuntu())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(emphasized ? emeraldDeep : ivory)
            .padding(.horizontal, 8)
            .frame(maxWidth: 108, minHeight: 28)
            .background(emphasized ? gold : emeraldDeep.opacity(0.88), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                if !emphasized {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.3))
                }
            }
            .frame(minHeight: 44, alignment: .bottom)
            .contentShape(Rectangle())
    }
}

@main
struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAddWidget", provider: QuickAddProvider()) { entry in
            QuickAddView(snapshot: entry.snapshot)
        }
        .configurationDisplayName(Text("widget_title"))
        .description(Text("widget_description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
