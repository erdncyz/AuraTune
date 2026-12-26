import SwiftUI
import Combine
import Observation

// MARK: - Router

/// Cross-tab navigation and the one song sheet every tab shares.
final class AppRouter: ObservableObject {
    enum Tab: Int, CaseIterable, Identifiable {
        case home
        case discover
        case reminders
        case friends
        case library
        case profile

        var id: Int { rawValue }
    }

    enum LibrarySection {
        case liked
        case history
    }

    @Published var selectedTab: Tab = .home

    #if DEBUG
    /// `-AuraPreviewTab 3` opens on that tab.
    init() {
        selectedTab = Tab(rawValue: UserDefaults.standard.integer(forKey: "AuraPreviewTab")) ?? .home
    }
    #endif
    /// A mood picked outside Discover (for example on Home) that Discover should select.
    @Published var pendingMoodKey: String?
    /// The Library section another tab asked for.
    @Published var pendingLibrarySection: LibrarySection?
    /// Counts requests to show the water page of Reminders.
    @Published private(set) var waterRequests = 0
    /// The song whose detail sheet is open.
    @Published var presentedSong: SongSuggestion?
    @Published var showsNotifications = false
    /// Counts requests to clear the screen; a tab that presents a sheet of
    /// its own closes it when this changes.
    @Published private(set) var sheetCloseRequests = 0

    func show(_ song: SongSuggestion) {
        AuraHaptics.tap()
        showsNotifications = false
        presentedSong = song
    }

    /// Puts sheets away, for something that must not appear beneath one.
    func closeSheets() {
        presentedSong = nil
        showsNotifications = false
        sheetCloseRequests += 1
    }

    func openNotifications() {
        guard !showsNotifications else { return }
        closeSheets()
        Task { @MainActor in
            // A sheet asked for while another is still leaving may not come up,
            // or not close again.
            for _ in 0..<40 where Self.hasSheet { try? await Task.sleep(for: .milliseconds(50)) }
            showsNotifications = true
        }
    }

    private static var hasSheet: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
            .contains { $0.presentedViewController != nil }
    }

    func openDiscover(moodKey: String? = nil) {
        pendingMoodKey = moodKey
        selectedTab = .discover
    }

    func openWater() {
        closeSheets()
        waterRequests += 1
        selectedTab = .reminders
    }

    func openLibrary(_ section: LibrarySection? = nil) {
        pendingLibrarySection = section
        selectedTab = .library
    }
}

// MARK: - Screen

nonisolated private enum AuraScreenSpace {
    static let name = "auraScreen"
}

/// Whether a screen's large title has scrolled away. Only the wash and the
/// compact bar read it, so scrolling never re-evaluates the page itself.
@Observable
private final class AuraScreenScroll {
    var hasLeftTitle = false
}

/// The frame every tab shares: canvas, a soft aura at the top, a large serif
/// title that scrolls with the content and a compact bar that takes over once
/// the title has scrolled away.
struct AuraScreen<Accessory: View, Content: View>: View {
    var eyebrow: String? = nil
    let title: String
    var subtitle: String? = nil
    /// Shown in the compact bar; defaults to `title`.
    var compactTitle: String? = nil
    var palette: AuraPalette = .sunrise
    var spacing: CGFloat = AuraLayout.sectionSpacing
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    @State private var scroll = AuraScreenScroll()

    var body: some View {
        ZStack(alignment: .top) {
            Color.auraCanvas
                .ignoresSafeArea()

            AuraScreenWash(palette: palette, scroll: scroll)

            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    header
                    content()
                }
                .padding(.horizontal, AuraLayout.pagePadding)
                .padding(.top, 10)
                .padding(.bottom, 20)
                .auraColumn()
                .overlay(alignment: .top) {
                    AuraCompactBar(title: compactTitle ?? title, scroll: scroll)
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .auraScrollsToFocusedField()
        }
        .coordinateSpace(.named(AuraScreenSpace.name))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                // Ink rather than accent or soft grey: this text sits on the
                // page wash, where tinted colours lose their contrast.
                if let eyebrow {
                    Text(eyebrow)
                        .auraEyebrow(Color.auraInk.opacity(0.72))
                }

                Text(title)
                    .font(.auraLargeTitle)
                    .foregroundStyle(Color.auraInk)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle {
                    Text(subtitle)
                        .font(.body)
                        .foregroundStyle(Color.auraInk.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            accessory()
        }
    }
}

/// The page's aura, turned down once the title has left and body text scrolls
/// across it instead.
private struct AuraScreenWash: View {
    let palette: AuraPalette
    let scroll: AuraScreenScroll

