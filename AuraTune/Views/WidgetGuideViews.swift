import SwiftUI
import WidgetKit

enum WidgetKindInfo: String, Identifiable {
    case water, daily

    var id: String { rawValue }
    var systemKind: String { self == .water ? WidgetStore.Kind.water : WidgetStore.Kind.daily }

    func name(isEnglish: Bool) -> String {
        switch self {
        case .water: return isEnglish ? "Water" : "Su Takibi"
        case .daily: return isEnglish ? "Today's Pick" : "Günün Önerisi"
        }
    }
}

// MARK: - Card

/// Shows the widget as it would look right now and leads to how it is added. iOS lets
/// nobody but the user place a widget, so there is no button that does it.
struct WidgetPromoCard: View {
    let kind: WidgetKindInfo
    let isEnglish: Bool
    @EnvironmentObject private var remindersManager: RemindersManager
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isInstalled = false
    @State private var showsGuide = false

    var body: some View {
        let layout = dynamicTypeSize >= .xxxLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 16))

        layout {
            WidgetPreview(kind: kind, isEnglish: isEnglish, style: .small)
                .frame(width: 136, height: 136)

            VStack(alignment: .leading, spacing: 8) {
                if isInstalled {
                    AuraBadge(text: isEnglish ? "Added" : "Ekli", systemImage: "checkmark", tint: .auraPositive)
                }
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Color.auraInkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    AuraHaptics.tap()
                    showsGuide = true
                } label: {
                    Text(isEnglish ? "Add widget" : "Widget ekle")
                }
                .buttonStyle(AuraSecondaryButtonStyle(
                    tint: kind == .water ? .auraWater : .auraAccent,
                    height: AuraLayout.minTap
                ))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .auraCard(padding: 16)
        .sheet(isPresented: $showsGuide) {
            WidgetGuideSheet(kind: kind, isEnglish: isEnglish)
                .environmentObject(remindersManager)
        }
        .onAppear(perform: checkInstalled)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkInstalled() }
        }
    }

    private var message: String {
        switch kind {
        case .water:
            return isEnglish
                ? "Add a glass from your Home or Lock Screen, without opening the app."
                : "Ana ekrandan ya da kilit ekranından, uygulamayı açmadan bardak ekle."
        case .daily:
            return isEnglish
                ? "Every day's song, with its cover, on your Home and Lock Screen."
                : "Her günün şarkısı, kapağıyla ana ekranında ve kilit ekranında."
        }
    }

    private func checkInstalled() {
        let systemKind = kind.systemKind
        WidgetCenter.shared.getCurrentConfigurations { result in
            let found = (try? result.get())?.contains { $0.kind == systemKind } ?? false
            Task { @MainActor in isInstalled = found }
        }
    }
}

// MARK: - Guide

struct WidgetGuideSheet: View {
    let kind: WidgetKindInfo
    let isEnglish: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var showsLockScreen = false

    private var steps: [String] { showsLockScreen ? lockScreenSteps : homeScreenSteps }

    private var lockScreenSteps: [String] {
        let name = kind.name(isEnglish: isEnglish)
        return isEnglish
            ? [
                "Touch and hold your Lock Screen, then tap Customize.",
                "Choose Lock Screen and tap the widget area near the clock.",
                "Find AuraTune in the list and tap the “\(name)” widget you like.",
                "Close the list and tap Done."
            ]
            : [
                "Kilit ekranına basılı tut, ardından Özelleştir'e dokun.",
                "Kilitli Ekran'ı seç ve saatin yakınındaki araç takımı alanına dokun.",
                "Listede AuraTune'u bul, beğendiğin “\(name)” widget'ına dokun.",
                "Listeyi kapat ve Bitti'ye dokun."
            ]
    }

    private var homeScreenSteps: [String] {
        let name = kind.name(isEnglish: isEnglish)
        return isEnglish
            ? [
                "Touch and hold an empty spot on your Home Screen until the icons jiggle.",
                "Tap Edit in the top corner, then Add Widget.",
                "Search for AuraTune and swipe to “\(name)”.",
                "Pick a size and tap Add Widget."
            ]
            : [
                "Ana ekranda boş bir yere, simgeler titreyene kadar basılı tut.",
                "Üst köşedeki Düzenle'ye, ardından Araç Takımı Ekle'ye dokun.",
                "AuraTune'u ara ve “\(name)” sayfasına kaydır.",
                "Boyutunu seç ve Araç Takımı Ekle'ye dokun."
            ]
    }

