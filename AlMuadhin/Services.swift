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
        // المنطقة الزمنية تلقائية فورًا من الجهاز، ثم تُدقَّق من مكان GPS نفسه.
        state.timeZoneID = TimeZone.current.identifier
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

// MARK: - الإشعارات: أذان قصير ≤30ث + منبه فجر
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
        center.removeAllPendingNotificationRequests()
        var requests: [UNNotificationRequest] = []
        // حد iOS: 64 إشعارًا مجدولًا؛ نجدول 10 أيام × (5 صلوات + منبه فجر) = 60.
        for dayOffset in 0..<10 {
            let day = Date().addingTimeInterval(Double(dayOffset) * 86400)
            let times = DayTimes.compute(snapshot: state.snapshot(), on: day)
            for (order, idx) in PrayerCalc.prayers.enumerated() {
                let t = times.dates[idx]
                if t > Date() {
                    requests.append(make(id: "adhan-\(dayOffset)-\(order)", date: t,
                                         title: state.t("أذان \(state.prayerName(idx))",
                                                        "\(state.prayerName(idx)) adhan"),
                                         body: state.city,
                                         sound: state.adhanSound
                                            ? "takbir_\(state.voice).caf" : nil,
                                         prayerIndex: idx))
                }
                if idx == 0 && state.fajrAlarmEnabled {
                    let alarm = t.addingTimeInterval(-Double(state.fajrAlarmMinutes) * 60)
                    if alarm > Date() {
                        requests.append(make(id: "fajr-\(dayOffset)", date: alarm,
                                             title: state.t("منبه الفجر", "Fajr alarm"),
                                             body: state.t("باقي \(state.fajrAlarmMinutes) دقائق على الفجر",
                                                           "\(state.fajrAlarmMinutes) min to Fajr"),
                                             sound: "fajr_alarm.caf", prayerIndex: -1))
                    }
                }
            }
        }
        requests.prefix(64).forEach { center.add($0) }
    }

    private func make(id: String, date: Date, title: String, body: String,
                      sound: String?, prayerIndex: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["prayerIndex": prayerIndex]
        if let sound {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(sound))
        }
        content.interruptionLevel = .timeSensitive
        let comps = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    /// فتح الإشعار: يكمل الأذان داخل التطبيق (تكبير أو كامل حسب اختيار المستخدم).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let idx = response.notification.request.content.userInfo["prayerIndex"] as? Int ?? -1
        if idx >= 0, let state, state.adhanSound {
            AdhanPlayer.shared.play(state: state, prayerIndex: idx)
        }
        completionHandler()
    }
    /// التطبيق مفتوح وقت الأذان: يشغّل الأذان بنفسه داخل التطبيق بدل الإشعار.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        let idx = notification.request.content.userInfo["prayerIndex"] as? Int ?? -1
        if idx >= 0, let state {
            // صوت الأذان مقفل: لا أذان داخل التطبيق ولا صوت إشعار.
            if state.adhanSound {
                AdhanPlayer.shared.play(state: state, prayerIndex: idx)
            }
            completionHandler([])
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

// MARK: - تحديث + رسالة منبثقة عن بعد من نفس muezzin-version.json
final class RemoteService {
    static let shared = RemoteService()
    private let jsonURL = URL(string:
        "https://drive.google.com/uc?id=1HgDvXZuhSQmuZaI4-jLjCNd4bjPI77fm&export=download")!
    private var pending: AppState.RemoteMsg?

    /// شريط التحديث يودي آبل ستور؛ الرسالة تظهر مرة واحدة لكل id.
    func check(state: AppState) {
        var req = URLRequest(url: jsonURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self, let data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { return }
            DispatchQueue.main.async {
                let build = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1") ?? 1
                if let iosCode = obj["iosVersionCode"] as? Int, iosCode > build,
                   let store = obj["iosStoreURL"] as? String, let url = URL(string: store) {
                    state.updateBanner = (obj["iosVersion"] as? String ?? "", url)
                }
                if let rm = obj["remoteMessage"] as? [String: Any],
                   let id = rm["id"] as? String, !id.isEmpty {
                    let seen = UserDefaults.standard.stringArray(forKey: "seenRemoteIDs") ?? []
                    if !seen.contains(id) {
                        let title = (state.english ? rm["titleEn"] as? String : nil)
                            ?? rm["title"] as? String ?? ""
                        let text = (state.english ? rm["textEn"] as? String : nil)
                            ?? rm["text"] as? String ?? ""
                        if !text.isEmpty {
                            self.pending = .init(id: id, title: title, text: text)
                            self.presentPendingIfAny(state: state)
                        }
                    }
                }
            }
        }.resume()
    }
    func presentPendingIfAny(state: AppState) {
        guard !state.showWhatsNew, let p = pending else { return }
        pending = nil
        state.remoteMessage = p
    }
    func dismissRemote(state: AppState) {
        if let msg = state.remoteMessage {
            var seen = UserDefaults.standard.stringArray(forKey: "seenRemoteIDs") ?? []
            seen.append(msg.id)
            UserDefaults.standard.set(seen, forKey: "seenRemoteIDs")
        }
        state.remoteMessage = nil
    }
}

// MARK: - الملاحظات: نفس نموذج قوقل، بدون إظهار الوجهة
enum FeedbackService {
    private static let endpoint = URL(string:
        "https://docs.google.com/forms/d/e/1FAIpQLScxca6x39xtqnV7AQFHUkEM-P57B27JGcamtwdV-9LxQ3NGOA/formResponse")!
    static func send(note: String, completion: @escaping (Bool) -> Void) {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        let device = "iPhone iOS \(UIDevice.current.systemVersion) app \(version) (\(build))"
        var comps = URLComponents()
        comps.queryItems = [
            URLQueryItem(name: "entry.1194122097", value: note),
            URLQueryItem(name: "entry.1778719372", value: device),
        ]
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = comps.percentEncodedQuery?.data(using: .utf8)
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async { completion(code == 200 || code == 302) }
        }.resume()
    }
}
