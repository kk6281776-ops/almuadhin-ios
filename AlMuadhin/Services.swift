import Foundation
import CoreLocation
import UserNotifications
import AVFoundation
import MediaPlayer
import UIKit

// MARK: - الموقع GPS
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationService()
    private let manager = CLLocationManager()
    @Published var heading: Double? = nil
    @Published var authorized = false
    private var state: AppState?
    private var lastLocationRequest: Date? = nil

    func start(state: AppState) {
        self.state = state
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        // GPS هو الافتراضي: عند منح الإذن يتعرف التطبيق على الموقع وحده
        // (إحداثيات + مدينة قصيرة + منطقة زمنية) دون أي اختيار يدوي.
        // من اختار مدينة يدويًا (useGPS مقفل) لا يُطلب منه إذن ولا يُمسّ اختياره.
        if state.useGPS { requestOnce() }
        manager.startUpdatingHeading()
    }
    /// طلب موقع واحد إن كان GPS مفعّلًا؛ يُستدعى عند الفتح وعند العودة
    /// للتطبيق وعند تفعيل المفتاح، فيتحدث المكان تلقائيًا بعد السفر مثلًا.
    func requestOnce() {
        guard state?.useGPS == true else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // الفتح والعودة قد يطلبان معًا؛ طلب واحد يكفي خلال ثوانٍ.
            if let last = lastLocationRequest,
               Date().timeIntervalSince(last) < 5 { return }
            lastLocationRequest = Date()
            manager.requestLocation()
        default:
            break // مرفوض/مقيّد: يبقى آخر مكان معروف حتى يمنح الإذن من الإعدادات
        }
    }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        authorized = m.authorizationStatus == .authorizedWhenInUse
            || m.authorizationStatus == .authorizedAlways
        if authorized, state?.useGPS == true { requestOnce() }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let loc = locs.last, loc.horizontalAccuracy >= 0,
              let state, state.useGPS else { return }
        state.lat = loc.coordinate.latitude
        state.lng = loc.coordinate.longitude
        // أقرب مدينة ودولة ومنطقة زمنية من البيانات المضمّنة دون إنترنت
        // مثل أندرويد، والجيوكودر بعدها تحسين لاسم المدينة فقط.
        if let near = PlacesData.nearest(lat: loc.coordinate.latitude,
                                         lng: loc.coordinate.longitude) {
            state.city = state.english ? near.nameEn : near.nameAr
            state.countryCode = near.country
            state.timeZoneID = near.tz
        } else {
            state.timeZoneID = TimeZone.current.identifier
        }
        // المواقيت والإشعارات والويدجتات تتجدد بالإحداثيات الجديدة حتى لو
        // تعذّر جلب اسم المدينة بعدها.
        state.refreshAll()
        let locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        CLGeocoder().reverseGeocodeLocation(loc, preferredLocale: locale) { places, _ in
            guard let p = places?.first else { return }
            DispatchQueue.main.async {
                // إن اختار مدينة يدويًا أثناء جلب الاسم، اختياره يبقى ولا يُكتب فوقه.
                guard state.useGPS else { return }
                // اسم مدينة قصير فقط للرأس، لا عنوان كامل.
                if let city = p.locality ?? p.subLocality
                    ?? p.subAdministrativeArea ?? p.administrativeArea {
                    state.city = city
                }
                if let cc = p.isoCountryCode { state.countryCode = cc }
                if let tz = p.timeZone { state.timeZoneID = tz.identifier }
                state.refreshAll()
            }
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        heading = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
    }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}

