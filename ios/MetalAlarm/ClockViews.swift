import SwiftUI
import UIKit

/// Forged iron clock with blade hands. Every layer is a 500-unit square centered on the pivot,
/// so rotating a hand image rotates the blade. The blood engine reads this view's frame to find the blade tips.
struct ClockFace: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var lowPower = false

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion || lowPower ? 1 : 1.0 / 30)) { tl in
            GeometryReader { geo in
                let c = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: tl.date)
                let s = Double(c.second ?? 0) + (reduceMotion || lowPower ? 0 : Double(c.nanosecond ?? 0) / 1e9)
                let m = Double(c.minute ?? 0) + s / 60
                let h = Double((c.hour ?? 0) % 12) + m / 60
                let u = geo.size.width / 500
                ZStack {
                    art("face").resizable().scaledToFit()
                    hand("hand-hour", h * 30, u)
                    hand("hand-min", m * 6, u)
                    hand("hand-sec", s * 6, u)
                    art("cap").resizable().scaledToFit()
                    art("glass").resizable().scaledToFit()
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { FX.shared.clockRect = $0 }
        .accessibilityElement()
        .accessibilityLabel("Clock")
    }

    private func hand(_ name: String, _ deg: Double, _ u: CGFloat) -> some View {
        art(name).resizable().scaledToFit()
            .rotationEffect(.degrees(deg))
            .shadow(color: .black.opacity(0.55), radius: 1.5 * u, x: 3 * u, y: 5 * u)
    }
}

struct ClockStage: View {
    var lowPower = false
    var body: some View {
        ClockFace(lowPower: lowPower)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

struct Readout: View {
    @EnvironmentObject var store: Store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let now = tl.date
            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(clockTime(now))
                        .font(Theme.heavy(96))
                        .monospacedDigit()
                        .shadow(color: Theme.bloodHi.opacity(0.35), radius: 16)
                    Text(amPM(now))
                        .font(Theme.heavy(34))
                        .foregroundStyle(Theme.bloodHi)
                }
                .foregroundStyle(Theme.bone)
                Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(Theme.gothic(24))
                    .foregroundStyle(Theme.ash)
                status(now)
                    .padding(.top, 8)
                if let o = store.nextOmen(after: now) {
                    let same = Calendar.current.isDate(o.date, inSameDayAs: now)
                    (Text("Next omen ") + Text("\(same ? "" : o.date.formatted(.dateTime.weekday(.abbreviated)) + " ")\(clockTime(o.date)) \(amPM(o.date))").bold().foregroundColor(Theme.bone) + Text(" · \(o.omen.title)"))
                        .font(Theme.body(18))
                        .foregroundStyle(Theme.ash)
                }
            }
        }
    }

    @ViewBuilder
    private func status(_ now: Date) -> some View {
        HStack(spacing: 10) {
            if let s = store.snoozeUntil {
                Pill(text: "Snoozing", on: true)
                Text("Back at \(clockTime(s)) \(amPM(s))")
            } else if store.settings.armed, let a = store.occurrences(after: now, count: 1).first {
                Pill(text: "Armed", on: true)
                Text("\(a.formatted(.dateTime.weekday(.abbreviated))) \(clockTime(a)) \(amPM(a)) · tolls in \(until(a.timeIntervalSince(now)))")
            } else if store.settings.armed {
                Pill(text: "Armed", on: true)
                Text("Pick at least one day")
            } else {
                Pill(text: "Off")
                Text("No alarm armed")
            }
        }
        .font(Theme.body(19))
        .foregroundStyle(Theme.bone)
    }

    private func until(_ secs: TimeInterval) -> String {
        let mins = Int((secs / 60).rounded(.up))
        return mins >= 60 ? "\(mins / 60)h \(mins % 60)m" : "\(mins)m"
    }
}

struct Backdrop: View {
    let image: UIImage?

    var body: some View {
        ZStack {
            Theme.void
            RadialGradient(colors: [Color(hex: 0x1E1012), Theme.void], center: .init(x: 0.5, y: 0.3), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color(red: 0.35, green: 0.03, blue: 0.05).opacity(0.35), .clear], center: .init(x: 0.5, y: 0.28), startRadius: 0, endRadius: 300)
            if let image {
                Color.clear
                    .overlay(
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .grayscale(1)
                            .contrast(1.25)
                            .brightness(-0.1)
                            .opacity(0.32)
                    )
                    .clipped()
            }
            LinearGradient(colors: [.clear, Theme.void], startPoint: .center, endPoint: .bottom)
            RadialGradient(colors: [.clear, Theme.bloodDark.opacity(0.45)], center: .center, startRadius: 200, endRadius: 700)
        }
        .ignoresSafeArea()
    }
}
