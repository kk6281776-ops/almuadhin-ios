import Foundation
import SwiftUI
import UIKit
import WidgetKit

/// إعدادات المستخدم — نفس خيارات أندرويد 1.46 قدر ما يسمح iOS.
final class AppState: ObservableObject {
    static let shared = AppState()
    private let d = UserDefaults.standard

    @Published var city: String { didSet { d.set(city, forKey: "city"); syncSnapshot() } }
    @Published var lat: Double { didSet { d.set(lat, forKey: "lat"); syncSnapshot() } }
    @Published var lng: Double { didSet { d.set(lng, forKey: "lng"); syncSnapshot() } }
    @Published var timeZoneID: String { didSet { d.set(timeZoneID, forKey: "tz"); syncSnapshot() } }
    @Published var countryCode: String { didSet { d.set(countryCode, forKey: "cc"); syncSnapshot() } }
    @Published var useGPS: Bool { didSet { d.set(useGPS, forKey: "useGPS") } }
    @Published var methodID: String { didSet {
        d.set(methodID, forKey: "method"); syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var asrOverride: Int { didSet {
        d.set(asrOverride, forKey: "asr"); syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var hijriAdjust: Int { didSet {
        d.set(hijriAdjust, forKey: "hijriAdjust"); syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var iqama: [Int] { didSet {
        d.set(iqama, forKey: "iqama"); syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
    } }

    @Published var english: Bool { didSet {
        d.set(english, forKey: "english"); syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var fontScale: Double { didSet { d.set(fontScale, forKey: "fontScale"); updateFontScale() } }
    @Published var accessibility: Bool { didSet { d.set(accessibility, forKey: "a11y"); updateFontScale() } }
    @Published var accentHex: String { didSet { d.set(accentHex, forKey: "accent"); syncSnapshot() } }
    @Published var customHeader: Bool { didSet { d.set(customHeader, forKey: "customHeader") } }
    @Published var headerHex: String { didSet { d.set(headerHex, forKey: "headerHex") } }
    @Published var bgHex: String { didSet { d.set(bgHex, forKey: "bgHex") } }
    @Published var showDuha: Bool { didSet { d.set(showDuha, forKey: "showDuha") } }
    @Published var showHomeCards: Bool { didSet { d.set(showHomeCards, forKey: "showHomeCards") } }
    @Published var showGregorian: Bool { didSet { d.set(showGregorian, forKey: "showGregorian") } }

    /// الأذان: التكبير فقط افتراضيًا، والكامل اختياري (طلب عمر لنسخة آيفون).
    @Published var fullAdhan: Bool { didSet { d.set(fullAdhan, forKey: "fullAdhan") } }
    @Published var voice: String { didSet {
        d.set(voice, forKey: "voice")
        NotificationScheduler.shared.reschedule(state: self)
    } } // salman | farouk
    @Published var adhanSound: Bool { didSet {
        d.set(adhanSound, forKey: "adhanSound")
        if !adhanSound { AdhanPlayer.shared.stop() }
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var fajrAlarmEnabled: Bool { didSet {
        d.set(fajrAlarmEnabled, forKey: "fajrAlarm")
        NotificationScheduler.shared.reschedule(state: self)
    } }
    @Published var fajrAlarmMinutes: Int { didSet {
        d.set(fajrAlarmMinutes, forKey: "fajrAlarmMin")
        NotificationScheduler.shared.reschedule(state: self)
    } }
    /// تذكير الصامت (آيفون فقط، بطلب عمر): إشعار بعد الأذان بنصف
    /// دقيقة لوضع الجوال صامتًا، وبعد الأذان بنصف ساعة لإرجاعه
    /// عامًا، لأن آيفون لا يقبل الصامت التلقائي. مفعّل افتراضيًا.
    @Published var silentReminderEnabled: Bool { didSet {
        d.set(silentReminderEnabled, forKey: "silentReminder")
        NotificationScheduler.shared.reschedule(state: self)
    } }

    /// طقس صغير تجريبي (iOS فقط): من كاش Open-Meteo المشترك،
    /// يظهر في شريط الساعة والويدجتات، ويختفي بدون بيانات.
    @Published var weather: WeatherInfo? = nil
    private var weatherFetching = false
    @Published var updateBanner: (version: String, url: URL)? = nil
    @Published var updateBannerHidden = false // «لاحقًا»: لهذه الجلسة فقط مثل أندرويد
    @Published var showWhatsNew = false
    /// رسالة عمر عن بعد المعروضة داخل التطبيق فقط، مرة لكل id.
    /// remoteReady يبقى مقفلًا حتى ينظّف RemoteService إشعارات
    /// الرسائل القديمة عند الفتح، فلا تومض الداخلية قبل التنظيف.
    @Published var remoteMessage: RemoteDialogMessage? = nil
    @Published var remoteReady = false

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    var method: PrayerMethod {
        PrayerCalc.method(id: methodID) ?? PrayerCalc.autoMethod(country: countryCode)
    }
    func t(_ ar: String, _ en: String) -> String { english ? en : ar }
    func updateFontScale() {
        appFontScale = CGFloat(fontScale * (accessibility ? 1.18 : 1))
    }
    func prayerName(_ i: Int) -> String { english ? PrayerCalc.namesEN[i] : PrayerCalc.names[i] }
    /// اسم الصلاة بتاريخها: الجمعة ظهرًا «الجمعة» للعبارات
    /// (أذان/إقامة) و«صلاة الجمعة» للبطاقات.
    func prayerName(_ i: Int, on date: Date) -> String {
        PrayerCalc.shortName(i, on: date, timeZone: timeZone, english: english)
    }
    func prayerCardName(_ i: Int, on date: Date) -> String {
        PrayerCalc.displayName(i, on: date, timeZone: timeZone, english: english)
    }

    private init() {
        city = d.string(forKey: "city") ?? "جدة"
        lat = d.object(forKey: "lat") as? Double ?? 21.4858
        lng = d.object(forKey: "lng") as? Double ?? 39.1925
        timeZoneID = d.string(forKey: "tz") ?? "Asia/Riyadh"
        countryCode = d.string(forKey: "cc") ?? "SA"
        useGPS = d.object(forKey: "useGPS") as? Bool ?? true
        methodID = d.string(forKey: "method") ?? ""
        asrOverride = d.integer(forKey: "asr")
        hijriAdjust = d.integer(forKey: "hijriAdjust")
        let storedIqama = (d.array(forKey: "iqama") as? [Int]) ?? []
        iqama = (0..<5).map { i in
            min(90, max(0, i < storedIqama.count ? storedIqama[i] : [25, 15, 15, 10, 15][i]))
        }
        english = d.bool(forKey: "english")
        let storedFontScale = d.object(forKey: "fontScale") as? Double ?? 1.0
        let storedAccessibility = d.bool(forKey: "a11y")
        fontScale = storedFontScale
        accessibility = storedAccessibility
        appFontScale = CGFloat(storedFontScale * (storedAccessibility ? 1.18 : 1))
        let storedAccent = d.string(forKey: "accent") ?? "#C9AD7A"
        accentHex = storedAccent == "#1B4F9C" ? "#C9AD7A" : storedAccent
        customHeader = d.bool(forKey: "customHeader")
        headerHex = d.string(forKey: "headerHex") ?? "#1B4F9C"
        bgHex = d.string(forKey: "bgHex") ?? ""
        showDuha = d.object(forKey: "showDuha") as? Bool ?? true
        showHomeCards = d.object(forKey: "showHomeCards") as? Bool ?? true
        showGregorian = d.object(forKey: "showGregorian") as? Bool ?? true
        fullAdhan = d.bool(forKey: "fullAdhan")
        voice = d.string(forKey: "voice") ?? "salman"
        adhanSound = d.object(forKey: "adhanSound") as? Bool ?? !isPadDevice
        fajrAlarmEnabled = d.object(forKey: "fajrAlarm") as? Bool ?? false
        fajrAlarmMinutes = d.object(forKey: "fajrAlarmMin") as? Int ?? 5
        silentReminderEnabled = d.object(forKey: "silentReminder") as? Bool ?? !isPadDevice
        // نقل عدّاد التسبيح القديم للتخزين المشترك مرة واحدة حتى يعدّ الويدجت مع التطبيق
        let shared = SharedStore.defaults
        if shared.object(forKey: "tasbihCount") == nil, d.object(forKey: "tasbihCount") != nil {
            shared.set(d.integer(forKey: "tasbihCount"), forKey: "tasbihCount")
            shared.set(d.integer(forKey: "tasbihStage"), forKey: "tasbihStage")
            shared.set(max(1, d.integer(forKey: "tasbihRound")), forKey: "tasbihRound")
        }
    }

    func snapshot() -> WidgetSnapshot {
        var s = WidgetSnapshot()
        s.city = city; s.lat = lat; s.lng = lng; s.timeZoneID = timeZoneID
        s.countryCode = countryCode; s.methodID = methodID
        s.asrOverride = asrOverride; s.hijriAdjust = hijriAdjust
        s.iqama = iqama; s.english = english; s.accentHex = accentHex
        s.tasbihCount = SharedStore.defaults.integer(forKey: "tasbihCount")
        s.tasbihStage = SharedStore.defaults.integer(forKey: "tasbihStage")
        return s
    }
    func syncSnapshot() {
        SharedStore.save(snapshot())
        WidgetCenter.shared.reloadAllTimelines()
        refreshWeather()
    }
    func refreshAll() {
        syncSnapshot()
        NotificationScheduler.shared.reschedule(state: self)
        refreshWeather()
    }
    /// يجلب الطقس لموقع/مدينة الصلاة الحالية عند فتح التطبيق
    /// أو تغيّر المكان، بكاش 30 دقيقة؛ الفشل صامت ويبقى الكاش.
    func refreshWeather() {
        weather = WeatherStore.displayable(lat: lat, lng: lng)
        if weatherFetching || WeatherStore.isFresh(lat: lat, lng: lng) { return }
        weatherFetching = true
        let la = lat, ln = lng
        Task { @MainActor in
            await WeatherStore.refreshIfNeeded(lat: la, lng: ln)
            self.weatherFetching = false
            self.weather = WeatherStore.displayable(lat: self.lat, lng: self.lng)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // وش الجديد: مرة بعد أول تثبيت ومرة بعد كل تحديث.
    func checkWhatsNew() {
        let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
        let seen = d.integer(forKey: "whatsNewSeenBuild")
        if seen < build { showWhatsNew = true }
    }
    func dismissWhatsNew() {
        let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
        d.set(build, forKey: "whatsNewSeenBuild")
        showWhatsNew = false
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255,
                  green: Double((v >> 8) & 0xFF) / 255,
                  blue: Double(v & 0xFF) / 255)
    }
}

/// محتوى رسالة عن بعد للنافذة الداخلية؛ id مفتاح «مرة واحدة»
/// في RemoteService.
struct RemoteDialogMessage: Equatable {
    let id: String
    let title: String
    let text: String
}
