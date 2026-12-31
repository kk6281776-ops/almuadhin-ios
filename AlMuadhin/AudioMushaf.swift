import SwiftUI
import UIKit
import AVFoundation
import MediaPlayer
import Combine

/// قارئ المصحف الصوتي: الذين حددهم عمر فقط، كلهم من
/// MP3Quran الرسمي، حفص عن عاصم، مصحف كامل 114 سورة، وعندهم توقيتات آيات رسمية
/// (has_ayah_timings) حتى تشتغل الآية لحالها وتقف عند نهايتها.
/// تُحقّق من كل واحد فيهم (التوقيتات والبث) قبل إضافته.
struct AudioReciter: Identifiable {
    let code: String      // مثل khalid-jalil/r1 في MP3Quran
    let nameAr: String
    let nameEn: String
    var id: String { code }
    static let all: [AudioReciter] = [
        AudioReciter(code: "khalid-jalil/r1", nameAr: "خالد الجليل", nameEn: "Khaled Al-Jalil"),
        AudioReciter(code: "maher-muaiqly/r1", nameAr: "ماهر المعيقلي", nameEn: "Maher Al-Muaiqly"),
        AudioReciter(code: "saud-shuraim/r1", nameAr: "سعود الشريم", nameEn: "Saud Al-Shuraim"),
        AudioReciter(code: "ali-hudhaifi/r1", nameAr: "علي الحذيفي", nameEn: "Ali Al-Hudhaifi"),
        AudioReciter(code: "ali-jaber/r1", nameAr: "علي جابر", nameEn: "Ali Jaber"),
        AudioReciter(code: "yousef-aidarous/r1", nameAr: "يوسف العيدروس", nameEn: "Yousef Al-Aidarous"),
        // تحقق 2026-12-31 من كتالوج MP3Quran الرسمي v4: كلاهما
        // حفص عن عاصم، مصحف كامل 114 سورة، has_ayah_timings،
        // وملف CDN مطابق ببصمته لملف خادمه الرسمي (سورة 1).
        AudioReciter(code: "yasser-dosari/r1", nameAr: "ياسر الدوسري", nameEn: "Yasser Al-Dosari"),
        AudioReciter(code: "abdullah-mousa/r1", nameAr: "عبدالله الموسى", nameEn: "Abdullah Al-Mousa"),
    ]
    static var selected: AudioReciter {
        let code = UserDefaults.standard.string(forKey: "audioReciterCode")
        return all.first { $0.code == code } ?? all[0]
    }
}

/// المصحف الصوتي كاملًا بصوت القارئ المختار من الإعدادات
/// (الافتراضي خالد الجليل)، بثًّا من MP3Quran الرسمي. لا ملفات
/// داخل التطبيق ولا تحميل؛ تشغيل بالبث فقط، ويكمل في الخلفية
/// (وضع audio في الخلفية مفعّل أصلًا).
@MainActor
final class AudioMushafPlayer: ObservableObject {
    static let shared = AudioMushafPlayer()

    @Published var currentSura = 0          // 1...114، صفر = لا شيء
    @Published var currentAya = 0           // الآية المسموعة الآن
    @Published var isPlaying = false
    @Published var isLoading = false
    @Published var position: Double = 0     // ثوانٍ
    @Published var duration: Double = 0     // ثوانٍ
    @Published var errorText: String?
    /// كود القارئ المختار؛ تغييره يوقف التشغيل الحالي ويُحفظ.
    @Published var reciterCode: String =
        UserDefaults.standard.string(forKey: "audioReciterCode")
        ?? AudioReciter.all[0].code
    var reciter: AudioReciter {
        AudioReciter.all.first { $0.code == reciterCode } ?? AudioReciter.all[0]
    }
    func setReciter(_ r: AudioReciter, english: Bool) {
        guard r.code != reciterCode else { return }
        stop(english: english)
        reciterCode = r.code
        UserDefaults.standard.set(r.code, forKey: "audioReciterCode")
    }

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var boundaryObserver: Any?
    /// وضع الآية الواحدة: الضغط على آية يشغّلها وحدها من
    /// بدايتها إلى نهايتها ثم يقف، ولا يكمل لآيات ثانية.
    private var singleAyaStart: Double?
    private var singleAyaEnd: Double?
    /// وقت الوقوف الفعلي داخل الفجوة بعد نهاية الآية الرسمية،
    /// لا قبلها: فحص موجة الصوت الفعلية للقراء الثمانية
    /// (الفاتحة والنبأ والإخلاص والكوثر، نحو 320 حدًّا بين
    /// آيتين) بيّن أن «نهاية» MP3Quran عند نهاية الصوت العالي
    /// تقريبًا وأن ذيل المدّ والصدى يمتد بعدها داخل الفجوة
    /// قبل بداية التالية، فالوقف قبل النهاية بهامش 0.14–0.36
    /// كما كان يقطع آخر الآية وهو عالٍ بعد (قال عمر: يقف قبل
    /// إكمالها مع جميع القراء). الوقوف الآن بعد النهاية
    /// بنسبة من الفجوة وبسقف ذيل لكل قارئ (انظر play)، فيكمل
    /// الذيل كله ويقف قبل أول التالية، ولو بدأت التالية قبل
    /// توقيتها بقليل غطّاه الخفوت القصير.
    private var singleAyaStop: Double?
    /// مدة خفوت آخر الآية قبل الوقوف: قصيرة (0.08) لأن
    /// الوقوف داخل الفجوة أصلًا، فلا تذيب آخر الآية ولا
    /// تُسمع أول التالية لو سبقت توقيتها.
    private var singleAyaFade: Double = 0.08
    private var playGeneration = 0
    /// خيط خلفي لمراقب الحد ومؤقّت الوقوف: مراقبو الخيط الرئيسي
    /// قد يتأخرون، والوقوف عند آخر الآية لازم يكون فوريًا.
    private let observerQueue = DispatchQueue(label: "almuadhin.audio.stop")
    private var stopWork: DispatchWorkItem?
    private var backgroundObserver: NSObjectProtocol?
    private var lastEnglish = false

