import Foundation
import CoreLocation
import UserNotifications
import AVFoundation
import MediaPlayer
import UIKit
import BackgroundTasks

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
        // احذف إشعارات الصلوات القديمة بمعرّفاتها المعروفة فقط (نفس
        // مخطط التسمية أدناه: 10 أيام × 5 صلوات + منبه فجر كل يوم).
        // removeAllPending كان سيحذف أيضًا إشعار رسالة عمر عن بعد
        // (remote-*) إن كان مجدولًا لحظتها؛ المنشور أصلًا لا يُمسّ هنا.
        var prayerIDs: [String] = []
        for dayOffset in 0..<10 {
            for order in 0..<5 {
                prayerIDs.append("adhan-\(dayOffset)-\(order)")
                prayerIDs.append("iqama-\(dayOffset)-\(order)")
            }
            prayerIDs.append("fajr-\(dayOffset)")
        }
        center.removePendingNotificationRequests(withIdentifiers: prayerIDs)
        var requests: [(date: Date, request: UNNotificationRequest)] = []
        let now = Date()
        // حد iOS: 64 إشعارًا مجدولًا. مثل أندرويد: أذان وإقامة لكل صلاة
        // من الصلوات الخمس + منبه فجر، فنأخذ أقرب 64 زمنيًا (نحو 6 أيام)
        // وتتعبأ من جديد عند كل فتح/عودة أو تغيير إعداد.
        for dayOffset in 0..<10 {
            var dayCal = Calendar(identifier: .gregorian)
            dayCal.timeZone = state.timeZone
            let day = dayCal.date(byAdding: .day, value: dayOffset, to: now) ?? now
            let times = DayTimes.compute(snapshot: state.snapshot(), on: day)
            for (order, idx) in PrayerCalc.prayers.enumerated() {
                let t = times.dates[idx]
                if t > now {
                    requests.append((t, make(id: "adhan-\(dayOffset)-\(order)", date: t,
                                         title: state.t("أذان \(state.prayerName(idx))",
                                                        "\(state.prayerName(idx)) adhan"),
                                         body: state.t("دخل وقت صلاة \(state.prayerName(idx)) — الإقامة بعد \(state.iqama[order]) دقيقة",
                                                       "It is \(state.prayerName(idx)) time — iqama in \(state.iqama[order]) min"),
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
                        id: "iqama-\(dayOffset)-\(order)", date: iqama,
                        title: state.t("حان وقت إقامة صلاة \(state.prayerName(idx))",
                                       "It is iqama time for \(state.prayerName(idx))"),
                        body: state.t("تقبل الله منا ومنكم",
                                      "May Allah accept it from us and from you"),
                        sound: "default", prayerIndex: idx, kind: "iqama")))
                }
                if idx == 0 && state.fajrAlarmEnabled {
                    let alarm = t.addingTimeInterval(-Double(state.fajrAlarmMinutes) * 60)
                    if alarm > now {
                        requests.append((alarm, make(id: "fajr-\(dayOffset)", date: alarm,
                                             title: state.t("منبه الفجر", "Fajr alarm"),
                                             body: state.t("باقي \(state.fajrAlarmMinutes) دقائق على الفجر",
                                                           "\(state.fajrAlarmMinutes) min to Fajr"),
                                             sound: "fajr_alarm.caf", prayerIndex: -1,
                                             kind: "fajr")))
                    }
                }
            }
        }
        requests.sorted { $0.date < $1.date }.prefix(64)
            .forEach { center.add($0.request) }
    }

    private func make(id: String, date: Date, title: String, body: String,
                      sound: String?, prayerIndex: Int,
                      kind: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["prayerIndex": prayerIndex, "kind": kind]
        if sound == "default" {
            content.sound = .default
        } else if let sound {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(sound))
        }
        content.interruptionLevel = .timeSensitive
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
        // لمس إشعار رسالة عمر ليس إغلاقًا: يفتح التطبيق وتظهر
        // النافذة الداخلية نفسها، وإغلاقها وحده ينهي الرسالة.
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
        // فتح إشعار الإقامة أو منبه الفجر أو رسالة عمر (remote) لا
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
        if info["kind"] as? String == "adhan", idx >= 0, let state {
            // صوت الأذان مقفل: لا أذان داخل التطبيق ولا صوت إشعار.
            if state.adhanSound {
                AdhanPlayer.shared.play(state: state, prayerIndex: idx)
                completionHandler([])
            } else {
                completionHandler([.banner])
            }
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

// MARK: - تحديث + رسالة عن بعد داخل التطبيق وخارجه متزامنتين
/// رسالة عمر عن بعد (نفس muezzin-version.json) تظهر إشعار نظام
/// خارجيًا ونافذة داخلية بصندوق أندرويد معًا، ولكل id حالة واحدة:
/// إغلاق الداخلية يزيل الإشعار الخارجي فورًا ويعلّم id مغلقًا،
/// ومسح الإشعار الخارجي يمنع الداخلية. حدّ iOS الصريح: لا حدث
/// موثوق عند مسح المستخدم للإشعار والتطبيق مغلق، فيُكتشف المسح
/// عند أول فتح/عودة للمقدمة تالية بفحص getDeliveredNotifications:
/// إن سبق نشر إشعار لهذا id وغاب من القائمة ولم يُلمس عُدّ مغلقًا.
/// اللمس ليس إغلاقًا (didReceive يعلّمه ملموسًا فلا يُحسب مسحًا،
/// وتظهر الداخلية حتى تُغلق). الجلب عند كل فتح وعودة للمقدمة
/// (منع تكرار قصير نحو 10 ثوانٍ فقط) ودوريًا كل نحو 60 ثانية
/// أثناء المقدمة، وفي الخلفية عبر BGAppRefreshTask وBGProcessingTask
/// بأقرب وقت ممكن (earliestBeginDate = الآن، بلا تأخير مصطنع)؛
/// وقت التشغيل الفعلي في الخلفية يقرره النظام وحده وقد يؤخره
/// دقائق أو أكثر حسب الاستخدام والبطارية، فلا وصول فوري مضمون
/// دون APNs من خادم.
final class RemoteService {
    static let shared = RemoteService()
    /// معرّفات ثابتة لمهام الخلفية؛ يجب أن تطابق
    /// BGTaskSchedulerPermittedIdentifiers في project.yml.
    static let backgroundTaskIdentifier = "com.omar.almuadhin.remote-refresh"
    /// قناة ثانية مستقلة: مهمة معالجة يشغّلها النظام عادة وقت
    /// الخمول/الشحن؛ ليست أسرع من التحديث لكنها فرصة إضافية
    /// إن أخّر النظام مهمة التحديث أو نفدت ميزانيتها.
    static let processingTaskIdentifier = "com.omar.almuadhin.remote-processing"
    private let jsonURL = URL(string:
        "https://drive.google.com/uc?id=1HgDvXZuhSQmuZaI4-jLjCNd4bjPI77fm&export=download")!
    private let lock = NSLock()
    private var checking = false
    private var lastCheck: Date? = nil
    private var foregroundTimer: Timer? = nil
    private var publishingIDs: Set<String> = []

    private struct Message {
        let id: String
        let title: String
        let text: String
    }

    // مفاتيح الحالة لكل id. seenRemoteIDs مفتاح النسخ السابقة
    // (1.14 علّمت عند النشر، وقبلها عند إغلاق الداخلية) ويبقى
    // يُكتب عند النشر والإغلاق لتوافق الرجوع لنسخة أقدم، ويُقرأ
    // مرة للترحيل في apply.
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
    /// الداخلية بمحتواها ولو تعذّر الجلب أو تغيّر JSON بعد النشر.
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

    /// إنهاء رسالة نهائيًا: تعليم مغلقة وحذف المعلّقة وإزالة
    /// الإشعار الخارجي المسلّم والمعلّق فورًا.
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

    /// كشف المسح الخارجي: معلّقة سبق نشر إشعارها وغاب من
    /// المسلّمة ولم تُلمس = مسحها المستخدم فتُغلق ولا تظهر
    /// داخليًا. غير المنشورة (إذن مرفوض) لا تُمسّ هنا.
    private func closeSwipedPending() async {
        let delivered = await UNUserNotificationCenter.current()
            .deliveredNotifications()
        let deliveredIDs = Set(delivered.map { $0.request.identifier })
        let published = ids(publishedKey)
        for msg in pendingMessages() {
            // اللمس والإغلاق يُقرآن طازجين لكل رسالة: لمس يصل
            // أثناء الفحص لا يُحسب مسحًا ولا يُغلق الرسالة.
            if published.contains(msg.id),
               !deliveredIDs.contains(notificationID(msg.id)),
               !ids(tappedKey).contains(msg.id),
               !ids(closedKey).contains(msg.id) {
                markClosed(id: msg.id)
            }
        }
    }

    /// عرض أول معلّقة غير مغلقة داخليًا، مع إبقاء المعروضة حاليًا
    /// إن بقيت صالحة (رسالة ملموسة لا تُستبدل بأقدم منها).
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

    /// عند الفتح والعودة للمقدمة (بلا خنق الجلب): افحص المسح
    /// أولًا ثم اسمح بعرض الداخلية (remoteReady).
    func reconcile(state: AppState) {
        Task { [weak self] in
            guard let self else { return }
            await self.closeSwipedPending()
            await MainActor.run {
                self.presentPending(state: state)
                state.remoteReady = true
            }
        }
    }

    /// إغلاق النافذة الداخلية (زر «إغلاق» أو الضغط خارجها):
    /// يُلغى الإشعار الخارجي فورًا وتُعلَّم الرسالة مغلقة، ثم
    /// تظهر أي معلّقة تالية بعد فحص مسحها.
    func dismissInternal(id: String, state: AppState) {
        markClosed(id: id)
        if state.remoteMessage?.id == id { state.remoteMessage = nil }
        reconcile(state: state)
    }

    /// لمس الإشعار الخارجي: ليس إغلاقًا. يُعلَّم ملموسًا حتى لا
    /// يُحسب غيابه من المسلّمة مسحًا، وتظهر الداخلية بمحتوى
    /// المعلّقة أو بمحتوى الإشعار نفسه (رسائل 1.14 بلا معلّقة).
    func noteTapped(id: String, title: String, body: String,
                    state: AppState) {
        if ids(closedKey).contains(id) {
            markClosed(id: id)
            return
        }
        addID(id, to: tappedKey)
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

    // MARK: مهام الخلفية BGAppRefreshTask + BGProcessingTask

    /// يُستدعى من AlMuadhinApp.init قبل انتهاء الإقلاع كما تشترط آبل.
    func registerBackgroundRefresh() {
        for identifier in [Self.backgroundTaskIdentifier,
                           Self.processingTaskIdentifier] {
            BGTaskScheduler.shared.register(
                forTaskWithIdentifier: identifier,
                using: nil) { [weak self] task in
                guard let self else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.handleBackgroundTask(task)
            }
        }
    }

    /// جدولة المهمتين بأقرب وقت ممكن: earliestBeginDate = الآن،
    /// بلا أي تأخير مصطنع (كان 15 دقيقة من لحظة الإغلاق فاستحال
    /// وصول رسالة تُرسل بعد دقيقة-دقيقتين). هذا حد أدنى فقط؛
    /// النظام وحده يقرر وقت التشغيل الفعلي وقد يؤخره دقائق أو
    /// ساعات حسب الاستخدام والبطارية و«تحديث التطبيقات في
    /// الخلفية». تُستدعى عند الإقلاع والفتح والعودة للمقدمة
    /// ودخول الخلفية وداخل معالج المهمة نفسه، فتبقى دائمًا
    /// مهمة معلّقة جاهزة لأقرب فرصة يمنحها النظام. قد يرفض
    /// النظام الجدولة إن أوقف المستخدم تحديث الخلفية؛ لا حيلة.
    func scheduleBackgroundTasks() {
        let refresh = BGAppRefreshTaskRequest(
            identifier: Self.backgroundTaskIdentifier)
        refresh.earliestBeginDate = Date()
        try? BGTaskScheduler.shared.submit(refresh)
        let processing = BGProcessingTaskRequest(
            identifier: Self.processingTaskIdentifier)
        processing.earliestBeginDate = Date()
        processing.requiresNetworkConnectivity = true
        processing.requiresExternalPower = false
        try? BGTaskScheduler.shared.submit(processing)
    }

    private func handleBackgroundTask(_ task: BGTask) {
        // جدوِل التاليتين أولًا حتى تستمر السلسلة لو انتهت مهلة هذه.
        scheduleBackgroundTasks()
        let completion = BackgroundTaskCompletion(task: task)
        task.expirationHandler = { completion.expire() }
        let work = Task {
            let ok = await self.refreshInBackground()
            completion.finish(success: ok && !Task.isCancelled)
        }
        completion.setWork(work)
    }

    /// جلب الخلفية: نفس JSON، ينشر إشعار الجديد خارجيًا ويحفظه
    /// معلّقًا للداخلية عند الفتح التالي، ويحدّث شريط التحديث.
    /// لا يعرض داخلية وهو في الخلفية. لا يمسّ إشعارات الأذان/الإقامة.
    private func refreshInBackground() async -> Bool {
        guard let obj = await fetchJSON(), !Task.isCancelled else {
            return false
        }
        // اللغة من التخزين المحفوظ نفسه الذي يكتبه AppState.english.
        let english = UserDefaults.standard.bool(forKey: "english")
        await apply(obj, state: AppState.shared, english: english,
                    foreground: false)
        return !Task.isCancelled
    }

    // MARK: الجلب عند الفتح

    /// شريط التحديث يودي آبل ستور؛ الرسالة الجديدة تُنشر خارجيًا
    /// وتُعرض داخليًا معًا (أولوية العرض في AlMuadhinApp).
    /// فحص عند كل فتح وعودة للمقدمة ومن المؤقّت الدوري؛ الفاصل
    /// القصير (نحو 10 ثوانٍ) منع تكرار للنداءات المتزامنة فقط
    /// (فتح + عودة معًا)، وليس خنقًا يؤخر رسالة جديدة.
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
                await self.apply(obj, state: state, english: english,
                                 foreground: true)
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
                       english: Bool, foreground: Bool) async {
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
        // مسح خارجي سابق يُغلق معلّقته قبل أي عرض أو إعادة نشر.
        await closeSwipedPending()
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
            if foreground {
                await MainActor.run {
                    presentPending(state: state)
                    state.remoteReady = true
                }
            }
            return
        }
        if ids(closedKey).contains(msg.id) {
            markClosed(id: msg.id)
            if foreground {
                await MainActor.run {
                    presentPending(state: state)
                    state.remoteReady = true
                }
            }
            return
        }
        // ترحيل 1.14 وما قبلها: id في seenRemoteIDs بلا حالة جديدة
        // يعني إما أُغلقت داخليًا قديمًا أو نُشرت خارجيًا في 1.14.
        // إن إشعارها ما زال مسلّمًا فلم تُمسح: تُتبنّى معلّقة
        // وتظهر داخليًا أيضًا؛ وإن غاب عُدّت منتهية فلا تظهر.
        let known = ids(publishedKey).contains(msg.id)
            || pendingMessages().contains { $0.id == msg.id }
        if !known, ids(legacySeenKey).contains(msg.id) {
            let delivered = await UNUserNotificationCenter.current()
                .deliveredNotifications()
            if delivered.contains(where: {
                $0.request.identifier == notificationID(msg.id)
            }) {
                savePending(msg)
                addID(msg.id, to: publishedKey)
            } else {
                markClosed(id: msg.id)
                if foreground {
                    await MainActor.run {
                        presentPending(state: state)
                        state.remoteReady = true
                    }
                }
                return
            }
        } else {
            savePending(msg)
        }
        // خارجي مرة واحدة لكل id؛ إن تعذّر (إذن مرفوض) تبقى
        // معلّقة غير منشورة فتُعاد محاولتها عند جلب لاحق،
        // والداخلية تظهر عند الفتح على أي حال.
        if !ids(publishedKey).contains(msg.id) {
            await publish(msg, english: english)
        }
        if foreground {
            await MainActor.run {
                presentPending(state: state)
                state.remoteReady = true
            }
        }
    }

    /// نشر الرسالة إشعار نظام خارجيًا مرة واحدة لكل id، بعنوانها
    /// أو «المؤذن»، ونصها كاملًا، وبصوت الإشعار الافتراضي.
    /// التعليم منشورًا بعد قبول النظام فقط، لا عند مجرد المحاولة.
    private func publish(_ msg: Message, english: Bool) async {
        lock.lock()
        guard !ids(closedKey).contains(msg.id),
              !ids(publishedKey).contains(msg.id),
              !publishingIDs.contains(msg.id)
        else {
            lock.unlock()
            return
        }
        publishingIDs.insert(msg.id)
        lock.unlock()
        defer {
            lock.lock()
            publishingIDs.remove(msg.id)
            lock.unlock()
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            // لا إذن: لا نشر ولا تعليم؛ تُعاد المحاولة عند جلب لاحق.
            return
        }
        if Task.isCancelled { return }

        let content = UNMutableNotificationContent()
        content.title = msg.title.isEmpty
            ? (english ? "Al Muadhin" : "المؤذن") : msg.title
        content.body = msg.text
        content.sound = .default
        // .active: يظهر منبثقًا بصوت افتراضي دون أي entitlement
        // (timeSensitive يحتاج entitlement فلا يُشترط هنا)،
        // ويحترم الصامت وFocus كما إشعارات النظام العادية.
        content.interruptionLevel = .active
        content.userInfo = ["kind": "remote", "remoteID": msg.id]
        // معرّف ثابت بادئته remote- حتى لا تحذفه إعادة جدولة
        // الصلوات، وtrigger nil يعني تسليمًا فوريًا خارجيًا.
        let request = UNNotificationRequest(
            identifier: notificationID(msg.id), content: content,
            trigger: nil)
        do {
            try await center.add(request)
        } catch {
            // لم يقبلها النظام: لا تعليم، وتُعاد عند الجلب التالي.
            return
        }
        // أُغلقت داخليًا أثناء النشر: لا يعود إشعارها الخارجي.
        if ids(closedKey).contains(msg.id) {
            center.removeDeliveredNotifications(
                withIdentifiers: [notificationID(msg.id)])
            return
        }
        addID(msg.id, to: publishedKey)
        addID(msg.id, to: legacySeenKey)
    }
}

/// إنهاء مهمة الخلفية مرة واحدة فقط: نجاح العمل أو انتهاء المهلة
/// (expiration) أيهما أولًا، مع إلغاء العمل عند انتهاء المهلة.
private final class BackgroundTaskCompletion {
    private let task: BGTask
    private let lock = NSLock()
    private var finished = false
    private var work: Task<Void, Never>?

    init(task: BGTask) { self.task = task }

    func setWork(_ work: Task<Void, Never>) {
        lock.lock()
        self.work = work
        let alreadyFinished = finished
        lock.unlock()
        if alreadyFinished { work.cancel() }
    }

    func expire() {
        lock.lock()
        let work = self.work
        lock.unlock()
        work?.cancel()
        finish(success: false)
    }

    func finish(success: Bool) {
        lock.lock()
        guard !finished else {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        task.setTaskCompleted(success: success)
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
