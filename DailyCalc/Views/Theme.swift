import SwiftUI

extension Color {
    /// "Over the limit" on glass. It stands out on both the blue-green and the warm background.
    static let alert = Color(red: 1, green: 0.84, blue: 0.35)

    /// Text and symbols on a white button.
    static let deepTeal = Color(hex: 0x00665E)

    /// Less important text on glass. The system's grey is too faint on the colors.
    static let soft = Color.white.opacity(0.96)

    fileprivate init(hex: Int) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - Glass pages

/// The colors behind the glass. They fill the whole screen, because glass over plain white only looks white.
private struct Backdrop: View {
    @Environment(\.colorScheme) private var scheme
    let isOver: Bool

    var body: some View {
        ZStack {
            mesh(scheme == .dark ? Backdrop.calmDark : Backdrop.calmLight)
            mesh(scheme == .dark ? Backdrop.warmDark : Backdrop.warmLight)
                .opacity(isOver ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.6), value: isOver)
    }

    private func mesh(_ colors: [Int]) -> MeshGradient {
        MeshGradient(
            width: 3, height: 4,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.3], [0.6, 0.28], [1, 0.36],
                [0, 0.68], [0.38, 0.62], [1, 0.7],
                [0, 1], [0.5, 1], [1, 1]
            ],
            colors: colors.map { Color(hex: $0) })
    }

    // White text has to stay readable on every one of these, also with glass on top.
    private static let calmLight = [
        0x359CD6, 0x2C98D4, 0x3698DA,
        0x0B7A92, 0x007A74, 0x1178AC,
        0x0F6A58, 0x006772, 0x0F6CA6,
        0x11699A, 0x0B6A7C, 0x1D6CAC
    ]
    private static let calmDark = [
        0x02101C, 0x031E33, 0x02121F,
        0x053A3C, 0x07544F, 0x031D2E,
        0x0A3B31, 0x063F45, 0x041C30,
        0x020D12, 0x04222B, 0x020E1C
    ]
    private static let warmLight = [
        0xB23A34, 0xAD3F28, 0xA83246,
        0xAC420E, 0xA64510, 0xB03D22,
        0xA04A12, 0xAB4028, 0xAE3850,
        0x9C3A22, 0xA33E30, 0x8F3448
    ]
    private static let warmDark = [
        0x3A0F14, 0x5E1C18, 0x47121F,
        0x5A2410, 0x73300F, 0x521B16,
        0x4A230C, 0x5A2017, 0x541628,
        0x240C0A, 0x38140F, 0x2E0C17
    ]
}

/// The same colors once more, over the top of the page. What scrolls up melts into them before it
/// reaches the clock, so no bar is needed there.
private struct TopFade: View {
    let isOver: Bool

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.safeAreaInsets.top + 14
            Backdrop(isOver: isOver)
                .mask(alignment: .top) {
                    LinearGradient(
                        stops: [
                            .init(color: Color.black, location: 0),
                            .init(color: Color.black, location: 0.62),
                            .init(color: Color.clear, location: 1)
                        ],
                        startPoint: .top, endPoint: .bottom)
                        .frame(height: height)
                }
                .ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct DeepBackgroundKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    /// Whether the colors behind the glass are the ones for dark mode.
    var hasDeepBackground: Bool {
        get { self[DeepBackgroundKey.self] }
        set { self[DeepBackgroundKey.self] = newValue }
    }
}

private struct GlassPage: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let title: String
    let isMain: Bool
    let isOver: Bool

    init(title: String, isMain: Bool, isOver: Bool) {
        self.title = title
        self.isMain = isMain
        self.isOver = isOver
    }

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            // Every row is a piece of glass of its own, like the notifications on the Lock Screen.
            .listRowSpacing(8)
            .listSectionSpacing(12)
            .foregroundStyle(Color.white, Color.soft)
            .tint(Color.white)
            .environment(\.hasDeepBackground, scheme == .dark)
            // The background is deep in light mode too, so what's on it always uses the dark mode colors.
            .environment(\.colorScheme, .dark)
            .scrollEdgeEffectHidden(true, for: .top)
            .background { Backdrop(isOver: isOver).ignoresSafeArea() }
            .overlay { TopFade(isOver: isOver) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                if !isMain {
                    ToolbarItem(placement: .principal) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(Color.white)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
            // The main screens have their title in the page, where it scrolls away with the rest.
            .toolbarVisibility(isMain ? .hidden : .visible, for: .navigationBar)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar, .tabBar)
    }
}

