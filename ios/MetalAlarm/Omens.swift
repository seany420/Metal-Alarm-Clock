import SwiftUI
import AVFoundation
import UserNotifications

/// A crow-call reminder: the crow caws 3 times at this time on the chosen days.
struct Omen: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var hour = 12
    var minute = 0
    var label = ""
    /// Index 0 is Sunday, matching Calendar's weekday - 1.
    var days: [Bool] = Array(repeating: true, count: 7)
    var on = true

    var title: String { label.isEmpty ? "Crow call" : label }

    func next(after from: Date) -> Date? {
        guard on, days.contains(true) else { return nil }
        let cal = Calendar.current
        for i in 0..<8 {
            guard let day = cal.date(byAdding: .day, value: i, to: from),
                  let d = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { continue }
            if d > from && days[cal.component(.weekday, from: d) - 1] { return d }
        }
        return nil
    }
}

/// Schedules omens as repeating local notifications with the crow sound, so they caw even with the
/// phone locked or the app closed. When the app is open it shows its own banner and flock instead.
final class OmenCenter: ObservableObject {
    static let shared = OmenCenter()
    static let soundName = "crow-caw.caf"
    private static let prefix = "omen-"

    @Published var showing: (title: String, at: Date)?
    private var player: AVAudioPlayer?
    private var hideTask: DispatchWorkItem?

    func reschedule(_ omens: [Omen]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { reqs in
            center.removePendingNotificationRequests(withIdentifiers: reqs.map(\.identifier).filter { $0.hasPrefix(Self.prefix) })
            var budget = 50 // iOS keeps at most 64 pending; leave room for the alarm's own
            for o in omens where o.on {
                for (i, on) in o.days.enumerated() where on && budget > 0 {
                    let c = UNMutableNotificationContent()
                    c.title = "The crow calls"
                    c.body = o.title
                    c.sound = UNNotificationSound(named: UNNotificationSoundName(Self.soundName))
                    c.userInfo = ["omen": o.title]
                    c.interruptionLevel = .timeSensitive
                    let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: o.hour, minute: o.minute, weekday: i + 1), repeats: true)
                    center.add(UNNotificationRequest(identifier: "\(Self.prefix)\(o.id)-\(i)", content: c, trigger: trigger))
                    budget -= 1
                }
            }
        }
    }

    /// The in-app version: caw, crows across the screen, and the note on screen until dismissed.
    func fire(_ title: String) {
        caw()
        FX.shared.summon(crowsOnly: true)
        showing = (title, Date())
        hideTask?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.showing = nil }
        hideTask = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: w)
    }

    func dismiss() { hideTask?.cancel(); showing = nil }

    func caw() {
        guard let url = Bundle.main.url(forResource: "crow-caw", withExtension: "caf") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 1
        player?.play()
    }
}

/// The note that stays up after an omen goes off.
struct OmenBanner: View {
    @ObservedObject var center = OmenCenter.shared

    var body: some View {
        if let s = center.showing {
            VStack(spacing: 6) {
                Text("THE CROW CALLS · \(clockTime(s.at)) \(amPM(s.at))")
                    .font(Theme.title(13)).tracking(3).foregroundStyle(Theme.bloodHi)
                Text(s.title)
                    .font(Theme.gothic(32)).multilineTextAlignment(.center).foregroundStyle(Theme.bone)
                Button("Dismiss") { center.dismiss() }
                    .buttonStyle(BloodButtonStyle())
            }
            .padding(16)
            .frame(maxWidth: 460)
            .background(LinearGradient(colors: [Color(hex: 0x1C0A0C), Color(hex: 0x080405)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.bloodHi, lineWidth: 1))
            .shadow(color: Theme.bloodHi.opacity(0.35), radius: 24)
            .padding(.horizontal, 16)
            .padding(.top, 50)
            .frame(maxHeight: .infinity, alignment: .top)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isModal)
        }
    }
}

struct OmensSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("hourCaw") private var hourCaw = false
    @State private var newTime = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var newLabel = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("A crow caws 3 times at each time you set and your note pops up. It works with the phone locked, as long as notifications are on for Metal Alarm.")
                        .font(Theme.body(19)).foregroundStyle(Theme.ash)

                    VStack(spacing: 12) {
                        DatePicker("Time", selection: $newTime, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                        TextField("What's it for?", text: $newLabel)
                            .font(Theme.body(20))
                            .padding(12)
                            .background(Theme.void, in: RoundedRectangle(cornerRadius: 6))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
                        Button("Add omen") { add() }
                            .buttonStyle(BloodButtonStyle(primary: true))
                            .frame(maxWidth: .infinity)
                    }
                    .padding(14)
                    .background(Theme.crypt.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))

                    ForEach($store.omens) { $o in OmenRow(omen: $o) { store.omens.removeAll { $0.id == o.id } } }

                    HStack(spacing: 10) {
                        Button("Hear the crow") { OmenCenter.shared.caw() }.buttonStyle(BloodButtonStyle())
                        Button("Summon the flock") { dismiss(); FX.shared.summon(); FX.shared.sprayAll(); if hourCaw { OmenCenter.shared.caw() } }
                            .buttonStyle(BloodButtonStyle())
                    }
                    Toggle(isOn: $hourCaw) {
                        Text("Caw when the bats and crows fly at the top of each hour").font(Theme.body(19))
                    }
                    .tint(Theme.blood)
                }
                .padding(16)
            }
            .background(Theme.void.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .principal) { Text("Crow Omens").font(Theme.title(22)).tracking(2).foregroundStyle(Theme.bone) }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func add() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: newTime)
        store.omens.append(Omen(hour: c.hour ?? 12, minute: c.minute ?? 0, label: newLabel.trimmingCharacters(in: .whitespaces)))
        newLabel = ""
    }
}

private struct OmenRow: View {
    @Binding var omen: Omen
    let remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                let d = Calendar.current.date(bySettingHour: omen.hour, minute: omen.minute, second: 0, of: Date()) ?? Date()
                Text("\(clockTime(d)) \(amPM(d))").font(Theme.heavy(28)).monospacedDigit()
                Text(omen.title).font(Theme.body(20)).lineLimit(2)
                Spacer(minLength: 0)
            }
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let on = omen.days[i]
                    Button { omen.days[i].toggle() } label: {
                        Text(Calendar.current.veryShortWeekdaySymbols[i])
                            .font(Theme.heavy(16))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(on ? Theme.bone : Theme.ash)
                            .background(on ? Theme.bloodDark : Theme.void, in: RoundedRectangle(cornerRadius: 5))
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(on ? Theme.bloodHi : Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Calendar.current.weekdaySymbols[i])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack {
                Toggle("On", isOn: $omen.on).labelsHidden().tint(Theme.blood)
                Text(omen.on ? "On" : "Off").font(Theme.semi(18)).foregroundStyle(Theme.ash)
                Spacer()
                Button("Remove", role: .destructive, action: remove).buttonStyle(BloodButtonStyle())
            }
        }
        .padding(14)
        .opacity(omen.on ? 1 : 0.6)
        .background(Theme.crypt.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
    }
}
