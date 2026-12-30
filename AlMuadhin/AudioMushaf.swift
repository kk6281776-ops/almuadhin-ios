import SwiftUI
import AVFoundation
import MediaPlayer
import Combine

/// قارئ المصحف الصوتي: الستة الذين حددهم عمر فقط، كلهم من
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
    /// وقت الوقوف الفعلي قبل نهاية الآية بهامش أمان: توقيتات
    /// MP3Quran تجعل نهاية الآية = بداية التالية عند أغلب القراء
    /// (فحص الفاتحة للستة: خالد/ماهر/سعود/يوسف فجوات صفرية،
    /// الحذيفي فجوات واسعة، علي جابر مختلط)، فأي تأخر في تنفيذ
    /// الوقوف يُسمع أول الآية التالية. الهامش يكبر كلما ضاقت
    /// الفجوة، والصوت يخفت في آخره فلا يُقطع آخر الآية فجأة.
    private var singleAyaStop: Double?
    private var playGeneration = 0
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
                singleAyaEnd = hit.end
                let nextStart = fetched
                    .filter { $0.aya > fromAya }
                    .map(\.start).min()
                let boundary = min(hit.end, nextStart ?? hit.end)
                let gap = (nextStart ?? hit.end) - hit.end
                let margin = gap >= 0.4 ? 0.05 : (gap >= 0.15 ? 0.18 : 0.32)
                singleAyaStop = max(hit.start + 0.1, boundary - margin)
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
                player.volume = 1
                player.play()
                isPlaying = true
                updateNowPlaying(english: english)
                return
            }
            start(url: url, sura: sura, english: english, startAt: startAt)
            currentAya = fromAya ?? 0
        }
    }

    private func start(url: URL, sura: Int, english: Bool, startAt: Double = 0) {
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
            forInterval: CMTime(seconds: 0.02, preferredTimescale: 600),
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
                    // خفوت قصير قبل الوقوف حتى لا يتسرب أول
                    // الآية التالية مع تأخر تنفيذ الإيقاف
                    let remaining = stop - now
                    self.player?.volume = remaining < 0.18
                        ? max(0, Float(remaining / 0.18)) : 1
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
        if startAt > 0 {
            newPlayer.seek(to: CMTime(seconds: startAt, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: { _ in })
            position = startAt
        }
        newPlayer.play()
        isPlaying = true
        updateNowPlaying(english: english)
    }

    func toggle(english: Bool) {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            try? AVAudioSession.sharedInstance().setActive(true)
            if let start = singleAyaStart, let end = singleAyaEnd,
               position >= end - 0.05 {
                // انتهت الآية ووقفت: التشغيل يعيدها من أولها
                // ولا يكمل للآية التالية
                player.seek(to: CMTime(seconds: start, preferredTimescale: 600),
                            toleranceBefore: .zero, toleranceAfter: .zero,
                            completionHandler: { _ in })
                position = start
            }
            player.volume = 1
            player.play()
            isPlaying = true
        }
        updateNowPlaying(english: english)
    }

    func stop(english: Bool) {
        playGeneration += 1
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
    }

    /// وقوف دقيق عند وقت الوقوف (قبل نهاية الآية بهامش أمان)،
    /// فلا يُسمع شيء من الآية التالية. التنفيذ مباشرة على
    /// الخيط الرئيسي بدون قفزة Task حتى لا يتأخر الوقوف.
    private func installBoundaryObserver(english: Bool) {
        if let boundaryObserver, let player {
            player.removeTimeObserver(boundaryObserver)
        }
        boundaryObserver = nil
        guard let player, let stop = singleAyaStop else { return }
        boundaryObserver = player.addBoundaryTimeObserver(
            forTimes: [NSValue(time: CMTime(seconds: stop, preferredTimescale: 600))],
            queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.isPlaying,
                      self.singleAyaStop == stop else { return }
                self.finishSingleAya(english: english)
            }
        }
    }

    private func finishSingleAya(english: Bool) {
        guard let end = singleAyaEnd else { return }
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
            Task { @MainActor in self?.next(english: english) }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous(english: english) }
            return .success
        }
    }
}

/// شاشة المصحف الصوتي: 114 سورة بالبحث ومشغّل ثابت أسفلها.
struct AudioMushafView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject private var audio = AudioMushafPlayer.shared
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
        VStack(spacing: 0) {
            SectionHeader(title: state.t("المصحف الصوتي – \(audio.reciter.nameAr)",
                                         "Audio Mushaf – \(audio.reciter.nameEn)"))
            Text(state.t("المصحف كاملًا بالبث من MP3Quran • يحتاج إنترنت • يكمل في الخلفية",
                         "Full mushaf streamed from MP3Quran • needs internet • plays in background"))
                .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 8)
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
                        ForEach(filtered) { sura in
                            Button {
                                audio.play(sura: sura.n, english: state.english)
                            } label: { row(sura) }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.bottom, audio.currentSura >= 1 ? 190 : 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .overlay(alignment: .bottom) {
            if audio.currentSura >= 1 { playerBar }
        }
        .onAppear { QuranData.loadIfNeeded() }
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
                Text(state.t("\(arabicNum(sura.ayas)) آية", "\(arabicNum(sura.ayas)) ayahs"))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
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
                    .lineLimit(1).minimumScaleFactor(0.7)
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
