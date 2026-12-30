import AppIntents
import SwiftUI
import UIKit
import WidgetKit

struct RadioWidgetEntry: TimelineEntry {
    let date: Date
    let state: RadioWidgetSharedState
    let artData: Data?
}

struct RadioWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> RadioWidgetEntry {
        RadioWidgetEntry(date: Date(), state: .initial, artData: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (RadioWidgetEntry) -> Void) {
        let state = RadioSharedStore.shared.loadState()
        let art = RadioSharedStore.shared.loadAlbumArtData()
        completion(RadioWidgetEntry(date: Date(), state: state, artData: art))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RadioWidgetEntry>) -> Void) {
        Task {
            let (snap, artData) = await RadioNowPlayingService.shared.fetchNowPlaying(force: false)
            var state = RadioSharedStore.shared.loadState()
            state.snapshot = snap
            let now = Date()
            let entry = RadioWidgetEntry(date: now, state: state, artData: artData ?? RadioSharedStore.shared.loadAlbumArtData())
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 2, to: now) ?? now.addingTimeInterval(120)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}

struct RadioWidgetView: View {
    let entry: RadioWidgetEntry
    @Environment(\.widgetFamily) private var family

    private var statusText: String {
        let listeners = entry.state.snapshot.listeners
        let suffix = listeners > 0 ? " • 👥 \(listeners)" : ""
        if entry.state.isBuffering { return "● BUFFERING STREAM..." }
        if entry.state.isPlaying && entry.state.isMuted { return "● ON AIR (MUTED)\(suffix)" }
        if entry.state.isPlaying { return "● ON AIR — LIVE\(suffix)" }
        return "📻 MIKE'S RADIO • TAP ▶ TO LISTEN"
    }

    private var statusColor: Color {
        if entry.state.isBuffering { return Color(red: 1.0, green: 0.835, blue: 0.31) }
        if entry.state.isPlaying && !entry.state.isMuted { return Color(red: 0.0, green: 0.902, blue: 0.463) }
        return Color(red: 0.0, green: 0.898, blue: 1.0)
    }

    var body: some View {
        let snap = entry.state.snapshot
        let elapsed = snap.currentElapsedSec(at: entry.date)
        let progress = snap.progressFraction(at: entry.date)

        VStack(spacing: 8) {
            // Top Row: Album Art + Track Metadata + Mute & Play Controls
            HStack(spacing: 10) {
                albumArtView
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(red: 0, green: 0.898, blue: 1.0).opacity(0.75), lineWidth: 1.2)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusText)
                        .font(.system(size: 9.5, weight: .heavy))
                        .foregroundColor(statusColor)
                        .lineLimit(1)
                    Text(snap.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(snap.subtitleLine)
                        .font(.system(size: 11))
                        .foregroundColor(Color(red: 0.77, green: 0.73, blue: 0.88))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    muteButton
                    playButton
                }
            }