// MARK: - الإشعارات: أذان قصير ≤30ث + إقامة + منبه فجر
/// iOS: صوت الإشعار أقصاه 30 ثانية، ولا يمكن قفله بزر الصوت والتطبيق مقفل
/// (لا توجد واجهة رسمية لذلك؛ انظر README). إذا فُتح الإشعار يكمل الأذان
/// داخل التطبيق ويُقفل بزر رفع/خفض الصوت.
final class NotificationScheduler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationScheduler()
    private weak var state: AppState?

    func setup(state: AppState) {
        self.state = state
        UNUserNotificationCenter.current().delegate = self
    }
    func requestAuthorization() {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func reschedule(state: AppState) {
        self.state = state
        let center = UNUserNotificationCenter.current()
        // الإشعارات المسلَّمة فعلًا: حتى لا يُعاد تذكير فات وسُلّم
        center.getDeliveredNotifications { [weak self] delivered in
            guard let self else { return }
            self.buildAndSchedule(state: state, center: center,
                                  deliveredIDs: Set(delivered.map(\.request.identifier)))
        }
    }

    private func buildAndSchedule(state: AppState,
                                  center: UNUserNotificationCenter,
                                  deliveredIDs: Set<String>) {
        var requests: [(date: Date, request: UNNotificationRequest)] = []
        let now = Date()
        // معرّفات بتاريخ مطلق لا بإزاحة اليوم: إعادة الجدولة المتكررة
        // (كل فتح/عودة/تحديث موقع) كانت تحذف بمعرّفات نسبية ثم تضيف
        // بنفس المعرّفات، والحذف غير متزامن فقد يمسح ما أُضيف توًّا
        // فيضيع تذكير صلاة (اشتغل العصر ولم يشتغل المغرب). الآن:
        // معرّف ثابت لكل صلاة بتاريخها، والحذف يكتمل قبل الإضافة.
        let idFmt = DateFormatter()
        idFmt.calendar = Calendar(identifier: .gregorian)
        idFmt.timeZone = state.timeZone
        idFmt.locale = Locale(identifier: "en_US_POSIX")
        idFmt.dateFormat = "yyyyMMdd"
        // حد iOS: 64 إشعارًا مجدولًا: أذان وإقامة وتذكيرا صامت لكل
        // صلاة من الصلوات الخمس + منبه فجر، فنأخذ أقرب 64 زمنيًا
        // (نحو 3 أيام مع تذكير الصامت) وتتعبأ من جديد عند كل
        // فتح/عودة أو تغيير مدينة/موقع/إعداد.
        for dayOffset in 0..<10 {
            var dayCal = Calendar(identifier: .gregorian)
            dayCal.timeZone = state.timeZone
            let day = dayCal.date(byAdding: .day, value: dayOffset, to: now) ?? now
            let times = DayTimes.compute(snapshot: state.snapshot(), on: day)
            for (order, idx) in PrayerCalc.prayers.enumerated() {
                let t = times.dates[idx]
                let dayID = idFmt.string(from: t)
                if t > now {
                    requests.append((t, make(id: "adhan-\(dayID)-\(order)", date: t,
                                         title: state.t("أذان \(state.prayerName(idx, on: t))",
                                                        "\(state.prayerName(idx, on: t)) adhan"),
                                         body: state.t("دخل وقت صلاة \(state.prayerName(idx, on: t)) — الإقامة بعد \(state.iqama[order]) دقيقة",
                                                       "It is \(state.prayerName(idx, on: t)) time — iqama in \(state.iqama[order]) min"),
                                         sound: state.adhanSound
                                            ? "takbir_\(state.voice).caf" : nil,
                                         prayerIndex: idx, kind: "adhan")))
                }
                // إشعار الإقامة مثل أندرويد بالزبط: بعد مدة الإقامة المختارة
                // لكل صلاة، بنفس العنوان والنص، وبصوت الإشعار الافتراضي،
                // ولا يتوقف على مفتاح صوت الأذان.
                let iqama = t.addingTimeInterval(Double(state.iqama[order]) * 60)
                if iqama > now {
                    requests.append((iqama, make(
                        id: "iqama-\(dayID)-\(order)", date: iqama,
                        title: state.t("حان وقت إقامة صلاة \(state.prayerName(idx, on: t))",
                                       "It is iqama time for \(state.prayerName(idx, on: t))"),
                        body: state.t("تقبل الله منا ومنكم",
                                      "May Allah accept it from us and from you"),
                        sound: "default", prayerIndex: idx, kind: "iqama")))
                }
                // تذكير الصامت (آيفون فقط): بدون اسم الصلاة أبدًا.
                // العنوان قصير «تذكير» والجملة كاملة في النص، لأن
                // عنوان إشعار iOS سطر واحد يقصّ الجملة الطويلة
                // («لا تنسى تحط الجوال...»)، أما النص فيظهر تحته
                // كاملًا. بعد الأذان بنصف دقيقة
                // «لا تنسى تحط الجوال صامت» بدون صوت حتى لا يزعج
                // في المسجد، وبعد الأذان بنصف ساعة «لا تنسى ترجع
                // الجوال عام» بصوت الإشعار العادي. كلاهما
                // مستوى .active: يظهر منبثقًا دون صلاحية مقيدة
                // (time-sensitive) قد ترفضها بعض شهادات التوقيع.
                // وإن فات وقته بقليل أثناء إعادة جدولة (فتح التطبيق
                // بعد الأذان مباشرة) يُجدول فورًا مرة واحدة بدل أن
                // يضيع، بعلامة محفوظة حتى لا يتكرر عند كل فتح.
                if state.silentReminderEnabled {
                    let silentOn = t.addingTimeInterval(30)
                    if let fire = fireDate(scheduled: silentOn, now: now,
                                           key: "silent-on-\(dayID)-\(order)",
                                           deliveredIDs: deliveredIDs) {
                        requests.append((fire, make(
                            id: "silent-on-\(dayID)-\(order)", date: fire,
                            title: state.t("تذكير 🔕", "Reminder 🔕"),
                            body: state.t("لا تنسى تحط الجوال صامت",
                                          "Don't forget to silence your phone"),
                            sound: nil, prayerIndex: idx, kind: "silentOn")))
                    }
                    let silentOff = t.addingTimeInterval(30 * 60)
                    if let fire = fireDate(scheduled: silentOff, now: now,
                                           key: "silent-off-\(dayID)-\(order)",
                                           deliveredIDs: deliveredIDs) {
                        requests.append((fire, make(
                            id: "silent-off-\(dayID)-\(order)", date: fire,
                            title: state.t("تذكير 🔔", "Reminder 🔔"),
                            body: state.t("لا تنسى ترجع الجوال عام",
                                          "Don't forget to unsilence your phone"),
                            sound: "default", prayerIndex: idx, kind: "silentOff")))
                    }
                }
                if idx == 0 && state.fajrAlarmEnabled {
                    let alarm = t.addingTimeInterval(-Double(state.fajrAlarmMinutes) * 60)
                    if alarm > now {
                        requests.append((alarm, make(id: "fajr-\(dayID)", date: alarm,
                                             title: state.t("منبه الفجر", "Fajr alarm"),
                                             body: state.t("باقي \(state.fajrAlarmMinutes) دقائق على الفجر",
                                                           "\(state.fajrAlarmMinutes) min to Fajr"),
                                             sound: "fajr_alarm.caf", prayerIndex: -1,
                                             kind: "fajr")))
                    }
                }
            }
        }
        let chosen = Array(requests.sorted { $0.date < $1.date }.prefix(64))
        // لا تحذف معرّفات الإشعارات الجديدة نفسها: إضافة طلب
        // بمعرّف معلّق تستبدل محتواه (فيصل النص الجديد بدل
        // القديم المجدول قبل التحديث)، والحذف غير المتزامن
        // بالمعرّف نفسه قد يمسح الطلب الجديد. احذف فقط
        // المعلّقة التي لم تعد ضمن الجدولة، ولا تمسّ remote-*.
        let chosenIDs = Set(chosen.map { $0.request.identifier })
        center.getPendingNotificationRequests { pending in
            let staleIDs = pending.map(\.identifier).filter {
                ($0.hasPrefix("adhan-") || $0.hasPrefix("iqama-")
                    || $0.hasPrefix("silent-on-") || $0.hasPrefix("silent-off-")
                    || $0.hasPrefix("fajr-")) && !chosenIDs.contains($0)
            }
            if !staleIDs.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: staleIDs)
            }
            chosen.forEach { center.add($0.request) }
        }
    }

    /// وقت إطلاق تذكير: في وقته إن كان قادمًا، أو فورًا إن فات
    /// منذ أقل من 10 دقائق ولم يُطلق من قبل (علامة محفوظة)،
    /// وإلا لا شيء. يمنع ضياع التذكير عند فتح التطبيق بعد
    /// الأذان مباشرة وإعادة الجدولة.
    private func fireDate(scheduled: Date, now: Date, key: String,
                          deliveredIDs: Set<String>) -> Date? {
        if scheduled > now { return scheduled }
        guard now.timeIntervalSince(scheduled) < 600,
              !deliveredIDs.contains(key) else { return nil }
        let defaults = UserDefaults.standard
        let markKey = "fired-" + key
        guard !defaults.bool(forKey: markKey) else { return nil }
        defaults.set(true, forKey: markKey)
        return now.addingTimeInterval(5)
    }

    private func make(id: String, date: Date, title: String, body: String,
                      sound: String?, prayerIndex: Int,
                      kind: String,
                      interruption: UNNotificationInterruptionLevel = .active)
        -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["prayerIndex": prayerIndex, "kind": kind]
        if sound == "default" {
            content.sound = .default
        } else if let sound {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(sound))
        }
        content.interruptionLevel = interruption
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = state?.timeZone ?? .current
        var comps = cal.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)
        comps.timeZone = state?.timeZone ?? .current
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// فتح الإشعار: يكمل الأذان داخل التطبيق (تكبير أو كامل حسب اختيار المستخدم).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let idx = info["prayerIndex"] as? Int ?? -1
        // لمس إشعار رسالة قديم (من نسخة سابقة) ليس إغلاقًا: يفتح
        // التطبيق وتظهر النافذة الداخلية، وإغلاقها وحده ينهي الرسالة.
        // النسخة الحالية لا تنشر إشعارًا خارجيًا للرسائل أبدًا.
        if info["kind"] as? String == "remote",
           response.actionIdentifier
               == UNNotificationDefaultActionIdentifier,
           let remoteID = info["remoteID"] as? String {
            RemoteService.shared.noteTapped(
                id: remoteID,
                title: response.notification.request.content.title,
                body: response.notification.request.content.body,
                state: state ?? AppState.shared)
        }
        // فتح إشعار الإقامة أو منبه الفجر أو رسالة قديمة (remote) لا
        // يشغّل الأذان؛ الأذان فقط، والباقي يفتح التطبيق فقط.
        let age = Date().timeIntervalSince(response.notification.date)
        if info["kind"] as? String == "adhan", idx >= 0, age < 600,
           let state, state.adhanSound {
            AdhanPlayer.shared.play(state: state, prayerIndex: idx)
        }
        completionHandler()
    }
    /// التطبيق مفتوح وقت الأذان: يشغّل الأذان بنفسه داخل التطبيق بدل الإشعار.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        let info = notification.request.content.userInfo
        let idx = info["prayerIndex"] as? Int ?? -1
        if info["kind"] as? String == "remote"
            || notification.request.identifier.hasPrefix("remote-") {
            // إشعار رسالة قديم معلّق من نسخة سابقة: لا يظهر خارجيًا
            // أبدًا؛ الرسائل داخل التطبيق فقط، ويُنظَّف عند الفتح.
            completionHandler([])
        } else if info["kind"] as? String == "adhan", idx >= 0, let state {
            // صوت الأذان مقفل: لا أذان داخل التطبيق ولا صوت إشعار.
            if state.adhanSound {
                AdhanPlayer.shared.play(state: state, prayerIndex: idx)
                completionHandler([])
            } else {
                completionHandler([.banner])
            }
        } else if info["kind"] as? String == "silentOn" {
            // تذكير «حط صامت» يظهر بدون صوت حتى والتطبيق مفتوح.
            completionHandler([.banner])
        } else {
            completionHandler([.banner, .sound])
        }
    }
}

