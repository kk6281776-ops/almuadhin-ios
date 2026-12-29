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

// MARK: - تحديث + رسالة عن بعد كإشعار خارجي من نفس muezzin-version.json
/// رسائل عمر المستقبلية لكل النسخ تُنشر إشعار نظام محليًا خارجيًا
/// (أغلب الناس لا يفتحون التطبيق)، لا نافذة داخلية أبدًا. مرة واحدة
/// لكل id: لا يُعلَّم id في seenRemoteIDs إلا بعد قبول النظام
/// للإشعار وبإذن إشعارات ممنوح؛ إن رُفض الإذن أو فشلت الجدولة
/// يبقى غير معلَّم فيُعاد نشره عند الجلب التالي (فتح أو خلفية).
/// الجلب عند الفتح وعبر BGAppRefreshTask في الخلفية بنحو 6 ساعات؛
/// وقت التشغيل الفعلي يقرره النظام ولا ضمان فوري (انظر README).
final class RemoteService {
    static let shared = RemoteService()
    /// معرّف ثابت لمهمة الخلفية؛ يجب أن يطابق
    /// BGTaskSchedulerPermittedIdentifiers في project.yml.
    static let backgroundTaskIdentifier = "com.omar.almuadhin.remote-refresh"
    private let jsonURL = URL(string:
        "https://drive.google.com/uc?id=1HgDvXZuhSQmuZaI4-jLjCNd4bjPI77fm&export=download")!
    private let lock = NSLock()
    private var checking = false
    private var lastCheck: Date? = nil
    private var publishingIDs: Set<String> = []

    private struct Message {
        let id: String
        let title: String
        let text: String
    }

    // MARK: مهمة الخلفية BGAppRefreshTask

    /// يُستدعى من AlMuadhinApp.init قبل انتهاء الإقلاع كما تشترط آبل.
    func registerBackgroundRefresh() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundTaskIdentifier,
            using: nil) { [weak self] task in
            guard let self, let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self.handleBackgroundRefresh(refresh)
        }
    }

    /// جدولة التشغيل التالي بعد نحو 6 ساعات كأقرب وقت؛ النظام قد
    /// يؤخره أكثر حسب الاستخدام والبطارية. تُستدعى عند الفتح وعند
    /// الذهاب للخلفية وبعد كل تشغيل خلفي. قد يرفض النظام الجدولة
    /// إن أوقف المستخدم «تحديث التطبيقات في الخلفية»؛ لا شيء نفعله.
    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(
            identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handleBackgroundRefresh(_ task: BGAppRefreshTask) {
        // جدوِل التالي أولًا حتى تستمر السلسلة لو انتهت مهلة هذه.
        scheduleBackgroundRefresh()
        let completion = BackgroundTaskCompletion(task: task)
        task.expirationHandler = { completion.expire() }
        let work = Task {
            let ok = await self.refreshInBackground()
            completion.finish(success: ok && !Task.isCancelled)
        }
        completion.setWork(work)
    }

    /// جلب الخلفية: نفس JSON، ينشر الجديد فقط، ويحدّث شريط التحديث
    /// في الحالة المشتركة فيظهر عند فتح التطبيق التالي. لا يمسّ
    /// إشعارات الأذان/الإقامة (لا إعادة جدولة صلوات من هنا).
    private func refreshInBackground() async -> Bool {
        guard let obj = await fetchJSON(), !Task.isCancelled else {
            return false
        }
        // اللغة من التخزين المحفوظ نفسه الذي يكتبه AppState.english.
        let english = UserDefaults.standard.bool(forKey: "english")
        await apply(obj, state: AppState.shared, english: english)
        return !Task.isCancelled
    }

    // MARK: الجلب عند الفتح

    /// شريط التحديث يودي آبل ستور؛ الرسالة الجديدة تُنشر إشعارًا
    /// خارجيًا فورًا بدل أي نافذة داخلية، حتى لو «وش الجديد» ظاهر.
    func check(state: AppState) {
        lock.lock()
        if checking { lock.unlock(); return }
        if let lastCheck, Date().timeIntervalSince(lastCheck) < 300 {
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

    private func fetchJSON() async -> [String: Any]? {
        var req = URLRequest(url: jsonURL, timeoutInterval: 20)
        req.cachePolicy = .reloadIgnoringLocalCacheData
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
        // iosRemoteMessage لآيفون فقط (أندرويد/هواوي لا يقرآنه)،
        // وله الأولوية على remoteMessage المشترك بين كل النسخ.
        let seen = UserDefaults.standard
            .stringArray(forKey: "seenRemoteIDs") ?? []
        for key in ["iosRemoteMessage", "remoteMessage"] {
            guard let rm = obj[key] as? [String: Any],
                  let rawID = rm["id"] as? String,
                  !rawID.trimmingCharacters(in: .whitespacesAndNewlines)
                      .isEmpty
            else { continue }
            let id = String(rawID
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(128))
            if seen.contains(id) { continue }
            let title = ((english ? rm["titleEn"] as? String : nil)
                ?? rm["title"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let text = ((english ? rm["textEn"] as? String : nil)
                ?? rm["text"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }
            // أول رسالة جديدة صالحة هي المقصودة؛ إن تعذّر نشرها
            // (إذن مرفوض مثلًا) لا ننشر المشتركة بدلها ولا نعلّمها.
            await publish(Message(id: id, title: title, text: text),
                          english: english)
            break
        }
    }

    /// نشر الرسالة إشعار نظام خارجيًا مرة واحدة لكل id، بعنوانها
    /// أو «المؤذن»، ونصها كاملًا، وبصوت الإشعار الافتراضي.
    private func publish(_ msg: Message, english: Bool) async {
        lock.lock()
        let seen = UserDefaults.standard
            .stringArray(forKey: "seenRemoteIDs") ?? []
        guard !seen.contains(msg.id), !publishingIDs.contains(msg.id)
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
        content.userInfo = ["kind": "remote", "remoteID": msg.id]
        // معرّف ثابت بادئته remote- حتى لا تحذفه إعادة جدولة
        // الصلوات، وtrigger nil يعني تسليمًا فوريًا خارجيًا.
        let request = UNNotificationRequest(
            identifier: "remote-\(msg.id)", content: content, trigger: nil)
        do {
            try await center.add(request)
        } catch {
            // لم يقبلها النظام: لا تعليم، وتُعاد عند الجلب التالي.
            return
        }
        // التعليم بعد قبول/جدولة الإشعار بنجاح فقط.
        lock.lock()
        var updated = UserDefaults.standard
            .stringArray(forKey: "seenRemoteIDs") ?? []
        if !updated.contains(msg.id) {
            updated.append(msg.id)
            UserDefaults.standard.set(updated, forKey: "seenRemoteIDs")
        }
        lock.unlock()
    }
}

/// إنهاء مهمة الخلفية مرة واحدة فقط: نجاح العمل أو انتهاء المهلة
/// (expiration) أيهما أولًا، مع إلغاء العمل عند انتهاء المهلة.
private final class BackgroundTaskCompletion {
    private let task: BGAppRefreshTask
    private let lock = NSLock()
    private var finished = false
    private var work: Task<Void, Never>?

    init(task: BGAppRefreshTask) { self.task = task }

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
