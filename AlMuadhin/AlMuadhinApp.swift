import SwiftUI

@main
struct AlMuadhinApp: App {
    @StateObject private var state = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TabView {
                HomeView()
                    .tabItem { Label(state.t("الرئيسية", "Home"), systemImage: "house.fill") }
                QiblaView()
                    .tabItem { Label(state.t("القبلة", "Qibla"), systemImage: "safari.fill") }
                MushafView()
                    .tabItem { Label(state.t("المصحف", "Mushaf"), systemImage: "book.fill") }
                SectionsView()
                    .tabItem { Label(state.t("الأقسام", "Sections"), systemImage: "square.grid.2x2.fill") }
                SettingsView()
                    .tabItem { Label(state.t("الإعدادات", "Settings"), systemImage: "gearshape.fill") }
            }
            .environmentObject(state)
            .environment(\.layoutDirection, state.english ? .leftToRight : .rightToLeft)
            .dynamicTypeSize(state.accessibility ? .accessibility2 : .large)
            .alert(state.t("وش الجديد", "What's new"), isPresented: $state.showWhatsNew) {
                Button(state.t("تمام", "OK")) { state.dismissWhatsNew() }
            } message: {
                Text(state.t("• نسخة آيفون من تطبيق المؤذن: مواقيت وإقامة وأذان تكبير، والكامل اختياري\n• ويدجتات شاشة رئيسية وقفل\n• مصحف وأذكار وأدعية ورقية وفتاوى من المواقع الرسمية\n• قسم «الملاحظات» في الإعدادات لأي مشكلة أو اقتراح",
                             "• iPhone version: prayer/iqama times, takbir adhan with optional full adhan\n• Home and Lock Screen widgets\n• Mushaf, adhkar, duas, ruqyah, fatwas from official sites\n• Feedback section in Settings"))
            }
            .alert(state.remoteMessage?.title ?? "",
                   isPresented: Binding(get: { state.remoteMessage != nil },
                                        set: { if !$0 { RemoteService.shared.dismissRemote(state: state) } })) {
                Button(state.t("إغلاق", "Close")) {
                    RemoteService.shared.dismissRemote(state: state)
                }
            } message: {
                Text(state.remoteMessage?.text ?? "")
            }
            .onAppear {
                NotificationScheduler.shared.setup(state: state)
                NotificationScheduler.shared.requestAuthorization()
                LocationService.shared.start(state: state)
                state.checkWhatsNew()
                state.refreshAll()
                RemoteService.shared.check(state: state)
                WeatherService.fetch(state: state)
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    state.refreshAll()
                    RemoteService.shared.check(state: state)
                }
            }
        }
    }
}