// MARK: - مشغّل الأذان داخل التطبيق + القفل بزر الصوت
final class AdhanPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = AdhanPlayer()
    @Published var playingPrayer: Int? = nil
    private var player: AVAudioPlayer?
    private var volumeObservation: NSKeyValueObservation?
    private var lastVolume: Float = AVAudioSession.sharedInstance().outputVolume

    func play(state: AppState, prayerIndex: Int) {
        stop()
        let file = state.fullAdhan ? "adhan_\(state.voice)" : "takbir_\(state.voice)"
        guard let url = Bundle.main.url(forResource: file, withExtension: "m4a") else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.play()
            playingPrayer = prayerIndex
            watchVolumeButtons()
        } catch { playingPrayer = nil }
    }

    /// أي ضغطة رفع أو خفض صوت أثناء الأذان تقفله نهائيًا لهذا الأذان.
    private func watchVolumeButtons() {
        lastVolume = AVAudioSession.sharedInstance().outputVolume
        volumeObservation = AVAudioSession.sharedInstance()
            .observe(\.outputVolume, options: [.new]) { [weak self] _, change in
                guard let self, let v = change.newValue, v != self.lastVolume else { return }
                self.stop()
            }
    }
    func stop() {
        player?.stop(); player = nil
        volumeObservation?.invalidate(); volumeObservation = nil
        playingPrayer = nil
    }
    func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) { stop() }
}

