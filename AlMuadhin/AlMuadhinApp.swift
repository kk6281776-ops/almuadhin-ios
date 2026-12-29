import SwiftUI

@main
struct AlMuadhinApp: App {
    @StateObject private var state = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
            .environmentObject(state)
            .preferredColorScheme(.dark)
            .environment(\.layoutDirection, state.english ? .leftToRight : .rightToLeft)
            .dynamicTypeSize(state.accessibility ? .accessibility2 : .large)
            .alert(state.t("وش الجديد في \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")",
                           "What's new in \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")"),
                   isPresented: $state.showWhatsNew) {
                Button(state.t("إغلاق", "Close")) { state.dismissWhatsNew() }
            } message: {
                Text(state.t("• إشعار عند دخول وقت إقامة كل صلاة مثل أندرويد\n• إصلاحات\n\nتظهر مرة واحدة فقط",
                             "• A notification when iqama time begins for each prayer, like Android\n• Fixes\n\nShown once only"))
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
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    // العودة للتطبيق تعيد التعرف على الموقع تلقائيًا إن كان
                    // GPS مفعّلًا؛ الاختيار اليدوي لا يُمسّ (requestOnce يفحص).
                    LocationService.shared.requestOnce()
                    state.refreshAll()
                    RemoteService.shared.check(state: state)
                }
            }
        }
    }
}


/// الشريط السفلي العائم الزجاجي كما أندرويد 1.46: حبة مدوّرة،
/// أيقونات ممتلئة مرسومة، والمحدد داخل بيضاوي بلون التمييز ينزلق.
/// الترتيب البصري ثابت: الرئيسية | القبلة | المصحف | الأقسام | الإعدادات
struct RootView: View {
    @EnvironmentObject var state: AppState
    @State private var tab = 0
    private let icons = ["home", "kaaba", "book", "grid", "gear"]
    var body: some View {
        let labels = [state.t("الرئيسية", "Home"), state.t("القبلة", "Qibla"),
                      state.t("المصحف", "Mushaf"), state.t("الأقسام", "Sections"),
                      state.t("الإعدادات", "Settings")]
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()
            ZStack {
                page(0) { HomeView() }
                page(1) { QiblaView() }
                page(2) { MushafView() }
                page(3) { SectionsView() }
                page(4) { SettingsView() }
            }
            // حبة الشريط
            GeometryReader { geo in
                let itemW = (geo.size.width - 24 - 12) / 5
                ZStack(alignment: .topLeading) {
                    Capsule()
                        .fill(Theme.bar.opacity(0.82))
                        .overlay(Capsule().stroke(Theme.text.opacity(0.35), lineWidth: 1))
                        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                    Capsule()
                        .fill(Theme.soft.opacity(0.92))
                        .overlay(Capsule().stroke(Theme.gold, lineWidth: 1.5))
                        .frame(width: itemW - 6, height: 66)
                        .offset(x: 6 + CGFloat(tab) * itemW + 3, y: 6)
                        .animation(.easeOut(duration: 0.28), value: tab)
                    HStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { i in
                            Button {
                                withAnimation(.easeOut(duration: 0.24)) { tab = i }
                            } label: {
                                VStack(spacing: 1) {
                                    DrawnIcon(kind: icons[i],
                                              color: tab == i ? Theme.gold : Theme.text,
                                              filled: true)
                                        .frame(width: 44, height: 44)
                                        .scaleEffect(tab == i ? 1.06 : 1)
                                    Text(labels[i])
                                        .font(.system(size: fs(14), weight: tab == i ? .bold : .regular))
                                        .foregroundColor(tab == i ? Theme.gold : Theme.text)
                                        .lineLimit(1).minimumScaleFactor(0.65)
                                }
                                .frame(width: itemW)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 6)
                }
                .frame(height: 78)
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 92)
            .padding(.bottom, 4)
            .environment(\.layoutDirection, .leftToRight)
        }
    }
    @ViewBuilder
    private func page<Content: View>(_ i: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(tab == i ? 1 : 0)
            .allowsHitTesting(tab == i)
            .zIndex(tab == i ? 1 : 0)
    }
}
