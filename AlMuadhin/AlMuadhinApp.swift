import SwiftUI
import UIKit

@main
struct AlMuadhinApp: App {
    @StateObject private var state = AppState.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // تسجيل BGAppRefreshTask مبكرًا قبل انتهاء إقلاع التطبيق كما
        // تشترط آبل؛ التسجيل المتأخر (onAppear مثلًا) قد لا يُقبل.
        RemoteService.shared.registerBackgroundRefresh()
        // وجدولة فورية عند الإقلاع نفسه (حتى إقلاع الخلفية)،
        // بأقرب وقت ممكن؛ النظام يقرر وقت التشغيل الفعلي.
        RemoteService.shared.scheduleBackgroundTasks()
        // «وش الجديد» يُحسم قبل أول رسم حتى لا تسبقه رسالة عن بعد
        // ملموسة عند الإقلاع البارد؛ أولويته في dialogOverlay.
        AppState.shared.checkWhatsNew()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
            .environmentObject(state)
            .preferredColorScheme(.dark)
            .environment(\.layoutDirection, state.english ? .leftToRight : .rightToLeft)
            .dynamicTypeSize(state.accessibility ? .accessibility2 : .large)
            // «وش الجديد» ورسالة عمر عن بعد بصندوق أندرويد نفسه
            // (dialogBox + dialogCloseButton). الرسالة تظهر داخليًا
            // وخارجيًا معًا متزامنتين (RemoteService): إغلاق إحداهما
            // يغلق الأخرى. الأولوية: «وش الجديد» أولًا، ولا رسالة
            // فوق شريط التحديث حتى يُخفى بـ«لاحقًا».
            .overlay { dialogOverlay }
            .animation(.easeOut(duration: 0.2), value: state.showWhatsNew)
            .animation(.easeOut(duration: 0.2),
                       value: state.remoteMessage?.id)
            .animation(.easeOut(duration: 0.2), value: state.remoteReady)
            .onAppear {
                NotificationScheduler.shared.setup(state: state)
                NotificationScheduler.shared.requestAuthorization()
                LocationService.shared.start(state: state)
                state.checkWhatsNew()
                state.refreshAll()
                // فحص مسح الإشعار الخارجي قبل عرض الداخلية،
                // وجلب عند كل فتح (منع تكرار قصير فقط)، وفحص
                // دوري كل نحو 60 ثانية أثناء المقدمة.
                RemoteService.shared.reconcile(state: state)
                RemoteService.shared.check(state: state)
                RemoteService.shared.startForegroundPolling(state: state)
                RemoteService.shared.scheduleBackgroundTasks()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .inactive {
                    // كل فرصة: تأكيد مهمة خلفية معلّقة بأقرب وقت
                    // قبل اكتمال الانتقال للخلفية.
                    RemoteService.shared.scheduleBackgroundTasks()
                }
                if phase == .background {
                    // الداخلية لا تعود للظهور عند الرجوع إلا بعد
                    // فحص هل مُسح إشعارها الخارجي أثناء الغياب.
                    state.remoteReady = false
                    RemoteService.shared.stopForegroundPolling()
                    RemoteService.shared.scheduleBackgroundTasks()
                }
                if phase == .active {
                    // العودة للتطبيق تعيد التعرف على الموقع تلقائيًا إن كان
                    // GPS مفعّلًا؛ الاختيار اليدوي لا يُمسّ (requestOnce يفحص).
                    LocationService.shared.requestOnce()
                    state.refreshAll()
                    RemoteService.shared.reconcile(state: state)
                    RemoteService.shared.check(state: state)
                    RemoteService.shared.startForegroundPolling(state: state)
                    RemoteService.shared.scheduleBackgroundTasks()
                }
            }
        }
    }
    @ViewBuilder
    private var dialogOverlay: some View {
        if state.showWhatsNew {
            let version = Bundle.main
                .infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
            AndroidDialog(
                title: state.t("وش الجديد في نسخة \(version)؟ ✨",
                               "What's new in version \(version)? ✨"),
                message: state.t("• إصلاح الرسائل المنبثقة", "• Popup message fixes"),
                bodySize: 16,
                footer: state.t(
                    "تظهر هذه النافذة مرة واحدة فقط بعد التحديث.",
                    "This window shows only once after updating."),
                closeLabel: state.t("إغلاق", "Close"),
                accessibility: state.accessibility) {
                state.dismissWhatsNew()
            }
        } else if state.remoteReady, let msg = state.remoteMessage,
                  state.updateBanner == nil || state.updateBannerHidden {
            // نفس صندوق أندرويد بالزبط؛ إغلاقها (زر أو ضغط خارجها)
            // يزيل الإشعار الخارجي فورًا ويعلّم الرسالة مغلقة.
            AndroidDialog(
                title: msg.title.isEmpty
                    ? state.t("المؤذن", "Al Muadhin") : msg.title,
                message: msg.text,
                closeLabel: state.t("إغلاق", "Close"),
                accessibility: state.accessibility) {
                RemoteService.shared.dismissInternal(id: msg.id,
                                                     state: state)
            }
        }
    }
}