/// A card of frosted glass, as milky as the music player on the Lock Screen: about a quarter white over
/// the colors, with an even edge because the glass itself only lights up at the top and the bottom.
private struct GlassCard: View {
    @Environment(\.hasDeepBackground) private var isDeep
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26)
        shape
            .fill(fill)
            .overlay {
                shape.strokeBorder(Color.white.opacity(isDeep ? 0.34 : 0.5), lineWidth: 1)
            }
            .glassEffect(.clear, in: .rect(cornerRadius: 26))
    }

    /// Dark instead of milky for people who ask iOS for more contrast or less transparency.
    private var fill: Color {
        if contrast == .increased || reduceTransparency { return Color.black.opacity(0.5) }
        // The glass itself adds about 17% white, so together this is the 28% of that player.
        return Color.white.opacity(isDeep ? 0.1 : 0.13)
    }
}

/// The title of a main screen, with its button. It is the first row of the list.
struct PageHeader<Action: View>: View {
    let title: LocalizedStringKey
    let action: Action

    init(_ title: LocalizedStringKey, @ViewBuilder action: () -> Action) {
        self.title = title
        self.action = action()
    }

    var body: some View {
        HStack {
            Text(title)
                .font(.largeTitle.bold())
                .foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            action
                .buttonStyle(.glass)
                .controlSize(.large)
        }
        .frame(minHeight: 50)
        .plainRow()
    }
}

extension View {
    /// The look of Today, History and Goals, with a large title.
    func glassPage(_ title: String, isOver: Bool = false) -> some View {
        modifier(GlassPage(title: title, isMain: true, isOver: isOver))
    }

    /// The same look for a page you open from one of them.
    func glassSubpage(_ title: String) -> some View {
        modifier(GlassPage(title: title, isMain: false, isOver: false))
    }

    /// Clear glass behind each row of a section.
    func glassRows() -> some View {
        listRowBackground(GlassCard())
            .listRowSeparator(.hidden)
    }

    /// A row that lies directly on the background.
    func plainRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

/// A section title that stays readable on the colors.
struct GlassHeader: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white)
    }
}

// MARK: - Rings and bars

/// A tiny ring next to a label. Its width says which of the big rings the label belongs to.
struct RingMark: View {
    let lineWidth: CGFloat

    var body: some View {
        Circle()
            .stroke(Color.white, lineWidth: lineWidth)
            .padding(lineWidth / 2)
            .frame(width: 13, height: 13)
            .accessibilityHidden(true)
    }
}

/// A ring that shows how much is left, or how much is saved.
struct MoneyRing: View {
    let fraction: Double
    let lineWidth: CGFloat
    var color = Color.white
    var track = Color.white.opacity(0.28)

    var body: some View {
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(shown > 0 ? 1 : 0)
        }
        .padding(lineWidth / 2)
        .animation(.smooth, value: shown)
        .accessibilityHidden(true)
    }

    private var shown: Double { min(max(fraction, 0), 1) }
}

struct MoneyBar: View {
    let fraction: Double
    var color = Color.white

    var body: some View {
        Capsule()
            .fill(color.opacity(0.2))
            .overlay(alignment: .leading) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(color)
                        .frame(width: shown > 0 ? max(geometry.size.width * shown, 10) : 0)
                }
            }
            .frame(height: 10)
            .animation(.smooth, value: shown)
            .accessibilityHidden(true)
    }

    private var shown: Double { min(max(fraction, 0), 1) }
}

/// Part of a whole, from 0 to 1. A whole of zero gives 0.
func share(_ part: Int, of whole: Int) -> Double {
    whole > 0 ? min(max(Double(part) / Double(whole), 0), 1) : 0
}