    var body: some View {
        AuraPageWash(palette: palette, isDimmed: scroll.hasLeftTitle)
            .animation(.easeInOut(duration: 0.35), value: scroll.hasLeftTitle)
    }
}

/// Lives at the top of the scrolling content and pins itself to the top of the
/// screen, fading in as the large title leaves. Position and opacity follow
/// the scroll by geometry alone.
private struct AuraCompactBar: View {
    let title: String
    let scroll: AuraScreenScroll

    var body: some View {
        Text(title)
            .font(.system(.headline, design: .serif))
            .foregroundStyle(Color.auraInk)
            .lineLimit(1)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(alignment: .bottom) {
                Rectangle()
                    .fill(.regularMaterial)
                    // Tall enough to reach past the status bar and anything
                    // inset above the page, and past the sides in landscape.
                    .frame(height: 400)
                    .overlay(alignment: .bottom) { AuraDivider() }
                    .padding(.horizontal, -120)
            }
            .contentShape(Rectangle())
            // Keeps taps on the bar from reaching what has scrolled beneath it.
            .onTapGesture {}
            .allowsHitTesting(scroll.hasLeftTitle)
            .visualEffect { content, proxy in
                let scrolled = -proxy.frame(in: .named(AuraScreenSpace.name)).minY
                return content
                    .offset(y: max(scrolled, 0))
                    .opacity(min(max((scrolled - 36) / 28, 0), 1))
            }
            .accessibilityHidden(true)
            .background { titleSensor }
    }

    /// Notes when the title crosses the bar; scrolling in between costs nothing
    /// more than this one comparison.
    private var titleSensor: some View {
        GeometryReader { proxy in
            let hasLeft = proxy.frame(in: .named(AuraScreenSpace.name)).minY < -50

            Color.clear
                .onChange(of: hasLeft, initial: true) { _, value in
                    scroll.hasLeftTitle = value
                }
        }
        .allowsHitTesting(false)
    }
}

extension AuraScreen where Accessory == EmptyView {
    init(
        eyebrow: String? = nil,
        title: String,
        subtitle: String? = nil,
        compactTitle: String? = nil,
        palette: AuraPalette = .sunrise,
        spacing: CGFloat = AuraLayout.sectionSpacing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            eyebrow: eyebrow,
            title: title,
            subtitle: subtitle,
            compactTitle: compactTitle,
            palette: palette,
            spacing: spacing,
            accessory: { EmptyView() },
            content: content
        )
    }
}

// MARK: - Sheet

/// The frame for sheets and pushed forms: a title row with a close button over
/// scrolling content, on the same canvas as the tabs.
struct AuraSheet<Content: View>: View {
    var eyebrow: String? = nil
    let title: String
    var subtitle: String? = nil
    let closeLabel: String
    let onClose: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack(alignment: .top) {
            Color.auraCanvas
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            if let eyebrow {
                                Text(eyebrow)
                                    .auraEyebrow(.auraAccentText)
                            }
                            Text(title)
                                .font(.auraTitle1)
                                .foregroundStyle(Color.auraInk)
                                .fixedSize(horizontal: false, vertical: true)
                            if let subtitle {
                                Text(subtitle)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.auraInkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)

                        Spacer(minLength: 0)

                        AuraIconButton(systemName: "xmark", label: closeLabel, action: onClose)
                    }

                    content()
                }
                .padding(.horizontal, AuraLayout.pagePadding)
                .padding(.top, 24)
                .padding(.bottom, 32)
                .auraColumn()
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .auraScrollsToFocusedField()
        }
    }
}

// MARK: - Bottom action dock

