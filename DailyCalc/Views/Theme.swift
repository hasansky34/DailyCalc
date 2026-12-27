import SwiftUI

extension Color {
    /// The page and the cards of the quiet screens: the start and the search.
    static let page = Color("Page")
    static let card = Color("Card")
    /// "Over the limit" on glass. It stands out on both the blue-green and the warm background.
    static let alert = Color(red: 1, green: 0.88, blue: 0.55)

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
        .ignoresSafeArea()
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
        0x0F88A0, 0x007A74, 0x1586BC,
        0x1A8069, 0x007C86, 0x1B85C2,
        0x1A7FB4, 0x117F92, 0x2C83C6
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

private struct GlassPage: ViewModifier {
    let title: String
    let isMain: Bool
    let isOver: Bool

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            // Every row is a piece of glass of its own, like the notifications on the Lock Screen.
            .listRowSpacing(8)
            .listSectionSpacing(12)
            .foregroundStyle(Color.white, Color.white.opacity(0.92))
            .tint(Color.white)
            // The background is deep in light mode too, so what's on it always uses the dark mode colors.
            .environment(\.colorScheme, .dark)
            .background { Backdrop(isOver: isOver) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: isMain ? .topBarLeading : .principal) {
                    Text(title)
                        .font(isMain ? .title.bold() : .headline)
                        .foregroundStyle(Color.white)
                        .fixedSize(horizontal: isMain, vertical: false)
                        .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .toolbarColorScheme(.dark, for: .navigationBar, .tabBar)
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

    /// Clear glass behind each row of a section, dimmed a little so that small text stays readable.
    func glassRows() -> some View {
        listRowBackground(
            RoundedRectangle(cornerRadius: 26)
                .fill(Color.black.opacity(0.16))
                .glassEffect(.clear, in: .rect(cornerRadius: 26)))
            .listRowSeparator(.hidden)
    }

    /// The quiet look of the start and the search, where you type.
    func softPage() -> some View {
        scrollContentBackground(.hidden)
            .background {
                LinearGradient(colors: [Color("SoftTop"), Color.page], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            }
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
