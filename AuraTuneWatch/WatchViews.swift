import SwiftUI

private let water = Color(red: 0.30, green: 0.84, blue: 0.90)
private let sunrise = Color(red: 0.94, green: 0.41, blue: 0.25)

struct WatchHomeView: View {
    @ObservedObject private var link = PhoneLink.shared
    private var isEnglish: Bool { link.state.isEnglish }

    var body: some View {
        NavigationStack {
            List {
                if link.state.isSignedIn {
                    waterRow
                    if let song = link.state.song {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(isEnglish ? "Today's song" : "Günün şarkısı", systemImage: "music.note")
                                .font(.caption2).foregroundStyle(sunrise)
                            Text(song.title).font(.headline).lineLimit(2)
                            Text(song.artist).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    Section(isEnglish ? "Friends" : "Arkadaşlar") {
                        ForEach(link.state.friends) { friend in
                            NavigationLink(value: friend) { FriendRow(friend: friend) }
                        }
                        if link.state.friends.isEmpty {
                            Text(isEnglish ? "Add friends on your iPhone." : "iPhone'undan arkadaş ekle.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Text(isEnglish ? "Open AuraTune on your iPhone and sign in." : "iPhone'unda AuraTune'u açıp giriş yap.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("AuraTune")
            .navigationDestination(for: WatchState.Friend.self) { FriendPage(id: $0.id) }
        }
    }

    private var waterRow: some View {
        HStack(spacing: 12) {
            WaterRing(glasses: link.glassesToday, goal: link.state.goal)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(link.glassesToday)/\(link.state.goal)").font(.title3.bold())
                Text(isEnglish ? "glasses" : "bardak").font(.caption2).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { link.send(.logGlass) } label: {
                Image(systemName: "plus").font(.headline).frame(width: 40, height: 40)
                    .background(water.opacity(0.25), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(link.isBusy)
            .accessibilityLabel(isEnglish ? "Log a glass" : "Bir bardak ekle")
        }
        .padding(.vertical, 6)
    }
}

private struct WaterRing: View {
    let glasses: Int
    let goal: Int

    var body: some View {
        ZStack {
            Circle().stroke(water.opacity(0.22), lineWidth: 5)
            Circle().trim(from: 0, to: min(1, Double(glasses) / Double(max(1, goal))))
                .stroke(water, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring, value: glasses)
            Image(systemName: "drop.fill").foregroundStyle(water)
        }
        .padding(3)
        .accessibilityHidden(true)
    }
}

private struct FriendRow: View {
    let friend: WatchState.Friend

    var body: some View {
        HStack {
            if let emoji = friend.emoji { Text(emoji).accessibilityHidden(true) }
            Text(friend.name).lineLimit(1)
            Spacer(minLength: 4)
            if let glasses = friend.glasses, let goal = friend.goal {
                Label("\(glasses)/\(goal)", systemImage: "drop.fill")
                    .labelStyle(.titleAndIcon).font(.caption).foregroundStyle(water)
            }
        }
    }
}

private struct FriendPage: View {
    let id: String
    @ObservedObject private var link = PhoneLink.shared
    private var isEnglish: Bool { link.state.isEnglish }

    var body: some View {
        ScrollView {
            if let friend = link.state.friends.first(where: { $0.id == id }) {
                VStack(spacing: 10) {
                    if let glasses = friend.glasses, let goal = friend.goal {
                        WaterRing(glasses: glasses, goal: goal).frame(width: 60, height: 60)
                        Text(isEnglish ? "\(glasses) of \(goal) glasses" : "\(glasses) / \(goal) bardak").font(.headline)
                    }
                    if let like = friend.latestLike {
                        Label(like, systemImage: "heart.fill").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Button { link.send(.remindWater, to: id) } label: {
                        Label(isEnglish ? "Remind water" : "Su hatırlat", systemImage: "drop.fill")
                    }
                    .tint(water)
                    Button { link.send(.sendSong, to: id) } label: {
                        Label(isEnglish ? "Send today's song" : "Günün şarkısını gönder", systemImage: "music.note")
                    }
                    .tint(sunrise)
                    .disabled(link.state.song == nil)
                    if link.isBusy { ProgressView() }
                }
                .disabled(link.isBusy)
                .navigationTitle(friend.name)
            }
        }
        .alert(link.reply?.message ?? "", isPresented: Binding(get: { link.reply != nil }, set: { if !$0 { link.reply = nil } })) {
            Button("OK") {}
        }
    }
}