    var body: some View {
        AuraSheet(
            // In capitals: Turkish upper-casing would dot the I.
            eyebrow: "WIDGET",
            title: kind.name(isEnglish: isEnglish),
            subtitle: isEnglish ? "Ready in four short steps" : "Dört kısa adımda hazır",
            closeLabel: isEnglish ? "Close" : "Kapat",
            onClose: { dismiss() }
        ) {
            AuraSegmentedControl(selection: $showsLockScreen, segments: [
                AuraSegment(value: false, title: isEnglish ? "Home Screen" : "Ana ekran"),
                AuraSegment(value: true, title: isEnglish ? "Lock Screen" : "Kilit ekranı")
            ])

            WidgetPreview(kind: kind, isEnglish: isEnglish, style: showsLockScreen ? .lockScreen : .medium)
                .frame(maxWidth: 350)
                .frame(height: 164)
                .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text("\(index + 1)")
                            .font(.auraNumeral(.headline))
                            .foregroundStyle(kind == .water ? Color.auraWater : Color.auraAccentText)
                            .frame(minWidth: 18)
                        Text(step)
                            .font(.body)
                            .foregroundStyle(Color.auraInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .auraCard()
        }
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Preview

/// The widget itself, drawn with the same views and the same data.
private struct WidgetPreview: View {
    enum Style { case small, medium, lockScreen }

    let kind: WidgetKindInfo
    let isEnglish: Bool
    let style: Style
    /// Redraws the preview when a glass is logged.
    @EnvironmentObject private var remindersManager: RemindersManager
    @State private var daily = WidgetStore.daily

    var body: some View {
        // Every minute, so that the next song, reminder and time also appear on a page left open.
        TimelineView(.everyMinute) { context in
            preview(at: context.date)
        }
        .onAppear { daily = WidgetStore.daily }
        .onReceive(WidgetPublisher.dailyDidChange) { daily = WidgetStore.daily }
    }

    private func preview(at date: Date) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

        return content(at: date)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { art(at: date) }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.12), lineWidth: 1) }
            .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
            .dynamicTypeSize(.large)
            // The art reaches past the clipped edge and would take taps meant for its neighbours.
            .allowsHitTesting(false)
            .contentShape(.accessibility, shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isEnglish ? "Widget preview" : "Widget önizlemesi")
    }

    @ViewBuilder private func content(at date: Date) -> some View {
        let water = water(at: date)
        let song = song(at: date)

        switch (kind, style) {
        case (.water, .small): WaterWidgetSmall(values: water) { $0 }
        case (.water, .medium): WaterWidgetMedium(values: water) { $0 }
        case (.daily, .small): DailyWidgetSmall(song: song, isEnglish: isEnglish)
        case (.daily, .medium): DailyWidgetMedium(song: song, isEnglish: isEnglish) { $0 }
        case (_, .lockScreen): lockScreen(water: water, song: song, date: date)
        }
    }

    private func lockScreen(water: WaterWidgetValues, song: DailyWidgetState.Song, date: Date) -> some View {
        VStack(spacing: 6) {
            Text(date, style: .time)
                .font(.system(size: 44, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.9))
                .environment(\.locale, Locale(identifier: isEnglish ? "en_US" : "tr_TR"))
            HStack(spacing: 14) {
                Group {
                    switch kind {
                    case .water: WaterLockRectangle(values: water) { $0 }
                    case .daily: DailyLockRectangle(song: song, isEnglish: isEnglish)
                    }
                }
                .frame(maxWidth: 176)
                Group {
                    switch kind {
                    case .water: WaterLockCircle(values: water)
                    case .daily: DailyLockCircle(song: song, isEnglish: isEnglish)
                    }
                }
                .frame(width: 66, height: 66)
                .background(.white.opacity(0.14), in: Circle())
            }
            .frame(height: 70)
        }
    }

    @ViewBuilder private func art(at date: Date) -> some View {
        switch (kind, style) {
        case (_, .lockScreen):
            LinearGradient(
                colors: [Color(rgb: 0x3A3358), Color(rgb: 0x16141F)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case (.water, _): WaterWidgetArt(progress: water(at: date).progress)
        case (.daily, .small): DailyWidgetSmallArt(song: song(at: date))
        case (.daily, _): DailyWidgetGlow(song: song(at: date))
        }
    }

    private func water(at date: Date) -> WaterWidgetValues {
        let settings = remindersManager.waterSettings
        let state = WaterWidgetState(
            isEnglish: isEnglish,
            goalGlasses: settings.dailyGoalGlasses,
            maximumGlasses: settings.maximumGlasses,
            glasses: settings.glassesToday,
            day: settings.lastLogDate,
            reminderMinutes: remindersManager.scheduledWaterMinutes
        )
        return WaterWidgetValues(state: state, log: WidgetGlassLog(), date: date)
    }

    private func song(at date: Date) -> DailyWidgetState.Song {
        daily?.song(at: date) ?? .placeholder(isEnglish: isEnglish)
    }
}