    init() {
        // الآية المضغوطة لا تشتغل بالخلفية أبدًا: الخروج من
        // التطبيق يوقفها فورًا. السورة الكاملة من قائمة السور
        // وحدها تكمل في الخلفية كما هي.
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pauseSingleAyaForBackground() }
        }
    }

    private func pauseSingleAyaForBackground() {
        guard singleAyaStop != nil, isPlaying else { return }
        stopWork?.cancel(); stopWork = nil
        player?.pause()
        isPlaying = false
        updateNowPlaying(english: lastEnglish)
    }

    /// حد نهاية تشغيل على مستوى النظام نفسه: المشغّل يقف عند
    /// وقت الوقوف ولو تأخر أي مراقب، فلا يُسمع حرف من التالية.
    private func applyForwardEndTime() {
        if let stop = singleAyaStop {
            // لا يُضبط والموضع بعده أصلًا (إعادة آية منتهية)
            if let player, player.currentTime().seconds < stop {
                player.currentItem?.forwardPlaybackEndTime =
                    CMTime(seconds: stop, preferredTimescale: 600)
            }
        } else {
            player?.currentItem?.forwardPlaybackEndTime = .invalid
        }
    }

    /// مؤقّت احتياطي على خيط خلفي يفحص وقت الوسائط الفعلي،
    /// فلا يقطع الآية لو توقف البث لحظة للتحميل.
    private func scheduleStopTimer(english: Bool) {
        stopWork?.cancel(); stopWork = nil
        guard let player, let stop = singleAyaStop, isPlaying else { return }
        let generation = playGeneration
        let remaining = max(0.01, stop - player.currentTime().seconds)
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if player.currentTime().seconds >= stop - 0.03 {
                player.volume = 0
                player.pause()
                Task { @MainActor in
                    guard generation == self.playGeneration,
                          self.singleAyaStop == stop else { return }
                    self.finishSingleAya(english: english)
                }
            } else {
                Task { @MainActor in
                    guard generation == self.playGeneration else { return }
                    self.scheduleStopTimer(english: english)
                }
            }
        }
        stopWork = work
        observerQueue.asyncAfter(deadline: .now() + remaining, execute: work)
    }
    private var statusCancellable: AnyCancellable?
    private var endObserver: NSObjectProtocol?
    private var remoteReady = false
    /// توقيتات الآيات من MP3Quran v4 لتلاوة القارئ المختار
    /// (has_ayah_timings): [الآية، البداية ms، النهاية ms]،
    /// والآية 0 هي البسملة. بها يبدأ الضغط من الآية نفسها.
    private var timings: [(aya: Int, start: Double, end: Double)] = []

    private struct TimingsResponse: Decodable {
        struct DataBox: Decodable { let ayahs: [[Int]] }
        let data: DataBox
    }

    private func fetchTimings(sura: Int) async -> [(aya: Int, start: Double, end: Double)] {
        guard let url = URL(string: "https://api.mp3quran.net/v4/recitations/\(reciter.code)/surahs/\(sura)/ayah-timings") else { return [] }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let decoded = try JSONDecoder().decode(TimingsResponse.self, from: data)
            return decoded.data.ayahs.compactMap { row in
                guard row.count == 3 else { return nil }
                return (aya: row[0], start: Double(row[1]) / 1000, end: Double(row[2]) / 1000)
            }
        } catch {
            return []
        }
    }

    /// خادم بث القارئ المختار في MP3Quran الرسمي.
    private var serverBase: String {
        "https://cdn.mp3quran.net/audio/\(reciter.code)/"
    }

    /// لا صوت يبدأ وحده أبدًا: التشغيل بضغط المستخدم فقط،
    /// ولا انتقال تلقائي لسورة تالية عند الانتهاء.
    func play(sura: Int, fromAya: Int? = nil, english: Bool) {
        guard (1...114).contains(sura) else { return }
        lastEnglish = english
        if sura == currentSura, player != nil, fromAya == nil {
            toggle(english: english)
            return
        }
        errorText = nil
        isLoading = true
        playGeneration += 1
        let generation = playGeneration
        Task {
            let base = serverBase
            let fetched = await fetchTimings(sura: sura)
            guard generation == playGeneration else { return }
            if fromAya != nil,
               UIApplication.shared.applicationState != .active {
                // خرج من التطبيق قبل بدء الآية: لا تشتغل بالخلفية
                isLoading = false
                return
            }
            guard let url = URL(string: base + String(format: "%03d.mp3", sura)) else {
                isLoading = false
                errorText = english
                    ? "No internet connection. The audio mushaf streams online; check your connection and try again."
                    : "لا يوجد اتصال بالإنترنت. المصحف الصوتي يعمل بالبث، تأكد من الاتصال وحاول مرة ثانية."
                return
            }
            timings = fetched
            var startAt: Double = 0
            if let fromAya {
                guard let hit = fetched.first(where: { $0.aya == fromAya }),
                      hit.end > hit.start else {
                    // بلا توقيت رسمي لا نخمّن ولا نشغّل السورة كاملة
                    isLoading = false
                    errorText = english
                        ? "Could not load this ayah's timing. Check your internet connection and try again."
                        : "تعذّر جلب توقيت هذه الآية. تأكد من اتصال الإنترنت وحاول مرة ثانية."
                    return
                }
                startAt = hit.start
                singleAyaStart = hit.start
                // آية مقسومة على صفين متتاليين في التوقيتات
                // (إعادة/استئناف نفس الآية): نهايتها نهاية آخر
                // صف متتالٍ لها، فلا تُقطع في نصفها. صف مكرر
                // غير متتالٍ داخل آية تالية لا يمدّها أبدًا.
                var end = hit.end
                var nextStart: Double? = nil
                if let firstIdx = fetched.firstIndex(where: { $0.aya == fromAya }) {
                    var idx = firstIdx
                    while idx + 1 < fetched.count,
                          fetched[idx + 1].aya == fromAya {
                        idx += 1
                        end = max(end, fetched[idx].end)
                    }
                    if idx + 1 < fetched.count {
                        nextStart = fetched[idx + 1].start
                    }
                }
                singleAyaEnd = end
                // الوقوف داخل الفجوة بعد النهاية الرسمية لا
                // قبلها (قياس الموجة للثمانية، نحو 320 حدًّا):
                // الصوت العالي ينتهي عند النهاية تقريبًا وذيله
                // يمتد داخل الفجوة، وبداية التالية عند توقيتها
                // تقريبًا وقد تسبقه بقليل عند بعضهم. النسبة من
                // الفجوة توازن إكمال الذيل وعدم سماع التالية:
                // فجوة صفرية (آيات متقاربة) وقوف قبل النهاية
                // بـ0.025 فقط، وفجوة 0.3 وقوف بعدها بنحو 0.15،
                // وفجوة واسعة بسقف ذيل لكل قارئ فلا يطول صمت
                // بعد الآية. الحذيفي نهايته تشمل وقفة أصلًا
                // (صوته ينتهي قبلها بنحو 0.5) فسقفه صغير،
                // وعلي جابر مثله غالبًا، ويوسف وعبدالله صوتهما
                // يمتد بعد النهاية أكثر فنسبتهما أكبر. محاكاة
                // القياس: قطع الصوت العالي فوق 0.05 هبط من
                // 52–87٪ عند أغلب القراء إلى 0–15٪ (بقيت
                // حدود شاذة توقيتها الرسمي نفسه غير دقيق)،
                // وسماع أول التالية فوق 0.03 عند 0–4٪ فقط.
                // آخر آية بلا تالية: ذيل كامل بعد نهايتها.
                let tailCap: Double
                let gapShare: Double
                switch reciter.code {
                case "ali-hudhaifi/r1": tailCap = 0.10; gapShare = 0.55
                case "ali-jaber/r1": tailCap = 0.32; gapShare = 0.55
                case "yousef-aidarous/r1": tailCap = 0.48; gapShare = 0.65
                case "abdullah-mousa/r1": tailCap = 0.42; gapShare = 0.68
                default: tailCap = 0.42; gapShare = 0.55
                }
                singleAyaFade = 0.08
                if let nextStart {
                    let gap = nextStart - end
                    var stop = end + min(tailCap,
                                         max(-0.025, gap * gapShare - 0.02))
                    // توقيتات متداخلة (بداية التالية قبل نهاية
                    // الآية): لا يتجاوز الوقوف بداية التالية.
                    stop = min(stop, nextStart - 0.03)
                    singleAyaStop = max(hit.start + 0.1, stop)
                } else {
                    singleAyaStop = end + tailCap
                }
            } else {
                // من قائمة المصحف الصوتي: السورة كاملة
                singleAyaStart = nil
                singleAyaEnd = nil
                singleAyaStop = nil
            }
            if sura == currentSura, let player {
                // نفس السورة: اقفز لوقت الآية وشغّل
                isLoading = false
                currentAya = fromAya ?? currentAya
                await player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600),
                                  toleranceBefore: .zero, toleranceAfter: .zero)
                guard generation == playGeneration else { return }
                installBoundaryObserver(english: english)
                applyForwardEndTime()
                player.volume = 1
                player.play()
                isPlaying = true
                scheduleStopTimer(english: english)
                updateNowPlaying(english: english)
                return
            }
            start(url: url, sura: sura, english: english, startAt: startAt, generation: generation)
            currentAya = fromAya ?? 0
        }
    }

    private func start(url: URL, sura: Int, english: Bool, startAt: Double = 0, generation: Int) {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            // يكمل التشغيل حتى لو فشل تفعيل الجلسة
        }
        stopObservers()
        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)
        player = newPlayer
        currentSura = sura
        position = 0
        duration = 0
        isLoading = true

        statusCancellable = item.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                guard let self else { return }
                if status == .readyToPlay {
                    self.isLoading = false
                    self.applyForwardEndTime()
                    let d = item.duration.seconds
                    if d.isFinite, d > 0 { self.duration = d }
                    self.updateNowPlaying(english: english)
                } else if status == .failed {
                    self.isLoading = false
                    self.isPlaying = false
                    self.errorText = english
                        ? "Could not play this surah. Check your internet connection and try again."
                        : "تعذّر تشغيل هذه السورة. تأكد من اتصال الإنترنت وحاول مرة ثانية."
                }
            }
        timeObserver = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.01, preferredTimescale: 600),
            queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let now = time.seconds.isFinite ? time.seconds : 0
                if abs(now - self.position) > 0.09 {
                    self.position = now
                }
                if let d = self.player?.currentItem?.duration.seconds,
                   d.isFinite, d > 0, abs(d - self.duration) > 0.5 {
                    self.duration = d
                }
                if let stop = self.singleAyaStop, self.isPlaying {
                    // خفوت قصير (0.08) قبل الوقوف داخل الفجوة:
                    // منحنى أسرع من الخطي فيحجب أول التالية لو
                    // سبقت توقيتها، ولا يذيب آخر الآية العالي
                    // لأن أغلبه داخل الفجوة بعد النهاية أصلًا.
                    let remaining = stop - now
                    let fade = max(0.05, self.singleAyaFade)
                    self.player?.volume = remaining < fade
                        ? max(0, Float(pow(remaining / fade, 1.5))) : 1
                    // حد النهاية على مستوى النظام قد يُصفَّر عند
                    // تحميل العنصر/القفز؛ أعده ما دام مختلفًا.
                    if let item = self.player?.currentItem,
                       !item.forwardPlaybackEndTime.seconds.isFinite
                        || abs(item.forwardPlaybackEndTime.seconds - stop) > 0.01,
                       now < stop {
                        item.forwardPlaybackEndTime =
                            CMTime(seconds: stop, preferredTimescale: 600)
                    }
                    if now >= stop {
                        self.finishSingleAya(english: english)
                        return
                    }
                }
                if self.singleAyaEnd == nil,
                   let hit = self.timings.last(where: {
                    $0.aya >= 1 && now >= $0.start && now < $0.end
                   }), hit.aya != self.currentAya {
                    self.currentAya = hit.aya
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.singleAyaEnd != nil {
                    // وصل حد نهاية الآية الواحدة: وقوف عندها فقط
                    self.finishSingleAya(english: english)
                    return
                }
                // ينتهي ولا يبدأ شيء وحده؛ التالي بضغط المستخدم
                self.isPlaying = false
                self.position = 0
                self.currentAya = 0
                self.singleAyaStart = nil
                self.singleAyaEnd = nil
                self.singleAyaStop = nil
                self.updateNowPlaying(english: english)
            }
        }
        setupRemoteCommands(english: english)
        installBoundaryObserver(english: english)
        applyForwardEndTime()
        if startAt > 0 {
            // لا يبدأ الصوت إلا بعد اكتمال القفز لبداية الآية،
            // فلا يُسمع شيء من قبلها
            position = startAt
            isPlaying = true
            newPlayer.seek(to: CMTime(seconds: startAt, preferredTimescale: 600),
                           toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                Task { @MainActor in
                    guard let self, generation == self.playGeneration,
                          self.player === newPlayer else { return }
                    if self.singleAyaStop != nil,
                       UIApplication.shared.applicationState != .active {
                        self.isPlaying = false
                        return
                    }
                    newPlayer.volume = 1
                    newPlayer.play()
                    self.isPlaying = true
                    self.scheduleStopTimer(english: english)
                    self.updateNowPlaying(english: english)
                }
            }
        } else {
            newPlayer.play()
            isPlaying = true
            scheduleStopTimer(english: english)
        }
        updateNowPlaying(english: english)
    }

    func toggle(english: Bool) {
        guard let player else { return }
        lastEnglish = english
        if isPlaying {
            stopWork?.cancel(); stopWork = nil
            player.pause()
            isPlaying = false
        } else {
            try? AVAudioSession.sharedInstance().setActive(true)
            if let start = singleAyaStart, let end = singleAyaEnd,
               position >= end - 0.05 {
                // انتهت الآية ووقفت: التشغيل يعيدها من أولها
                // ولا يكمل للآية التالية، ولا يبدأ قبل اكتمال القفز
                position = start
                let generation = playGeneration
                player.seek(to: CMTime(seconds: start, preferredTimescale: 600),
                            toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, generation == self.playGeneration,
                              self.player === player else { return }
                        if self.singleAyaStop != nil,
                           UIApplication.shared.applicationState != .active {
                            self.isPlaying = false
                            return
                        }
                        self.applyForwardEndTime()
                        player.volume = 1
                        player.play()
                        self.isPlaying = true
                        self.scheduleStopTimer(english: english)
                        self.updateNowPlaying(english: english)
                    }
                }
                isPlaying = true
            } else {
                applyForwardEndTime()
                player.volume = 1
                player.play()
                isPlaying = true
                scheduleStopTimer(english: english)
            }
        }
        updateNowPlaying(english: english)
    }

    func stop(english: Bool) {
        playGeneration += 1
        stopWork?.cancel(); stopWork = nil
        player?.pause()
        player = nil
        stopObservers()
        isPlaying = false
        isLoading = false
        currentSura = 0
        currentAya = 0
        singleAyaStart = nil
        singleAyaEnd = nil
        singleAyaStop = nil
        timings = []
        position = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func next(english: Bool) {
        guard currentSura >= 1, currentSura < 114 else { return }
        play(sura: currentSura + 1, english: english)
    }

    func previous(english: Bool) {
        guard currentSura > 1 else { return }
        play(sura: currentSura - 1, english: english)
    }

    func seek(to seconds: Double) {
        guard let player, duration > 0 else { return }
        var target = min(max(0, seconds), duration)
        if let start = singleAyaStart, let stop = singleAyaStop {
            target = min(max(start, target), stop)
        }
        player.volume = 1
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: { _ in })
        position = target
        applyForwardEndTime()
        if isPlaying { scheduleStopTimer(english: lastEnglish) }
    }

    /// وقوف دقيق عند وقت الوقوف (داخل الفجوة بعد نهاية
    /// الآية، قبل بداية التالية)، فتكمل الآية ولا يُسمع شيء
    /// من التالية. التنفيذ مباشرة على
    /// الخيط الرئيسي بدون قفزة Task حتى لا يتأخر الوقوف.
    private func installBoundaryObserver(english: Bool) {
        if let boundaryObserver, let player {
            player.removeTimeObserver(boundaryObserver)
        }
        boundaryObserver = nil
        guard let player, let stop = singleAyaStop else { return }
        let generation = playGeneration
        boundaryObserver = player.addBoundaryTimeObserver(
            forTimes: [NSValue(time: CMTime(seconds: stop, preferredTimescale: 600))],
            queue: observerQueue) { [weak self, weak player] in
            // الإيقاف نفسه فورًا على هذا الخيط، وحالة الواجهة بعده
            guard let player else { return }
            player.volume = 0
            player.pause()
            Task { @MainActor in
                guard let self, generation == self.playGeneration,
                      self.singleAyaStop == stop else { return }
                self.finishSingleAya(english: english)
            }
        }
    }

    private func finishSingleAya(english: Bool) {
        guard let end = singleAyaEnd else { return }
        stopWork?.cancel(); stopWork = nil
        player?.volume = 0
        player?.pause()
        isPlaying = false
        isLoading = false
        position = end
        // الإبراز يزول لأن isPlaying صارت false، والآية تبقى
        // معروضة في الشريط لإعادتها بضغط التشغيل
        updateNowPlaying(english: english)
    }

    private func stopObservers() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        if let boundaryObserver, let player {
            player.removeTimeObserver(boundaryObserver)
        }
        boundaryObserver = nil
        statusCancellable?.cancel()
        statusCancellable = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        endObserver = nil
    }

    private func suraTitle(_ n: Int, english: Bool) -> String {
        guard QuranData.suras.indices.contains(n - 1) else { return "\(n)" }
        let name = english ? suraNamesEN[n - 1] : QuranData.suras[n - 1].name
        return english ? "Surah \(name)" : "سورة \(name)"
    }

    private func updateNowPlaying(english: Bool) {
        guard currentSura >= 1 else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: suraTitle(currentSura, english: english),
            MPMediaItemPropertyArtist: english ? reciter.nameEn : reciter.nameAr,
            MPMediaItemPropertyAlbumTitle: english ? "Audio Mushaf" : "المصحف الصوتي",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
    }

    private func setupRemoteCommands(english: Bool) {
        guard !remoteReady else { return }
        remoteReady = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isPlaying else { return }
                self.toggle(english: english)
            }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.toggle(english: english)
            }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.toggle(english: english) }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                // آية واحدة مضغوطة: لا انتقال من شاشة القفل
                guard let self, self.singleAyaStop == nil else { return }
                self.next(english: english)
            }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let self, self.singleAyaStop == nil else { return }
                self.previous(english: english)
            }
            return .success
        }
    }
}

