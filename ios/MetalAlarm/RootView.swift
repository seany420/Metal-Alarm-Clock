import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var engine: AlarmEngine
    @State private var sheet: Sheet?
    @State private var testNote = ""
    @State private var mode: DisplayMode? = DisplayMode(rawValue: UserDefaults.standard.string(forKey: "displayMode") ?? "")
    @ObservedObject private var omens = OmenCenter.shared

    enum Sheet: String, Identifiable {
        case alarm, omens, setlist, backdrop
        var id: String { rawValue }
    }

    var body: some View {
        ZStack {
            Backdrop(image: store.wallpaper)
            BloodMoon()
            if let mode {
                DisplayScreen(mode: mode) { exit() }
            } else {
                main
            }
            if engine.ringing {
                RingView().transition(.opacity)
            }
            BloodFXView(mode: mode, ringing: engine.ringing)
            OmenBanner().animation(.spring, value: omens.showing?.at)
        }
        .foregroundStyle(Theme.bone)
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .alarm: AlarmSheet()
                case .omens: OmensSheet()
                case .setlist: SetlistSheet()
                case .backdrop: BackdropSheet()
                }
            }
            .environmentObject(store)
            .environmentObject(engine)
            .preferredColorScheme(.dark)
        }
        .onChange(of: engine.ringing) { _, ringing in
            if ringing { sheet = nil; FX.shared.summon() }
        }
        .onChange(of: mode, initial: true) { _, m in
            UIApplication.shared.isIdleTimerDisabled = m != nil
            UserDefaults.standard.set(m?.rawValue, forKey: "displayMode")
            FX.shared.mode = m
            FX.shared.setDensity(m == .night ? 0.5 : m == .day ? 1.25 : 1)
        }
    }

    private func enter(_ m: DisplayMode) {
        withAnimation(.easeInOut(duration: 0.4)) { mode = m }
    }

    private func exit() { withAnimation(.easeInOut(duration: 0.4)) { mode = nil } }

    private var main: some View {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    ClockStage().frame(maxWidth: 520)
                    Readout()
                    HStack(spacing: 10) {
                        Button("Daytime display") { enter(.day) }.buttonStyle(BloodButtonStyle(primary: true))
                        Button("Nightstand") { enter(.night) }.buttonStyle(BloodButtonStyle(primary: true))
                    }
                    warnings
                    menu
                    extras
                }
                .padding(.horizontal, 16)
                .padding(.top, 40)
                .padding(.bottom, 70)
            }
            .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            (Text("Metal ") + Text("Alarm").foregroundColor(Theme.bloodHi))
                .font(Theme.display(42))
                .shadow(color: Theme.bloodHi.opacity(0.35), radius: 12)
            Spacer()
            Text("WAKE UP SCREAMING")
                .font(Theme.title(12))
                .tracking(3)
                .foregroundStyle(Theme.ash)
        }
    }

    @ViewBuilder
    private var warnings: some View {
        if engine.volume < 0.5 {
            Note(text: "Volume is at \(Int(engine.volume * 100))%. Turn it up before bed, or you might sleep through Slayer.")
        }
        if !engine.alarmKitAllowed {
            VStack(alignment: .leading, spacing: 8) {
                Note(text: "Lock-screen backup alarms are off. If iOS closes the app overnight, nothing will ring. Turn on Alarms for Metal Alarm in Settings.")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(BloodButtonStyle())
            }
        }
    }

    private var menu: some View {
        VStack(spacing: 10) {
            MenuRow(title: "The Summoning", detail: alarmSummary) { sheet = .alarm }
            MenuRow(title: "Crow Omens", detail: omenSummary) { sheet = .omens }
            MenuRow(title: "The Setlist", detail: "\(store.loadedCount) of \(store.setlist.count) songs loaded") { sheet = .setlist }
            MenuRow(title: "The Backdrop", detail: store.wallpaper == nil ? "No picture yet" : "Picture set") { sheet = .backdrop }
        }
    }

    private var extras: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Daytime display keeps the full show on screen. Nightstand dims it and slows the blood. Neither one arms your alarm. The alarm and omens go off either way, even locked.")
                .font(Theme.body(18)).foregroundStyle(Theme.ash)
            HStack(spacing: 10) {
                Button("Test alarm") { engine.fire() }
                    .buttonStyle(BloodButtonStyle(primary: true))
                Button("Test locked") {
                    Task {
                        let ok = await engine.testLockScreen()
                        testNote = ok ? "Lock-screen alarm set for 1 minute from now. Lock your phone." : "Couldn't set it. Allow Alarms for Metal Alarm in Settings."
                    }
                }
                .buttonStyle(BloodButtonStyle())
            }
            if !testNote.isEmpty {
                Text(testNote).font(Theme.body(18)).foregroundStyle(Theme.bloodHi)
            }
        }
        .padding(16)
        .background(Theme.crypt.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
    }

    private var omenSummary: String {
        let on = store.omens.filter(\.on).count
        guard on > 0 else { return store.omens.isEmpty ? "No reminders yet" : "All off" }
        if let n = store.nextOmen(after: Date()) { return "\(on) on · next \(clockTime(n.date)) \(amPM(n.date)) \(n.omen.title)" }
        return "\(on) on"
    }

    private var alarmSummary: String {
        let s = store.settings
        let d = Calendar.current.date(bySettingHour: s.hour, minute: s.minute, second: 0, of: Date()) ?? Date()
        let days: String
        switch s.days {
        case Array(repeating: true, count: 7): days = "every day"
        case [false, true, true, true, true, true, false]: days = "weekdays"
        case [true, false, false, false, false, false, true]: days = "weekends"
        default:
            let names = Calendar.current.shortWeekdaySymbols
            days = zip(names, s.days).filter { $0.1 }.map { $0.0 }.joined(separator: " ")
        }
        return "\(clockTime(d)) \(amPM(d)), \(days) · \(s.armed ? "armed" : "off")"
    }
}

struct MenuRow: View {
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased()).font(Theme.title(20)).tracking(2).foregroundStyle(Theme.bone)
                    Text(detail).font(Theme.body(18)).foregroundStyle(Theme.ash)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.bloodHi)
            }
            .padding(16)
            .background(Theme.crypt.opacity(0.92), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct Note: View {
    let text: String
    var body: some View {
        Text(text)
            .font(Theme.body(18))
            .foregroundStyle(Theme.bone)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.bloodDark, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.bloodHi, lineWidth: 1))
    }
}

/// Phone-as-clock screen: just the clock and the readout, screen kept awake.
/// Nightstand dims everything and ticks the hands once a second.
struct DisplayScreen: View {
    let mode: DisplayMode
    let exit: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 24) {
                Spacer(minLength: 40)
                ClockStage(lowPower: mode == .night).frame(maxWidth: 580)
                Readout()
                Spacer(minLength: 60)
            }
            .padding(.horizontal, 16)
            if mode == .night {
                Color.black.opacity(0.5).ignoresSafeArea().allowsHitTesting(false)
            }
            Button(mode == .night ? "Exit nightstand" : "Exit display", action: exit)
                .buttonStyle(BloodButtonStyle())
                .opacity(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 16)
                .padding(.bottom, 48)
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}
