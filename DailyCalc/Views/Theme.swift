import SwiftUI

extension Color {
    /// The filled part of rings, bars and graphs. Brighter than the accent color in dark mode.
    static let money = Color("Money")
    /// The page behind the cards.
    static let page = Color("Page")
    static let card = Color("Card")
}

// MARK: - Backgrounds

/// The colored top of the three main screens. It scrolls with the page and turns warm over the limit.
private struct HeroBackdrop: View {
    /// How far the full color reaches from the top of the screen, before it fades into the page.
    let solid: CGFloat
    let offset: CGFloat
    let isOver: Bool

    private let fade: CGFloat = 260

    var body: some View {
        Color.page
            .overlay(alignment: .top) {
                ZStack {
                    gradient("Calm")
                    gradient("Warm").opacity(isOver ? 1 : 0)
                }
                // Pulling the page down stretches the color, so no gap shows above it.
                .frame(height: solid + fade + max(-offset, 0))
                .offset(y: -max(offset, 0))
                .animation(.easeInOut(duration: 0.6), value: isOver)
            }
            .ignoresSafeArea()
    }

    private func gradient(_ name: String) -> LinearGradient {
        let edge = solid / (solid + fade)
        return LinearGradient(
            stops: [
                .init(color: Color(name + "Top"), location: 0),
                .init(color: Color(name + "Middle"), location: edge * 0.85),
                .init(color: Color(name + "Middle"), location: edge),
                .init(color: Color(name + "Low"), location: edge + (1 - edge) * 0.35),
                .init(color: Color.page, location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
    }
}

private struct HeroPage: ViewModifier {
    private struct Scroll: Equatable {
        var top: CGFloat
        var offset: CGFloat
    }

    let title: String
    let height: CGFloat
    let isOver: Bool
    @State private var scroll = Scroll(top: 100, offset: 0)

    init(title: String, height: CGFloat, isOver: Bool) {
        self.title = title
        self.height = height
        self.isOver = isOver
    }

    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .onScrollGeometryChange(for: Scroll.self) { geometry in
                Scroll(top: geometry.contentInsets.top, offset: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, new in
                scroll = new
            }
            .background { HeroBackdrop(solid: scroll.top + height, offset: scroll.offset, isOver: isOver) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .toolbar {
                // The title is drawn here because it has to be white on the color and dark on the cards.
                ToolbarItem(placement: .topBarLeading) {
                    Text(title)
                        .font(.title.bold())
                        .foregroundStyle(isOnColor ? Color.white : Color.primary)
                        .fixedSize()
                        .accessibilityAddTraits(.isHeader)
                }
                .sharedBackgroundVisibility(.hidden)
            }
            .toolbarColorScheme(isOnColor ? .dark : nil, for: .navigationBar)
    }

    private var isOnColor: Bool { scroll.offset < height - 10 }
}

extension View {
    /// The look of Today, History and Goals. `height` is how far the color reaches below the title.
    func heroPage(_ title: String, height: CGFloat = 26, isOver: Bool = false) -> some View {
        modifier(HeroPage(title: title, height: height, isOver: isOver))
    }

    /// The quieter look of the pages behind them.
    func softPage() -> some View {
        scrollContentBackground(.hidden)
            .background {
                LinearGradient(colors: [Color("SoftTop"), Color.page], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            }
    }
}

// MARK: - Rings and bars

/// A ring that shows how much is left, or how much is saved.
struct MoneyRing: View {
    let fraction: Double
    let lineWidth: CGFloat
    var color = Color.money
    var track = Color.money.opacity(0.2)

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
    var color = Color.money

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