/// شاشة المصحف الصوتي: 114 سورة بالبحث ومشغّل ثابت أسفلها.
/// الآيباد كما هو تمامًا. الجوال: بطاقات سور صغيرة متناسقة
/// بشبكة (عمودان بالطول والعرض) تظهر سورًا أكثر، والقراء
/// الثمانية ٤×٢ بالطول، وبالعرض لوحة جانبية فيها العنوان
/// والقراء والبحث والمشغّل وقائمة السور بجانبها بكامل
/// ارتفاعها. شريط التشغيل مدمج بـ safeAreaInset فلا يغطي
/// القائمة ولا يقصّ آخرها، وكل النصوص كاملة.
struct AudioMushafView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var audio = AudioMushafPlayer.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0

    private var filtered: [Sura] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return QuranData.suras }
        return QuranData.suras.filter {
            $0.name.contains(q) || String($0.n) == q
                || suraNamesEN[$0.n - 1].lowercased().contains(q.lowercased())
        }
    }

    private func name(_ s: Sura) -> String {
        state.english ? suraNamesEN[s.n - 1] : s.name
    }

    private func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        if total >= 3600 {
            return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
        }
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    var body: some View {
        GeometryReader { geo in
            if isPadDevice {
                padBody(geo)
            } else if geo.size.width > geo.size.height {
                phoneLandscape(geo.size)
            } else {
                phonePortrait(geo.size)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .onAppear { QuranData.loadIfNeeded() }
    }

    // MARK: - الجوال بالطول

    private func phonePortrait(_ size: CGSize) -> some View {
        VStack(spacing: 0) {
            SectionHeader(title: state.t("المصحف الصوتي – \(audio.reciter.nameAr)",
                                         "Audio Mushaf – \(audio.reciter.nameEn)"))
            phoneSubtitle
            phoneReciters(columns: 4, height: 46)
            phoneSearch
            phoneError
            ScrollView {
                phoneSuraGrid(columns: 2)
            }
            .safeAreaInset(edge: .bottom) { phonePlayerInset }
        }
    }

    // MARK: - الجوال بالعرض: لوحة جانبية + قائمة بكامل الارتفاع

    private func phoneLandscape(_ size: CGSize) -> some View {
        let panelW = min(320, max(260, size.width * 0.42))
        let gridW = size.width - panelW
        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button { dismiss() } label: {
                        Text(state.t("→ رجوع", "Back"))
                            .font(.system(size: fs(14))).foregroundColor(Theme.text)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(Theme.soft)
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(Theme.stroke, lineWidth: 1))
                            .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                    Text(state.t("المصحف الصوتي – \(audio.reciter.nameAr)",
                                 "Audio Mushaf – \(audio.reciter.nameEn)"))
                        .font(.system(size: fs(17), weight: .bold))
                        .foregroundColor(Theme.gold)
                        .lineLimit(2).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                phoneSubtitle
                ScrollView {
                    VStack(spacing: 0) {
                        phoneReciters(columns: 2, height: 38)
                        phoneSearch
                        phoneError
                    }
                }
                if audio.currentSura >= 1 {
                    phonePlayerBar
                }
                // مساحة الشريط السفلي العائم حتى لا يغطي المشغّل
                Color.clear.frame(height: 100)
            }
            .frame(width: panelW)
            .background(Theme.bar)
            Rectangle().fill(Theme.stroke).frame(width: 1)
            ScrollView {
                phoneSuraGrid(columns: gridW >= 560 ? 3 : 2)
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 100)
            }
        }
    }

    private var phoneSubtitle: some View {
        Text(state.t("المصحف كاملًا بالبث من MP3Quran • يحتاج إنترنت • يكمل في الخلفية",
                     "Full mushaf streamed from MP3Quran • needs internet • plays in background"))
            .font(.system(size: fs(12))).foregroundColor(Theme.muted)
            .multilineTextAlignment(.center)
            .lineLimit(2).minimumScaleFactor(0.8)
            .padding(.horizontal, 12).padding(.vertical, 5)
    }

    /// القراء الثمانية كلهم ببطاقات متساوية الحجم تمامًا؛
    /// الاختيار نفسه المحفوظ في الإعدادات والمصحف، وتغييره
    /// يوقف التشغيل الحالي.
    private func phoneReciters(columns: Int, height: CGFloat) -> some View {
        let h = height * min(max(appFontScale, 1), 1.3)
        return LazyVGrid(columns: Array(
            repeating: GridItem(.flexible(), spacing: 8),
            count: columns), spacing: 8) {
            ForEach(AudioReciter.all) { r in
                let selected = audio.reciterCode == r.code
                Button {
                    audio.setReciter(r, english: state.english)
                } label: {
                    Text(state.t(r.nameAr, r.nameEn))
                        .font(.system(size: fs(13), weight: .bold))
                        .foregroundColor(selected ? Theme.inkOnGold : Theme.text)
                        .multilineTextAlignment(.center)
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                        .frame(height: h)
                        .padding(.horizontal, 4)
                        .background(selected ? Theme.gold : Theme.card2)
                        .overlay(RoundedRectangle(cornerRadius: 12)
                            .stroke(selected ? Theme.gold : Theme.stroke,
                                    lineWidth: 1))
                        .cornerRadius(12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
    }

    private var phoneSearch: some View {
        TextField(state.t("ابحث باسم السورة أو رقمها…",
                          "Search surah name or number…"), text: $query)
            .font(.system(size: fs(15))).foregroundColor(Theme.text)
            .submitLabel(.search)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Theme.card2)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke, lineWidth: 1))
            .cornerRadius(12)
            .padding(.horizontal, 12).padding(.bottom, 6)
    }

    @ViewBuilder
    private var phoneError: some View {
        if let error = audio.errorText {
            Text(error)
                .font(.system(size: fs(13))).foregroundColor(Theme.gold)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14).padding(.vertical, 5)
        }
    }

    /// شبكة بطاقات سور صغيرة متساوية: رقم وعدد آيات وتشغيل
    /// في سطر، واسم السورة كاملًا تحته.
    private func phoneSuraGrid(columns: Int) -> some View {
        VStack(spacing: 0) {
            if QuranData.suras.isEmpty {
                Text(state.t("جارٍ التحميل…", "Loading…"))
                    .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    .padding(24)
            } else if filtered.isEmpty {
                Text(state.t("لا توجد سورة بهذا الاسم أو الرقم",
                             "No surah with this name or number"))
                    .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    .padding(24)
            } else {
                LazyVGrid(columns: Array(
                    repeating: GridItem(.flexible(), spacing: 8),
                    count: columns), spacing: 8) {
                    ForEach(filtered) { sura in
                        Button {
                            audio.play(sura: sura.n, english: state.english)
                        } label: { phoneCard(sura) }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 4)
            }
        }
    }

    private func phoneCard(_ sura: Sura) -> some View {
        let active = audio.currentSura == sura.n
        let h = 64 * min(max(appFontScale, 1), 1.3)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(arabicNum(sura.n))
                    .font(.system(size: fs(13), weight: .bold))
                    .foregroundColor(Theme.inkOnGold)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 34)
                    .padding(.horizontal, 5).padding(.vertical, 3)
                    .background(Theme.gold)
                    .cornerRadius(9)
                Text(state.t("\(arabicNum(sura.ayas)) آية", "\(arabicNum(sura.ayas)) ayahs"))
                    .font(.system(size: fs(11.5))).foregroundColor(Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if active && audio.isLoading {
                    ProgressView().tint(Theme.gold)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: active && audio.isPlaying
                          ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Theme.gold)
                }
            }
            Text(state.t("سورة \(name(sura))", "Surah \(name(sura))"))
                .font(.system(size: fs(16), weight: .bold))
                .foregroundColor(active ? Theme.gold : Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9).padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .frame(height: h, alignment: .leading)
        .background(active ? Theme.soft : Theme.card2)
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(active ? Theme.gold : Theme.stroke, lineWidth: 1))
        .cornerRadius(14)
        .contentShape(Rectangle())
    }

    /// أسفل القائمة بالطول: المشغّل المدمج فوق الشريط السفلي
    /// العائم، والقائمة تنزاح له بـ safeAreaInset فلا يغطيها
    /// ولا يقصّ آخر سورة فيها.
    private var phonePlayerInset: some View {
        VStack(spacing: 0) {
            if audio.currentSura >= 1 {
                phonePlayerBar
            }
            Color.clear.frame(height: 100)
        }
    }

    /// شريط تشغيل مدمج للجوال: أزرار وعنوان وقارئ في سطر،
    /// وشريط تقدم وأوقات في سطر، بلا حشوة سفلية ضخمة.
    private var phonePlayerBar: some View {
        let title: String = {
            guard QuranData.suras.indices.contains(audio.currentSura - 1) else { return "" }
            let s = QuranData.suras[audio.currentSura - 1]
            return state.t("سورة \(name(s))", "Surah \(name(s))")
        }()
        return VStack(spacing: 4) {
            HStack(spacing: 8) {
                Button { audio.previous(english: state.english) } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 20)).foregroundColor(Theme.text)
                }
                .disabled(audio.currentSura <= 1)
                .accessibilityLabel(state.t("السابق", "Previous"))
                Button { audio.toggle(english: state.english) } label: {
                    if audio.isLoading {
                        ProgressView().tint(Theme.gold).frame(width: 40, height: 40)
                    } else {
                        Image(systemName: audio.isPlaying
                              ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 40)).foregroundColor(Theme.gold)
                    }
                }
                .accessibilityLabel(audio.isPlaying
                    ? state.t("إيقاف مؤقت", "Pause") : state.t("تشغيل", "Play"))
                Button { audio.next(english: state.english) } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 20)).foregroundColor(Theme.text)
                }
                .disabled(audio.currentSura >= 114)
                .accessibilityLabel(state.t("التالي", "Next"))
                VStack(alignment: .leading, spacing: 0) {
                    Text("🎧 \(title)")
                        .font(.system(size: fs(14.5), weight: .bold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(state.t(audio.reciter.nameAr, audio.reciter.nameEn))
                        .font(.system(size: fs(11.5))).foregroundColor(Theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 2)
                Button {
                    audio.stop(english: state.english)
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 24)).foregroundColor(Theme.gold)
                }
                .accessibilityLabel(state.t("إيقاف", "Stop"))
            }
            HStack(spacing: 6) {
                Text(clock(scrubbing ? scrubValue : audio.position))
                    .font(.system(size: fs(11)).monospacedDigit())
                    .foregroundColor(Theme.muted)
                Slider(value: Binding(
                    get: { scrubbing ? scrubValue : audio.position },
                    set: { scrubValue = $0 }),
                       in: 0...max(1, audio.duration)) { editing in
                    scrubbing = editing
                    if !editing { audio.seek(to: scrubValue) }
                }
                .tint(Theme.gold)
                .disabled(audio.duration <= 0)
                Text(clock(audio.duration))
                    .font(.system(size: fs(11)).monospacedDigit())
                    .foregroundColor(Theme.muted)
            }
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 8)
        .background(Theme.bar.opacity(0.97))
        .overlay(Rectangle().frame(height: 1).foregroundColor(Theme.stroke),
                 alignment: .top)
    }

    // MARK: - الآيباد (كما هو بدون تغيير)

    private func padBody(_ geo: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            SectionHeader(title: state.t("المصحف الصوتي – \(audio.reciter.nameAr)",
                                         "Audio Mushaf – \(audio.reciter.nameEn)"))
            Text(state.t("المصحف كاملًا بالبث من MP3Quran • يحتاج إنترنت • يكمل في الخلفية",
                         "Full mushaf streamed from MP3Quran • needs internet • plays in background"))
                .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 8)
            // اختيار القارئ أولًا (القراء الثمانية كلهم)،
            // ثم السورة؛ الاختيار نفسه المحفوظ في الإعدادات
            // والمصحف، وتغييره يوقف التشغيل الحالي.
            LazyVGrid(columns: Array(
                repeating: GridItem(.flexible(), spacing: 8),
                count: geo.size.width >= 760 ? 4 : 2), spacing: 8) {
                ForEach(AudioReciter.all) { r in
                    let selected = audio.reciterCode == r.code
                    Button {
                        audio.setReciter(r, english: state.english)
                    } label: {
                        Text(state.t(r.nameAr, r.nameEn))
                            .font(.system(size: fs(15), weight: .bold))
                            .foregroundColor(selected ? Theme.inkOnGold : Theme.text)
                            .multilineTextAlignment(.center)
                            .lineLimit(2, reservesSpace: true)
                            .minimumScaleFactor(0.65)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8).padding(.horizontal, 6)
                            .background(selected ? Theme.gold : Theme.card2)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(selected ? Theme.gold : Theme.stroke,
                                        lineWidth: 1))
                            .cornerRadius(14)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 8)
            TextField(state.t("ابحث باسم السورة أو رقمها…",
                              "Search surah name or number…"), text: $query)
                .font(.system(size: fs(16))).foregroundColor(Theme.text)
                .submitLabel(.search)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Theme.card2)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
                .cornerRadius(14)
                .padding(.horizontal, 14).padding(.bottom, 6)
            if let error = audio.errorText {
                Text(error)
                    .font(.system(size: fs(14))).foregroundColor(Theme.gold)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 6)
            }
            ScrollView {
                VStack(spacing: 0) {
                    if QuranData.suras.isEmpty {
                        Text(state.t("جارٍ التحميل…", "Loading…"))
                            .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                            .padding(24)
                    } else if filtered.isEmpty {
                        Text(state.t("لا توجد سورة بهذا الاسم أو الرقم",
                                     "No surah with this name or number"))
                            .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                            .padding(24)
                    } else {
                        if isPadDevice {
                            // الشاشات الكبيرة: السور أعمدة متساوية
                            // تملأ العرض (ثلاثة بالعرض، اثنان بالطول).
                            LazyVGrid(columns: Array(
                                repeating: GridItem(.flexible(), spacing: 0),
                                count: geo.size.width >= 1050 ? 3
                                    : geo.size.width >= 640 ? 2 : 1),
                                      spacing: 0) {
                                ForEach(filtered) { sura in
                                    Button {
                                        audio.play(sura: sura.n, english: state.english)
                                    } label: { row(sura) }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            ForEach(filtered) { sura in
                                Button {
                                    audio.play(sura: sura.n, english: state.english)
                                } label: { row(sura) }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.bottom, audio.currentSura >= 1 ? 190 : 110)
            }
        }
        .overlay(alignment: .bottom) {
            if audio.currentSura >= 1 { playerBar }
        }
    }

    private func row(_ sura: Sura) -> some View {
        let active = audio.currentSura == sura.n
        return HStack(spacing: 12) {
            Text(arabicNum(sura.n))
                .font(.system(size: fs(16), weight: .bold))
                .foregroundColor(Theme.inkOnGold)
                .frame(minWidth: 48)
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(Theme.gold)
                .cornerRadius(12)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.t("سورة \(name(sura))", "Surah \(name(sura))"))
                    .font(.system(size: fs(19), weight: .bold))
                    .foregroundColor(active ? Theme.gold : Theme.text)
                    .lineLimit(isPadDevice ? 2 : nil)
                    .minimumScaleFactor(isPadDevice ? 0.65 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                Text(state.t("\(arabicNum(sura.ayas)) آية", "\(arabicNum(sura.ayas)) ayahs"))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                    .lineLimit(isPadDevice ? 1 : nil)
                    .minimumScaleFactor(isPadDevice ? 0.65 : 1)
            }
            Spacer()
            if active && audio.isLoading {
                ProgressView().tint(Theme.gold)
            } else {
                Image(systemName: active && audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(Theme.gold)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(maxWidth: .infinity,
               minHeight: isPadDevice ? 88 * max(1, min(appFontScale, 1.3)) : nil,
               maxHeight: isPadDevice ? 88 * max(1, min(appFontScale, 1.3)) : nil,
               alignment: .leading)
        .background(active ? Theme.soft : Theme.card2)
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(active ? Theme.gold : Theme.stroke, lineWidth: 1))
        .cornerRadius(16)
        .padding(.horizontal, 14).padding(.vertical, 4)
    }

    private var playerBar: some View {
        let title: String = {
            guard QuranData.suras.indices.contains(audio.currentSura - 1) else { return "" }
            let s = QuranData.suras[audio.currentSura - 1]
            return state.t("سورة \(name(s))", "Surah \(name(s))")
        }()
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Text("🎧 \(title) • \(state.t(audio.reciter.nameAr, audio.reciter.nameEn))")
                    .font(.system(size: fs(16), weight: .bold))
                    .foregroundColor(Theme.text)
                    .lineLimit(2).minimumScaleFactor(0.65)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button {
                    audio.stop(english: state.english)
                } label: {
                    Image(systemName: "stop.circle.fill")
                        .font(.system(size: 28)).foregroundColor(Theme.gold)
                }
                .accessibilityLabel(state.t("إيقاف", "Stop"))
            }
            HStack(spacing: 8) {
                Text(clock(scrubbing ? scrubValue : audio.position))
                    .font(.system(size: fs(12)).monospacedDigit())
                    .foregroundColor(Theme.muted)
                Slider(value: Binding(
                    get: { scrubbing ? scrubValue : audio.position },
                    set: { scrubValue = $0 }),
                       in: 0...max(1, audio.duration)) { editing in
                    scrubbing = editing
                    if !editing { audio.seek(to: scrubValue) }
                }
                .tint(Theme.gold)
                .disabled(audio.duration <= 0)
                Text(clock(audio.duration))
                    .font(.system(size: fs(12)).monospacedDigit())
                    .foregroundColor(Theme.muted)
            }
            HStack(spacing: 28) {
                Button { audio.previous(english: state.english) } label: {
                    Image(systemName: "backward.end.fill")
                        .font(.system(size: 26)).foregroundColor(Theme.text)
                }
                .disabled(audio.currentSura <= 1)
                .accessibilityLabel(state.t("السابق", "Previous"))
                Button { audio.toggle(english: state.english) } label: {
                    if audio.isLoading {
                        ProgressView().tint(Theme.gold).frame(width: 54, height: 54)
                    } else {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 54)).foregroundColor(Theme.gold)
                    }
                }
                .accessibilityLabel(audio.isPlaying
                    ? state.t("إيقاف مؤقت", "Pause") : state.t("تشغيل", "Play"))
                Button { audio.next(english: state.english) } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 26)).foregroundColor(Theme.text)
                }
                .disabled(audio.currentSura >= 114)
                .accessibilityLabel(state.t("التالي", "Next"))
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 96)
        .background(Theme.bar.opacity(0.97))
        .overlay(Rectangle().frame(height: 1).foregroundColor(Theme.stroke),
                 alignment: .top)
    }
}