// MARK: - تحديث + رسالة عن بعد داخل التطبيق فقط
/// رسالة عمر عن بعد (نفس muezzin-version.json) تظهر نافذة داخلية
/// بصندوق أندرويد فقط، مرة واحدة لكل id حتى يغلقها المستخدم من
/// داخل التطبيق. قرار عمر (2026-12-29): لا إشعار خارجي للرسائل
/// أبدًا، ولا فحص في الخلفية خاص بها. الجلب عند كل فتح وعودة
/// للمقدمة (منع تكرار قصير نحو 10 ثوانٍ فقط) ودوريًا كل نحو
/// 60 ثانية أثناء فتح التطبيق؛ والتطبيق مقفل لا تصل الرسالة حتى
/// يُفتح. إشعارات رسائل قديمة (remote-*) نشرتها نسخ سابقة تُزال
/// عند الفتح/العودة، معلّقة ومسلّمة، دون مساس إشعارات
/// الأذان/الإقامة/الفجر (تُعرَّف ببادئة remote- أو kind=remote).
final class RemoteService {
    static let shared = RemoteService()
    private let jsonURL = URL(string:
        "https://drive.google.com/uc?id=1HgDvXZuhSQmuZaI4-jLjCNd4bjPI77fm&export=download")!
    private let lock = NSLock()
    private var checking = false
    private var lastCheck: Date? = nil
    private var foregroundTimer: Timer? = nil
    /// معرّفات رسائل كانت إشعاراتها الخارجية القديمة مسلّمة قبل
    /// أول تنظيف في هذه الجلسة؛ لازمة لترحيل seenRemoteIDs القديم
    /// (انظر apply) حتى لا يضيع التمييز بعد إزالة الإشعارات.
    private var legacyDeliveredIDs: Set<String>? = nil