/// A floating dock for a page's or sheet's main action (save, find, continue).
/// Use it as `.safeAreaInset(edge: .bottom, spacing: 0) { AuraBottomBar { … } }`;
/// on a tab it sits right above the floating tab bar.
struct AuraBottomBar<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(10)
            .frame(maxWidth: .infinity)
            .auraFloatingPanel(in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
            .auraColumn()
            .frame(maxWidth: .infinity)
            .background { AuraBottomFade() }
    }
}

/// Lets content fade out behind something that floats at the bottom, instead
/// of colliding with it.
struct AuraBottomFade: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color.auraCanvas.opacity(0), location: 0),
                .init(color: Color.auraCanvas.opacity(0.9), location: 0.32),
                .init(color: Color.auraCanvas, location: 0.6),
                .init(color: Color.auraCanvas, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .allowsHitTesting(false)
        // Where the fade is solid nothing shows through, so nothing may be
        // tapped through it either.
        .overlay {
            GeometryReader { proxy in
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {}
                    .frame(height: proxy.size.height * 0.68)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .accessibilityHidden(true)
        }
        // Last, so all of it reaches the edges of the screen.
        .ignoresSafeArea(edges: [.bottom, .horizontal])
    }
}

extension View {
    /// A frosted panel that floats above the page. The shadow belongs to the
    /// panel alone, so it does not fall under the labels on it.
    func auraFloatingPanel<Panel: InsettableShape>(in shape: Panel) -> some View {
        background(
            Material.regular.shadow(.drop(color: .black.opacity(0.14), radius: 20, y: 9)),
            in: shape
        )
        .overlay { shape.strokeBorder(Color.auraHairline, lineWidth: 1) }
    }
}

// MARK: - Tab bar

struct AuraTabItem: Identifiable {
    let tab: AppRouter.Tab
    let title: String
    let icon: String
    let selectedIcon: String
    var badge = 0

    var id: Int { tab.rawValue }
}

/// A capsule that floats above the content, with a highlight that slides to
/// the selected tab.
struct AuraFloatingTabBar: View {
    @Binding var selection: AppRouter.Tab
    let items: [AuraTabItem]

    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = item.tab == selection

                Button {
                    guard !isSelected else { return }
                    AuraHaptics.select()
                    selection = item.tab
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: isSelected ? item.selectedIcon : item.icon)
                            .font(.system(size: 19, weight: .semibold))
                            .frame(height: 24)
                            .overlay(alignment: .topTrailing) {
                                if item.badge > 0 {
                                    Text("\(min(item.badge, 99))")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .frame(minWidth: 16, minHeight: 16)
                                        .background(.auraSunrise, in: Capsule())
                                        .offset(x: 10, y: -4)
                                }
                            }
                        Text(item.title)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(isSelected ? Color.auraAccentText : Color.auraInkSoft)
                    .padding(.horizontal, 2)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.auraAccentSoft)
                                .matchedGeometryEffect(id: "highlight", in: highlight)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityValue(item.badge > 0 ? "\(item.badge)" : "")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Label(item.title, systemImage: item.selectedIcon)
                }
            }
        }
        .padding(6)
        .auraFloatingPanel(in: Capsule())
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: selection)
        .frame(maxWidth: 440)
        .padding(.horizontal, 16)
    }
}

// MARK: - Brand

/// The app icon's sunrise, redrawn for in-app use on splash, sign-in and about.
struct AuraBrandMark: View {
    var size: CGFloat = 84

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(rgb: 0xFFB98A), Color(rgb: 0xFFD7A6), Color(rgb: 0x86C3F7)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: "sun.max.fill")
                .font(.system(size: size * 0.50, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .offset(x: -size * 0.10, y: -size * 0.10)

            Image(systemName: "music.note")
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundStyle(.white)
                .offset(x: size * 0.10, y: size * 0.08)
                .shadow(color: Color(rgb: 0xD9703A).opacity(0.35), radius: size * 0.05, y: size * 0.02)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .strokeBorder(.white.opacity(0.55), lineWidth: max(1, size * 0.018))
        }
        .shadow(color: Color(rgb: 0xE8823F).opacity(0.28), radius: size * 0.22, y: size * 0.10)
        .accessibilityHidden(true)
    }
}