            // Progress Row: Elapsed | Neon Progress Bar | Duration
            HStack(spacing: 6) {
                Text(snap.durationSec > 0 ? NowPlayingSnapshot.formatMMSS(elapsed) : "LIVE")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0, green: 0.898, blue: 1.0))

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.486, green: 0.302, blue: 1.0), Color(red: 0, green: 0.898, blue: 1.0)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(6, geo.size.width * CGFloat(snap.durationSec > 0 ? progress : (entry.state.isPlaying ? 1.0 : 0.0))))
                    }
                }
                .frame(height: 5)

                Text(snap.durationSec > 0 ? NowPlayingSnapshot.formatMMSS(snap.durationSec) : "24/7")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.62, green: 0.58, blue: 0.72))
            }

            // Neon 18-Band Visualizer Strip (Tap to Refresh)
            visualizerStrip
        }
        .padding(12)
        .widgetBackground()
    }

    @ViewBuilder
    private var albumArtView: some View {
        if let data = entry.artData, let img = UIImage(data: data) {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.486, green: 0.302, blue: 1.0), Color(red: 0.09, green: 0.05, blue: 0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text("📻").font(.system(size: 26))
            }
        }
    }

    @ViewBuilder
    private var muteButton: some View {
        if #available(iOS 17.0, *) {
            Button(intent: ToggleRadioMuteIntent()) {
                muteLabel
            }
            .buttonStyle(.plain)
        } else {
            Link(destination: URL(string: "mikesradio://mute")!) {
                muteLabel
            }
        }
    }

    private var muteLabel: some View {
        Text(entry.state.isMuted ? "🔇" : "🔊")
            .font(.system(size: 13))
            .frame(width: 32, height: 32)
            .background(Color(red: 0.13, green: 0.08, blue: 0.25))
            .clipShape(Circle())
            .overlay(Circle().stroke(Color(red: 0.486, green: 0.302, blue: 1.0).opacity(0.7), lineWidth: 1))
    }

    @ViewBuilder
    private var playButton: some View {
        if #available(iOS 17.0, *) {
            Button(intent: ToggleRadioPlayIntent()) {
                playLabel
            }
            .buttonStyle(.plain)
        } else {
            Link(destination: URL(string: "mikesradio://play")!) {
                playLabel
            }
        }
    }

    private var playLabel: some View {
        Text(entry.state.isPlaying ? "❚❚" : "▶")
            .font(.system(size: 16, weight: .bold))
            .foregroundColor(.white)
            .frame(width: 42, height: 42)
            .background(
                LinearGradient(
                    colors: [Color(red: 1.0, green: 0.18, blue: 0.576), Color(red: 0.486, green: 0.302, blue: 1.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(Circle())
            .overlay(Circle().stroke(Color(red: 0, green: 0.898, blue: 1.0).opacity(0.85), lineWidth: 1.2))
    }

    private var visualizerStrip: some View {
        let active = entry.state.isPlaying && !entry.state.isMuted
        let heights: [CGFloat] = active
            ? [0.45, 0.72, 0.88, 0.64, 0.92, 0.78, 0.55, 0.84, 0.96, 0.70, 0.60, 0.86, 0.74, 0.52, 0.68, 0.44, 0.38, 0.30]
            : [0.18, 0.24, 0.32, 0.22, 0.28, 0.35, 0.26, 0.20, 0.30, 0.24, 0.18, 0.26, 0.22, 0.18, 0.24, 0.16, 0.14, 0.12]

        let strip = HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<heights.count, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 1.0, green: 0.835, blue: 0.31),
                                Color(red: 1.0, green: 0.18, blue: 0.576),
                                Color(red: 0.486, green: 0.302, blue: 1.0),
                                Color(red: 0.0, green: 0.898, blue: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: max(5, heights[idx] * (family == .systemLarge ? 72 : 30)))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background(Color(red: 0.04, green: 0.02, blue: 0.09))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color(red: 0, green: 0.898, blue: 1.0).opacity(active ? 0.55 : 0.25), lineWidth: 1)
        )

        return Group {
            if #available(iOS 17.0, *) {
                Button(intent: RefreshRadioNowPlayingIntent()) { strip }.buttonStyle(.plain)
            } else {
                strip
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func widgetBackground() -> some View {
        let bg = LinearGradient(
            colors: [Color(red: 0.086, green: 0.051, blue: 0.18), Color(red: 0.039, green: 0.02, blue: 0.078)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        if #available(iOS 17.0, *) {
            containerBackground(bg, for: .widget)
        } else {
            background(bg)
        }
    }
}

struct MikesRadioPlayerWidget: Widget {
    let kind: String = RadioSharedConstants.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: RadioWidgetProvider()) { entry in
            RadioWidgetView(entry: entry)
        }
        .configurationDisplayName("Mike's Radio Live Player")
        .description("Listen to Mike's Radio straight from your Home Screen with live album art, track progress, and controls.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

@main
struct MikesRadioWidgetBundle: WidgetBundle {
    var body: some Widget {
        MikesRadioPlayerWidget()
    }
}