    private struct Message {
        let id: String
        let title: String
        let text: String
    }

    // مفاتيح الحالة لكل id. seenRemoteIDs مفتاح النسخ القديمة
    // (1.14 علّمت عند النشر الخارجي، وقبلها عند إغلاق الداخلية)
    // ويبقى يُكتب عند الإغلاق لتوافق الرجوع لنسخة أقدم، ويُقرأ
    // مرة للترحيل في apply. remotePublishedIDs وremoteTappedIDs
    // بقايا النشر الخارجي السابق وتُمسح عند أول تنظيف.
    private let closedKey = "remoteClosedIDs"
    private let publishedKey = "remotePublishedIDs"
    private let tappedKey = "remoteTappedIDs"
    private let pendingKey = "remotePendingMessages"
    private let legacySeenKey = "seenRemoteIDs"

    private func ids(_ key: String) -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }
    private func addID(_ id: String, to key: String) {
        var list = ids(key)
        if !list.contains(id) {
            list.append(id)
            if list.count > 200 { list.removeFirst(list.count - 200) }
            UserDefaults.standard.set(list, forKey: key)
        }
    }
    private func removeID(_ id: String, from key: String) {
        var list = ids(key)
        if list.contains(id) {
            list.removeAll { $0 == id }
            UserDefaults.standard.set(list, forKey: key)
        }
    }
    /// الرسائل المعلّقة بترتيب وصولها: [{id,title,text}] حتى تظهر
    /// الداخلية بمحتواها ولو تعذّر الجلب أو تغيّر JSON بعد وصولها.
    private func pendingMessages() -> [Message] {
        let raw = UserDefaults.standard.array(forKey: pendingKey)
            as? [[String: String]] ?? []
        return raw.compactMap { d in
            guard let id = d["id"], let text = d["text"],
                  !text.isEmpty else { return nil }
            return Message(id: id, title: d["title"] ?? "", text: text)
        }
    }
    private func savePending(_ msg: Message) {
        var list = pendingMessages()
        if let i = list.firstIndex(where: { $0.id == msg.id }) {
            list[i] = msg
        } else {
            list.append(msg)
            if list.count > 20 { list.removeFirst(list.count - 20) }
        }
        UserDefaults.standard.set(
            list.map { ["id": $0.id, "title": $0.title, "text": $0.text] },
            forKey: pendingKey)
    }
    private func removePending(id: String) {
        let list = pendingMessages().filter { $0.id != id }
        UserDefaults.standard.set(
            list.map { ["id": $0.id, "title": $0.title, "text": $0.text] },
            forKey: pendingKey)
    }
    private func notificationID(_ id: String) -> String { "remote-\(id)" }

    /// إنهاء رسالة نهائيًا بإغلاق نافذتها الداخلية: تعليم مغلقة
    /// وحذف المعلّقة وإزالة أي إشعار خارجي قديم لها إن بقي.
    private func markClosed(id: String) {
        addID(id, to: closedKey)
        addID(id, to: legacySeenKey)
        removePending(id: id)
        removeID(id, from: publishedKey)
        removeID(id, from: tappedKey)
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(
            withIdentifiers: [notificationID(id)])
        center.removePendingNotificationRequests(
            withIdentifiers: [notificationID(id)])
    }

    /// إزالة إشعارات الرسائل القديمة كلها عند الفتح/العودة:
    /// المعلّقة والمسلّمة التي معرّفها remote-* أو kind=remote
    /// فقط، فلا تُمسّ إشعارات الأذان/الإقامة/الفجر. قبل الإزالة
    /// تُحفظ معرّفات المسلّمة لترحيل seenRemoteIDs في apply.
    private func removeLegacyRemoteNotifications() async {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let pending = await center.pendingNotificationRequests()
        func isRemote(_ request: UNNotificationRequest) -> Bool {
            request.identifier.hasPrefix("remote-")
                || request.content.userInfo["kind"] as? String == "remote"
        }
        let deliveredRemote = delivered.filter { isRemote($0.request) }
        if legacyDeliveredIDs == nil {
            legacyDeliveredIDs = Set(deliveredRemote.map {
                String($0.request.identifier.dropFirst("remote-".count))
            })
        }
        let deliveredIDs = deliveredRemote.map { $0.request.identifier }
        if !deliveredIDs.isEmpty {
            center.removeDeliveredNotifications(
                withIdentifiers: deliveredIDs)
        }
        let pendingIDs = pending.filter { isRemote($0) }
            .map { $0.identifier }
        if !pendingIDs.isEmpty {
            center.removePendingNotificationRequests(
                withIdentifiers: pendingIDs)
        }
        // بقايا حالة النشر الخارجي السابق لم تعد لازمة.
        UserDefaults.standard.removeObject(forKey: publishedKey)
        UserDefaults.standard.removeObject(forKey: tappedKey)
    }

    /// عرض أول معلّقة غير مغلقة داخليًا، مع إبقاء المعروضة حاليًا
    /// إن بقيت صالحة.
    @MainActor
    private func presentPending(state: AppState) {
        let closed = ids(closedKey)
        let pending = pendingMessages()
            .filter { !closed.contains($0.id) }
        if let current = state.remoteMessage,
           let still = pending.first(where: { $0.id == current.id }) {
            state.remoteMessage = RemoteDialogMessage(
                id: still.id, title: still.title, text: still.text)
            return
        }
        if let first = pending.first {
            state.remoteMessage = RemoteDialogMessage(
                id: first.id, title: first.title, text: first.text)
        } else {
            state.remoteMessage = nil
        }
    }

    /// عند الفتح والعودة للمقدمة: نظّف إشعارات الرسائل القديمة
    /// أولًا ثم اسمح بعرض الداخلية (remoteReady).
    func prepareForForeground(state: AppState) {
        Task { [weak self] in
            guard let self else { return }
            await self.removeLegacyRemoteNotifications()
            await MainActor.run {
                self.presentPending(state: state)
                state.remoteReady = true
            }
        }
    }

    /// إغلاق النافذة الداخلية (زر «إغلاق» أو الضغط خارجها):
    /// تُعلَّم الرسالة مغلقة نهائيًا، ثم تظهر أي معلّقة تالية.
    func dismissInternal(id: String, state: AppState) {
        markClosed(id: id)
        if state.remoteMessage?.id == id { state.remoteMessage = nil }
        prepareForForeground(state: state)
    }

    /// لمس إشعار رسالة قديم من نسخة سابقة: ليس إغلاقًا؛ تظهر
    /// الداخلية بمحتوى المعلّقة أو بمحتوى الإشعار نفسه.
    func noteTapped(id: String, title: String, body: String,
                    state: AppState) {
        if ids(closedKey).contains(id) {
            markClosed(id: id)
            return
        }
        if !pendingMessages().contains(where: { $0.id == id }),
           !body.isEmpty {
            savePending(Message(id: id, title: title, text: body))
        }
        if let msg = pendingMessages().first(where: { $0.id == id }) {
            DispatchQueue.main.async {
                state.remoteMessage = RemoteDialogMessage(
                    id: msg.id, title: msg.title, text: msg.text)
                state.remoteReady = true
            }
        }
    }

    // MARK: الجلب عند الفتح وأثناء فتح التطبيق

    /// شريط التحديث يودي آبل ستور؛ الرسالة الجديدة تظهر نافذة
    /// داخلية فقط (أولوية العرض في AlMuadhinApp). فحص عند كل فتح
    /// وعودة للمقدمة ومن المؤقّت الدوري أثناء الفتح؛ الفاصل
    /// القصير (نحو 10 ثوانٍ) منع تكرار للنداءات المتزامنة فقط
    /// (فتح + عودة معًا)، وليس خنقًا يؤخر رسالة جديدة. لا فحص
    /// في الخلفية.
    func check(state: AppState) {
        lock.lock()
        if checking { lock.unlock(); return }
        if let lastCheck, Date().timeIntervalSince(lastCheck) < 10 {
            lock.unlock(); return
        }
        checking = true
        lastCheck = Date()
        lock.unlock()
        let english = state.english
        Task { [weak self] in
            guard let self else { return }
            if let obj = await self.fetchJSON() {
                await self.apply(obj, state: state, english: english)
            }
            self.lock.lock()
            self.checking = false
            self.lock.unlock()
        }
    }

    /// فحص دوري كل نحو 60 ثانية ما دام التطبيق في المقدمة، حتى
    /// تصل رسالة تُرسل والتطبيق مفتوح دون إعادة فتحه. يُبدأ عند
    /// الفتح والعودة للمقدمة ويُوقف عند الذهاب للخلفية (دورة
    /// حياة المشهد في AlMuadhinApp) فلا يعمل ولا يستهلك بالخلفية.
    func startForegroundPolling(state: AppState) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.foregroundTimer == nil else { return }
            let timer = Timer(timeInterval: 60, repeats: true) {
                [weak self] _ in
                self?.check(state: state)
            }
            timer.tolerance = 5
            RunLoop.main.add(timer, forMode: .common)
            self.foregroundTimer = timer
        }
    }

    func stopForegroundPolling() {
        DispatchQueue.main.async { [weak self] in
            self?.foregroundTimer?.invalidate()
            self?.foregroundTimer = nil
        }
    }

    private func fetchJSON() async -> [String: Any]? {
        // كاسر كاش بوقت الجلب في الرابط نفسه، فوق تجاهل الكاش
        // المحلي: وسيط Drive/CDN قد يعيد نسخة قديمة من JSON
        // لولا اختلاف الرابط في كل جلب.
        var comps = URLComponents(url: jsonURL,
                                  resolvingAgainstBaseURL: false)
        var items = comps?.queryItems ?? []
        items.append(URLQueryItem(
            name: "t",
            value: String(Int(Date().timeIntervalSince1970))))
        comps?.queryItems = items
        var req = URLRequest(url: comps?.url ?? jsonURL,
                             timeoutInterval: 20)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse,
               !(200..<300).contains(http.statusCode) {
                return nil
            }
            return try JSONSerialization.jsonObject(with: data)
                as? [String: Any]
        } catch {
            return nil
        }
    }

    private func apply(_ obj: [String: Any], state: AppState,
                       english: Bool) async {
        await MainActor.run {
            let build = Int(Bundle.main
                .infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
            if let iosCode = obj["iosVersionCode"] as? Int,
               iosCode > build,
               let store = obj["iosStoreURL"] as? String,
               let url = URL(string: store) {
                state.updateBanner = (obj["iosVersion"] as? String ?? "", url)
            } else {
                state.updateBanner = nil
                state.updateBannerHidden = false
            }
        }
        // إشعارات رسائل قديمة تُزال قبل أي عرض، ولا يُنشر جديد.
        await removeLegacyRemoteNotifications()
        // iosRemoteMessage لآيفون فقط وله الأولوية: أول رسالة
        // صالحة منه أو من remoteMessage المشترك هي رسالة آيفون،
        // وإن كانت مغلقة لا تُستبدل بالمشتركة بعدها.
        var candidate: Message? = nil
        for key in ["iosRemoteMessage", "remoteMessage"] {
            guard let rm = obj[key] as? [String: Any],
                  let rawID = rm["id"] as? String,
                  !rawID.trimmingCharacters(in: .whitespacesAndNewlines)
                      .isEmpty
            else { continue }
            let id = String(rawID
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(128))
            let title = ((english ? rm["titleEn"] as? String : nil)
                ?? rm["title"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let text = ((english ? rm["textEn"] as? String : nil)
                ?? rm["text"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            candidate = Message(id: id, title: title, text: text)
            break
        }
        guard let msg = candidate else {
            await MainActor.run {
                presentPending(state: state)
                state.remoteReady = true
            }
            return
        }
        if ids(closedKey).contains(msg.id) {
            markClosed(id: msg.id)
            await MainActor.run {
                presentPending(state: state)
                state.remoteReady = true
            }
            return
        }
        // ترحيل النسخ القديمة: id في seenRemoteIDs بلا معلّقة يعني
        // إما أُغلقت داخليًا قديمًا أو نُشرت خارجيًا في 1.14. إن
        // كان إشعارها القديم مسلّمًا قبل التنظيف فلم تُغلق بعد:
        // تظهر داخليًا مرة واحدة؛ وإن غاب عُدّت منتهية فلا تعود.
        let known = pendingMessages().contains { $0.id == msg.id }
        if !known, ids(legacySeenKey).contains(msg.id) {
            let wasDelivered = legacyDeliveredIDs?.contains(msg.id)
                ?? false
            if wasDelivered {
                savePending(msg)
            } else {
                markClosed(id: msg.id)
                await MainActor.run {
                    presentPending(state: state)
                    state.remoteReady = true
                }
                return
            }
        } else {
            savePending(msg)
        }
        await MainActor.run {
            presentPending(state: state)
            state.remoteReady = true
        }
    }
}

// MARK: - الملاحظات: نفس نموذج قوقل، بدون إظهار الوجهة
enum FeedbackService {
    private static let endpoint = URL(string:
        "https://docs.google.com/forms/d/e/1FAIpQLScxca6x39xtqnV7AQFHUkEM-P57B27JGcamtwdV-9LxQ3NGOA/formResponse")!
    static func send(note: String, completion: @escaping (Bool) -> Void) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        var sys = utsname(); uname(&sys)
        let model = withUnsafeBytes(of: &sys.machine) { raw in
            String(bytes: raw.prefix { $0 != 0 }, encoding: .utf8) ?? "iPhone"
        }
        let device = "iOS \(model) iOS \(UIDevice.current.systemVersion) app \(version) (\(build))"
        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "entry.1194122097",
                         value: note.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: "entry.1778719372", value: device),
        ]
        var req = URLRequest(url: endpoint, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async { completion(code == 200 || code == 302) }
        }.resume()
    }
}
