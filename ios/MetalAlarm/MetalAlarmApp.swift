import SwiftUI
import UserNotifications

@main
struct MetalAlarmApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = Store.shared
    @StateObject private var engine = AlarmEngine.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(engine)
                .preferredColorScheme(.dark)
                .onAppear {
                    engine.start()
                    OmenCenter.shared.reschedule(store.omens)
                    FX.shared.onHour = { if UserDefaults.standard.bool(forKey: "hourCaw") { OmenCenter.shared.caw() } }
                }
                .onChange(of: phase) { _, p in
                    if p == .active { engine.appBecameActive() }
                }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    // The ringing screen is already up when the app is open; no banner needed.
    // Omens get the in-app treatment instead: caw, crows, and the note on screen.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if let title = notification.request.content.userInfo["omen"] as? String {
            DispatchQueue.main.async { OmenCenter.shared.fire(title) }
        }
        completionHandler([])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        // Tapping an omen notification opens the app with the note still up.
        if let title = response.notification.request.content.userInfo["omen"] as? String {
            DispatchQueue.main.async {
                OmenCenter.shared.showing = (title, response.notification.date)
                FX.shared.summon(crowsOnly: true)
            }
        }
        completionHandler()
    }
}