/// صندوق نافذة أندرويد حرفيًا (dialogBox/dialogCloseButton/
/// constrainDialog في MainActivity): خلفية BG بحد STROKE وزوايا 20،
/// حشوة 20/16/20/14، عرض 92٪ بحد أقصى 460، عنوان ذهبي عريض 20
/// عند البداية، نص 16.5 بتباعد أسطر 1.25 في تمرير مقيّد الارتفاع
/// (55٪ من الشاشة)، وزر إغلاق ذهبي متدرج زواياه 14 ثابت أسفلها
/// خارج التمرير. الضغط خارجها يغلقها كما أندرويد. خطها يتبع حجم
/// خط التطبيق بسقف ×1.3 كما dialogFontCorrection.
struct AndroidDialog: View {
    let title: String
    let message: String
    var bodySize: CGFloat = 16.5
    var footer: String = ""
    let closeLabel: String
    var accessibility: Bool = false
    let onClose: () -> Void
    @State private var contentHeight: CGFloat = 0

    private var scale: CGFloat { min(appFontScale, 1.3) }

    private func mixed(_ c: Color, _ other: UIColor,
                       _ f: CGFloat) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: &a)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(red: Double(r + (r2 - r) * f),
                     green: Double(g + (g2 - g) * f),
                     blue: Double(b + (b2 - b) * f))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.opacity(0.32)
                    .onTapGesture { onClose() }
                box(maxScroll: geo.size.height * 0.55)
                    .frame(width: min(geo.size.width * 0.92, 460))
                    .contentShape(Rectangle())
                    .onTapGesture { }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }

    private func box(maxScroll: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 20 * scale, weight: .bold))
                    .foregroundColor(Theme.gold)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(message)
                        .font(.system(size: bodySize * scale))
                        .foregroundColor(Theme.text)
                        .lineSpacing(bodySize * scale * 0.25)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, title.isEmpty ? 0 : 10)
                    if !footer.isEmpty {
                        Text(footer)
                            .font(.system(size: 13 * scale))
                            .foregroundColor(Theme.muted)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 14)
                    }
                }
                .background(GeometryReader { g in
                    Color.clear.preference(key: DialogHeightKey.self,
                                           value: g.size.height)
                })
            }
            .frame(height: min(max(contentHeight, 24), maxScroll))
            .onPreferenceChange(DialogHeightKey.self) {
                contentHeight = $0
            }
            Button(action: onClose) {
                Text(closeLabel)
                    .font(.system(size: 16 * scale, weight: .bold))
                    .foregroundColor(Theme.inkOnGold)
                    .frame(maxWidth: .infinity)
                    .frame(height: accessibility ? 56 : 50)
                    .background(LinearGradient(
                        colors: [mixed(Theme.gold, .white, 0.05),
                                 mixed(Theme.gold, .black, 0.12)],
                        startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 14)
                        .stroke(mixed(Theme.gold, .white, 0.35),
                                lineWidth: 1))
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 14)
        .background(Theme.bg)
        .overlay(RoundedRectangle(cornerRadius: 20)
            .stroke(Theme.stroke, lineWidth: 1))
        .cornerRadius(20)
        .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
    }
}

private struct DialogHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat,
                       nextValue: () -> CGFloat) {
        value = max(value, nextValue())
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
