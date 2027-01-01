import SwiftUI
import Combine
import WidgetKit

func fmtTime(_ date: Date, tz: TimeZone, english: Bool) -> String {
    let f = DateFormatter()
    f.timeZone = tz
    f.locale = Locale(identifier: english ? "en_US" : "ar_SA")
    f.dateFormat = "h:mm a"
    return f.string(from: date)
}
func countdownText(to date: Date, now: Date) -> String {
    let s = max(0, Int(date.timeIntervalSince(now)))
    return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
}
/// مدة بالكلمات حرفيًا كما duration() في أندرويد:
/// «6 دقيقة و12 ثانية» لسطر عدّاد الإقامة.
func durationText(to date: Date, now: Date, english: Bool) -> String {
    let s = max(0, Int(date.timeIntervalSince(now)))
    let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
    if english {
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(sec)s" }
        return "\(sec)s"
    }
    if h > 0 { return "\(h) ساعة و\(m) دقيقة" }
    if m > 0 { return "\(m) دقيقة و\(sec) ثانية" }
    return "\(sec) ثانية"
}

/// زر أندرويد: SOFT بحد STROKE وزوايا 14، أو ذهبي متدرج.
struct AndroidButton: View {
    let title: String
    var gold: Bool = false
    var fontSize: CGFloat = 16
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fs(fontSize), weight: gold ? .bold : .regular))
                .foregroundColor(gold ? Theme.inkOnGold : Theme.text)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10).padding(.vertical, 9)
                .background(gold
                    ? AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.96), Theme.goldDark],
                                                   startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(Theme.soft))
                .overlay(RoundedRectangle(cornerRadius: 14)
                    .stroke(gold ? Theme.gold.opacity(0.65) : Theme.stroke, lineWidth: 1))
                .cornerRadius(14)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - الرئيسية (نسخ أندرويد 1.46)
struct HomeView: View {
    @EnvironmentObject var state: AppState
    @State private var now = Date()
    @State private var editingIqamaOrder: Int? = nil
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private let prayerIcons = ["🌅", "☀️", "🌞", "🌤️", "🌇", "🌙"]

    var body: some View {
        let snap = state.snapshot()
        let times = DayTimes.compute(snapshot: snap, on: now)
        let next = NextPrayer.current(snapshot: snap, now: now)
        // مثل أندرويد tick(): العدّاد الرئيسي لأذان الصلاة التالية
        // دائمًا، وأثناء الإقامة يظهر سطر ثانٍ «إقامة … بعد …»
        // يعدّ كل ثانية. مرحلة الإقامة تُحسب هنا مباشرة من مواقيت
        // اليوم ومدد الإقامة الحالية كما أندرويد (آخر صلاة دخل
        // وقتها ولم تحن إقامتها)، لا من لقطة الويدجت.
        let iqamaPhase: (index: Int, date: Date)? = {
            var found: (index: Int, date: Date)? = nil
            for (order, idx) in PrayerCalc.prayers.enumerated() {
                let t = times.dates[idx]
                if t <= now {
                    let iq = t.addingTimeInterval(Double(state.iqama[order]) * 60)
                    found = now < iq ? (idx, iq) : nil
                }
            }
            return found
        }()
        let tomorrowTimes = DayTimes.compute(snapshot: snap, on: now.addingTimeInterval(86400))
        let nextAdhan: (index: Int, date: Date) = {
            if iqamaPhase == nil && !next.isIqama { return (next.index, next.date) }
            let currentIdx = iqamaPhase?.index ?? next.index
            let order = PrayerCalc.prayers.firstIndex(of: currentIdx) ?? 0
            if order + 1 < PrayerCalc.prayers.count {
                let idx = PrayerCalc.prayers[order + 1]
                return (idx, times.dates[idx])
            }
            return (0, tomorrowTimes.dates[0])
        }()
        let hijri = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let isDay = now >= times.dates[1] && now < times.dates[4]
        let day = !state.customHeader && isDay
        let ink: Color = day ? Color(red: 8/255, green: 42/255, blue: 82/255) : .white
        let inkSoft = ink.opacity(0.8)
        let headTop = state.customHeader ? Color(hex: state.headerHex)
            : (day ? Color(red: 84/255, green: 156/255, blue: 224/255)
                   : Color(red: 10/255, green: 55/255, blue: 120/255))
        let headBottom = state.customHeader ? Color(hex: state.headerHex).opacity(0.75)
            : (day ? Color(red: 186/255, green: 225/255, blue: 250/255)
                   : Color(red: 56/255, green: 140/255, blue: 220/255))

        NavigationStack {
        GeometryReader { geo in
        ScrollView {
            VStack(spacing: 0) {
                // الرأس المتدرج يذوب في خلفية الصفحة
                VStack(spacing: 0) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(weekdayName())
                                .font(.system(size: fs(40), weight: .bold))
                                .foregroundColor(ink)
                            Text("📍 \(state.city)")
                                .font(.system(size: fs(16), weight: .bold))
                                .foregroundColor(ink)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(day ? Color.white.opacity(0.59) : Color.black.opacity(0.27))
                                .overlay(RoundedRectangle(cornerRadius: 14)
                                    .stroke(day ? ink.opacity(0.35) : Color.white.opacity(0.35), lineWidth: 1))
                                .cornerRadius(14)
                        }
                        Spacer()
                        MoonSunView(day: day, hijriDay: hijri.2)
                            .frame(width: isPadDevice ? 98 : 76, height: isPadDevice ? 98 : 76)
                    }
                    Rectangle().fill(day ? ink.opacity(0.27) : Color.white.opacity(0.31))
                        .frame(height: 1)
                        .padding(.top, 10).padding(.bottom, 8)
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(arabicNum(hijri.2)) \(state.english ? Hijri.monthsEN[hijri.1] : Hijri.months[hijri.1])")
                                .font(.system(size: fs(17), weight: .bold)).foregroundColor(ink)
                            Text("\(arabicNum(hijri.0)) \(state.english ? "AH" : "هـ")")
                                .font(.system(size: fs(14))).foregroundColor(inkSoft)
                        }
                        Spacer()
                        if state.showGregorian {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(gregDate()).font(.system(size: fs(17), weight: .bold)).foregroundColor(ink)
                            Text(gregYear()).font(.system(size: fs(14))).foregroundColor(inkSoft)
                        }
                        }
                    }
                    // شريط عدّاد الصلاة القادمة الداكن داخل الرأس
                    VStack(spacing: 2) {
                        HStack {
                            Text(state.t("أذان \(state.prayerName(nextAdhan.index, on: nextAdhan.date)) \(fmtTime(nextAdhan.date, tz: state.timeZone, english: state.english))",
                                         "\(state.prayerName(nextAdhan.index, on: nextAdhan.date)) adhan \(fmtTime(nextAdhan.date, tz: state.timeZone, english: state.english))"))
                                .font(.system(size: fs(18), weight: .bold))
                                .foregroundColor(Theme.gold)
                            Spacer()
                            Text(countdownText(to: nextAdhan.date, now: now))
                                .font(.system(size: fs(26), weight: .bold))
                                .foregroundColor(Theme.gold)
                                .monospacedDigit()
                        }
                        if let iq = iqamaPhase {
                            Text(state.t("إقامة \(state.prayerName(iq.index, on: iq.date)) بعد \(durationText(to: iq.date, now: now, english: false))",
                                         "\(state.prayerName(iq.index, on: iq.date)) iqama in \(durationText(to: iq.date, now: now, english: true))"))
                                .font(.system(size: fs(16), weight: .bold))
                                .foregroundColor(Theme.gold)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color(red: 18/255, green: 12/255, blue: 7/255).opacity(0.93))
                    .overlay(RoundedRectangle(cornerRadius: 28).stroke(Theme.goldDark, lineWidth: 1))
                    .cornerRadius(28)
                    .padding(.top, 10)
                    // الساعة داخل الأزرق تحت العدّاد، والطقس الصغير
                    // في الوسط (تجربة iOS بطلب عمر، بدون اسم مدينة)
                    HStack(spacing: 6) {
                        Text(state.t("🕐 الآن", "🕐 Now"))
                            .font(.system(size: fs(12.5), weight: .bold)).foregroundColor(ink)
                            .lineLimit(1).fixedSize()
                        Spacer(minLength: 4)
                        if let w = state.weather {
                            Text(w.text(english: state.english))
                                .font(.system(size: fs(13.5), weight: .bold))
                                .foregroundColor(ink)
                                .lineLimit(1).minimumScaleFactor(0.65)
                        }
                        Spacer(minLength: 4)
                        Text(clockText())
                            .font(.system(size: fs(16), weight: .bold)).foregroundColor(ink)
                            .monospacedDigit().lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(day ? Color.white.opacity(0.47)
                                : Color(red: 0, green: 35/255, blue: 80/255).opacity(0.27))
                    .overlay(RoundedRectangle(cornerRadius: 18)
                        .stroke(day ? ink.opacity(0.31) : Color.white.opacity(0.35), lineWidth: 1))
                    .cornerRadius(18)
                    .padding(.top, 8)
                }
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 40)
                .background(LinearGradient(
                    stops: [.init(color: headTop, location: 0),
                            .init(color: headBottom, location: 0.88),
                            .init(color: Theme.bg, location: 1)],
                    startPoint: .top, endPoint: .bottom))

                if let banner = state.updateBanner, !state.updateBannerHidden {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("⬇️").font(.system(size: fs(18)))
                            Text(state.t("يوجد تحديث جديد: نسخة \(banner.version)",
                                         "Update available: \(banner.version)"))
                                .font(.system(size: fs(15), weight: .bold))
                                .foregroundColor(Theme.text)
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            AndroidButton(title: state.t("حدّث الآن", "Update now"), gold: true) {
                                UIApplication.shared.open(banner.url)
                            }
                            AndroidButton(title: state.t("لاحقًا", "Later")) {
                                state.updateBannerHidden = true
                            }
                        }
                    }
                    .padding(12)
                    .background(Theme.soft)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.gold, lineWidth: 1))
                    .cornerRadius(14)
                    .padding(.horizontal, 14).padding(.bottom, 4)
                }

                // بطاقة وقت الضحى
                if state.showDuha {
                HStack(spacing: 12) {
                    IconHolder(kind: "sun", size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.t("وقت الضحى", "Duha time"))
                            .font(.system(size: fs(20), weight: .bold)).foregroundColor(Theme.text)
                        Text(duhaStatus(times: times))
                            .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                .frame(minHeight: isPadDevice ? 76 : nil)
                .androidCard()
                }

                // بطاقتا الأذكار والأيام البيض: قابلتان للضغط مثل أندرويد،
                // وأذكار المساء من العصر.
                if state.showHomeCards {
                HStack(spacing: 8) {
                    let evening = now >= times.dates[3]
                    NavigationLink {
                        AdhkarListView(category: adhkarCategory(evening ? "masa" : "sabah"))
                    } label: {
                        homeMiniCard(icon: evening ? "moon" : "sunrise",
                                     title: state.t(evening ? "أذكار المساء" : "أذكار الصباح",
                                                    evening ? "Evening adhkar" : "Morning adhkar"),
                                     sub: state.t(evening ? "اختم يومك بذكر الله" : "ابدأ يومك بذكر الله",
                                                  evening ? "End your day with dhikr" : "Start your day with dhikr"))
                    }.buttonStyle(.plain)
                    NavigationLink { OccasionsView() } label: {
                        homeMiniCard(icon: "moonFull",
                                     title: whiteDaysTitle(hijri: hijri),
                                     sub: whiteDaysText(hijri: hijri))
                    }.buttonStyle(.plain)
                }
                .padding(.horizontal, 11)
                }

                Text(state.t("مواقيت الصلاة", "Prayer times"))
                    .font(.system(size: fs(19), weight: .bold)).foregroundColor(Theme.gold)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 2)

                // شبكة المواقيت: آيفون عمودان كما أندرويد،
                // والشاشات الكبيرة بطاقات صغيرة متساوية تملأ
                // العرض (ستة بصف بالعرض، ثلاثة بالطول) بدل
                // بطاقتين ضخمتين ممتدتين وفراغاتهما الكبيرة.
                if isPadDevice {
                    // صفوف صريحة بعرض محسوب من الشاشة نفسها، لا
                    // شبكة مرنة: الستة كلها ظاهرة دائمًا بنفس
                    // الحجم، بالطول صفان من ثلاثة وبالعرض صف
                    // واحد من ستة، ولا بطاقة تخرج عن الطرف.
                    let cols = geo.size.width >= 1000 ? 6
                        : geo.size.width >= 640 ? 3 : 2
                    let spacing: CGFloat = 10
                    let cardW = (geo.size.width - 28
                                 - spacing * CGFloat(cols - 1)) / CGFloat(cols)
                    VStack(spacing: spacing) {
                        ForEach(Array(stride(from: 0, to: 6, by: cols)),
                                id: \.self) { rowStart in
                            HStack(spacing: spacing) {
                                ForEach(rowStart..<min(rowStart + cols, 6),
                                        id: \.self) { i in
                                    padPrayerCard(i: i, times: times,
                                                  highlighted: i == nextAdhan.index && nextAdhan.date < tomorrowTimes.dates[0],
                                                  width: cardW)
                                }
                            }
                        }
                    }
                    .frame(width: geo.size.width)
                    .padding(.vertical, 4)
                } else {
                    ForEach([0, 2, 4], id: \.self) { rowStart in
                        HStack(spacing: 8) {
                            ForEach([rowStart, rowStart + 1], id: \.self) { i in
                                prayerCard(i: i, times: times, highlighted: i == nextAdhan.index && nextAdhan.date < tomorrowTimes.dates[0])
                            }
                        }
                        .padding(.horizontal, 11).padding(.vertical, 4)
                    }
                }
                Text(state.t("اضغط بطاقة الصلاة لتعديل مدة الانتظار قبل إقامتها",
                             "Tap a prayer card to change the wait before its iqama"))
                    .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                    .padding(.horizontal, 16).padding(.top, 8)
                if AdhanPlayer.shared.playingPrayer != nil {
                    AndroidButton(title: state.t("إيقاف الأذان", "Stop adhan"), gold: true) {
                        AdhanPlayer.shared.stop()
                    }
                    .padding(.horizontal, 14).padding(.top, 10)
                }
                CreditView()
            }
            .padding(.bottom, 110)
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .onReceive(timer) { now = $0 }
        .sheet(item: Binding(
            get: { editingIqamaOrder.map { IqamaEdit(order: $0) } },
            set: { editingIqamaOrder = $0?.order })) { edit in
            VStack(spacing: 16) {
                Text(state.t("إقامة \(state.prayerName(PrayerCalc.prayers[edit.order], on: Date()))",
                             "\(state.prayerName(PrayerCalc.prayers[edit.order], on: Date())) iqama"))
                    .font(.system(size: fs(22), weight: .bold)).foregroundColor(Theme.gold)
                Text(state.t("بعد كم دقيقة من الأذان تقام الصلاة؟",
                             "How many minutes after the adhan is iqama?"))
                    .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                Stepper(value: Binding(get: { state.iqama[edit.order] },
                                       set: { state.iqama[edit.order] = $0 }),
                        in: 0...90) {
                    Text(state.t("بعد \(state.iqama[edit.order]) دقيقة",
                                 "After \(state.iqama[edit.order]) min"))
                        .font(.system(size: fs(18), weight: .bold))
                }
                AndroidButton(title: state.t("تمام", "OK"), gold: true) {
                    editingIqamaOrder = nil
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .foregroundColor(Theme.text)
            .presentationDetents([.medium])
        }
        }
        }
    }

    private struct IqamaEdit: Identifiable { let order: Int; var id: Int { order } }
    private func adhkarCategory(_ id: String) -> AdhkarCategory {
        AdhkarData.file?.categories.first { $0.id == id }
            ?? AdhkarCategory(id: id, title: id, items: [])
    }
    private func homeMiniCard(icon: String, title: String, sub: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            IconHolder(kind: icon, size: 48)
            Text(title).font(.system(size: fs(18), weight: .bold)).foregroundColor(Theme.gold)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            Text(sub).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity,
               minHeight: isPadDevice ? 112 * max(1, appFontScale) : nil,
               maxHeight: isPadDevice ? .infinity : nil,
               alignment: .topLeading)
        .padding(.horizontal, 12).padding(.vertical, 14)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.stroke, lineWidth: 1))
        .cornerRadius(18)
    }

    private func prayerCard(i: Int, times: DayTimes, highlighted: Bool) -> some View {
        Button {
            if let order = PrayerCalc.prayers.firstIndex(of: i) {
                editingIqamaOrder = order
            }
        } label: {
        VStack(spacing: 2) {
            Text("\(prayerIcons[i]) \(state.prayerCardName(i, on: times.dates[i]))")
                .font(.system(size: fs(isPadDevice ? 15.5 : 19), weight: .bold))
                .foregroundColor(highlighted ? Theme.inkOnGold : Theme.text)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(fmtTime(times.dates[i], tz: state.timeZone, english: state.english))
                .font(.system(size: fs(isPadDevice ? 18 : 22), weight: .bold))
                .foregroundColor(highlighted ? Theme.inkOnGold : Theme.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(iqamaText(i: i, times: times))
                .font(.system(size: fs(isPadDevice ? 11.5 : 13)))
                .foregroundColor(highlighted ? Theme.inkOnGold.opacity(0.85) : Theme.muted)
                .frame(minHeight: isPadDevice ? 24 : 32, alignment: .top)
                .multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity,
               minHeight: isPadDevice ? 92 * max(1, appFontScale) : nil,
               maxHeight: isPadDevice ? 92 * max(1, appFontScale) : nil)
        .padding(.horizontal, 6).padding(.vertical, isPadDevice ? 8 : 12)
        .background(highlighted
            ? AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.96), Theme.goldDark],
                                           startPoint: .top, endPoint: .bottom))
            : AnyShapeStyle(Theme.card2))
        .overlay(RoundedRectangle(cornerRadius: 18)
            .stroke(highlighted ? Theme.gold.opacity(0.65) : Theme.stroke, lineWidth: 1))
        .cornerRadius(18)
        }
        .buttonStyle(.plain)
    }

    /// بطاقة مواقيت الشاشات الكبيرة: عرض وارتفاع ثابتان محسوبان
    /// من الشاشة، وكل نص بسطر واحد محجوز مكانه بنفس الارتفاع
    /// في البطاقات الست (الشروق بلا إقامة مكانه محجوز)، فلا
    /// قصّ ولا اختفاء ولا تفاوت بين البطاقات.
    private func padPrayerCard(i: Int, times: DayTimes,
                               highlighted: Bool, width: CGFloat) -> some View {
        let height = 108 * max(1, min(appFontScale, 1.35))
        return Button {
            if let order = PrayerCalc.prayers.firstIndex(of: i) {
                editingIqamaOrder = order
            }
        } label: {
            VStack(spacing: 3) {
                Text("\(prayerIcons[i]) \(state.prayerCardName(i, on: times.dates[i]))")
                    .font(.system(size: fs(16), weight: .bold))
                    .foregroundColor(highlighted ? Theme.inkOnGold : Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text(fmtTime(times.dates[i], tz: state.timeZone, english: state.english))
                    .font(.system(size: fs(20), weight: .bold))
                    .foregroundColor(highlighted ? Theme.inkOnGold : Theme.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(iqamaText(i: i, times: times))
                    .font(.system(size: fs(12)))
                    .foregroundColor(highlighted ? Theme.inkOnGold.opacity(0.85) : Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(height: fs(12) * 1.35)
            }
            .padding(.horizontal, 6)
            .frame(width: width, height: height)
            .background(highlighted
                ? AnyShapeStyle(LinearGradient(colors: [Theme.gold.opacity(0.96), Theme.goldDark],
                                               startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 18)
                .stroke(highlighted ? Theme.gold.opacity(0.65) : Theme.stroke, lineWidth: 1))
            .cornerRadius(18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func iqamaText(i: Int, times: DayTimes) -> String {
        guard let order = PrayerCalc.prayers.firstIndex(of: i) else { return "—" }
        let t = times.dates[i].addingTimeInterval(Double(state.iqama[order]) * 60)
        return state.t("الإقامة \(fmtTime(t, tz: state.timeZone, english: state.english)) (+\(state.iqama[order])د)",
                       "Iqama \(fmtTime(t, tz: state.timeZone, english: state.english)) (+\(state.iqama[order])m)")
    }
    private func duhaStatus(times: DayTimes) -> String {
        let start = times.dates[1].addingTimeInterval(15 * 60)
        let end = times.dates[2].addingTimeInterval(-20 * 60)
        if now < start {
            return state.t("لم يبدأ بعد — يبدأ بعد ارتفاع الشمس تقريبًا \(fmtTime(start, tz: state.timeZone, english: state.english)) وينتهي قبل الزوال \(fmtTime(end, tz: state.timeZone, english: state.english))",
                           "Not yet — starts about \(fmtTime(start, tz: state.timeZone, english: state.english)), ends before noon \(fmtTime(end, tz: state.timeZone, english: state.english))")
        }
        if now < end {
            return state.t("وقت الضحى الآن ☀️ — باقي على انتهاء الضحى \(countdownText(to: end, now: now)) — صلِّ ركعتين، وينتهي قبل الزوال \(fmtTime(end, tz: state.timeZone, english: state.english))",
                           "Duha now — ends in \(countdownText(to: end, now: now)); pray two rak'ahs")
        }
        let tomorrow = DayTimes.compute(snapshot: state.snapshot(),
                                        on: now.addingTimeInterval(86400))
        let tomorrowStart = tomorrow.dates[1].addingTimeInterval(15 * 60)
        return state.t("انتهى وقت الضحى اليوم — ضحى الغد يبدأ تقريبًا \(fmtTime(tomorrowStart, tz: state.timeZone, english: state.english))",
                       "Duha ended today — tomorrow about \(fmtTime(tomorrowStart, tz: state.timeZone, english: state.english))")
    }
    private func whiteDaysTitle(hijri: (Int, Int, Int)) -> String {
        if hijri.1 == 11 && hijri.2 == 13 {
            return state.t("أيام التشريق", "Days of Tashreeq")
        }
        if hijri.2 >= 13 && hijri.2 <= 15 {
            return state.t("الأيام البيض الآن", "White days now")
        }
        return state.t("صيام الأيام البيض", "White days fasting")
    }
    private func whiteDaysText(hijri: (Int, Int, Int)) -> String {
        let day = hijri.2, month = hijri.1
        if month == 11 && day == 13 {
            return state.t("اليوم 13 ذو الحجة من أيام التشريق ويحرم صومه؛ الأيام البيض 14-15",
                           "13 Dhu al-Hijjah: fasting forbidden; white days 14-15")
        }
        if day >= 13 && day <= 15 {
            return month == 8
                ? state.t("اليوم \(arabicNum(day)) رمضان — صومه فرض", "Today is Ramadan \(day) — obligatory fast")
                : state.t("اليوم \(arabicNum(day)) — صيامها سنة (\(month == 11 ? "14-15" : "13-15"))",
                          "Today is day \(day) — fasting is sunnah")
        }
        let nm = (month + 1) % 12
        let left = day < (month == 11 ? 14 : 13)
            ? (month == 11 ? 14 : 13) - day
            : Hijri.monthLength(year: hijri.0, month0: month) - day + (nm == 11 ? 14 : 13)
        let range = (month == 11 || (day > 15 && nm == 11)) ? "14-15" : "13-15"
        return state.t("بعد \(arabicNum(left)) يوم (\(range) هجري)",
                       "In \(left) days (\(range) Hijri)")
    }
    private func weekdayName() -> String {
        let f = DateFormatter(); f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "EEEE"
        return f.string(from: now)
    }
    private func gregDate() -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "d MMMM"
        return f.string(from: now)
    }
    private func gregYear() -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "yyyy"
        return f.string(from: now)
    }
    private func clockText() -> String {
        let f = DateFormatter(); f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "h:mm:ss a"
        return f.string(from: now)
    }
}

/// هلال/شمس الرأس مرسومة كما MoonView أندرويد.
struct MoonSunView: View {
    let day: Bool
    let hijriDay: Int
    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2, cy = size.height / 2
            let rad = min(cx, cy) * 0.78
            if day {
                ctx.fill(Path(ellipseIn: CGRect(x: cx-rad*1.22, y: cy-rad*1.22,
                                                width: rad*2.44, height: rad*2.44)),
                         with: .color(Color(red: 1, green: 190/255, blue: 60/255).opacity(0.27)))
                for i in 0..<12 {
                    let a = Double.pi * 2 * Double(i) / 12
                    var p = Path()
                    p.move(to: CGPoint(x: cx + CGFloat(cos(a)) * rad * 0.82,
                                       y: cy + CGFloat(sin(a)) * rad * 0.82))
                    p.addLine(to: CGPoint(x: cx + CGFloat(cos(a)) * rad * 1.08,
                                          y: cy + CGFloat(sin(a)) * rad * 1.08))
                    ctx.stroke(p, with: .color(Color(red: 245/255, green: 166/255, blue: 35/255)),
                               style: StrokeStyle(lineWidth: max(3, rad*0.13), lineCap: .round))
                }
                ctx.fill(Path(ellipseIn: CGRect(x: cx-rad*0.72, y: cy-rad*0.72,
                                                width: rad*1.44, height: rad*1.44)),
                         with: .color(Color(red: 1, green: 193/255, blue: 37/255)))
                ctx.fill(Path(ellipseIn: CGRect(x: cx-rad*0.52, y: cy-rad*0.52,
                                                width: rad*0.6, height: rad*0.6)),
                         with: .color(Color.white.opacity(0.35)))
            } else {
                let stars: [(CGFloat, CGFloat, CGFloat)] = [(0.18,0.22,2),(0.82,0.18,1.6),
                    (0.88,0.55,2),(0.12,0.68,1.5),(0.72,0.85,1.8),(0.3,0.88,1.4)]
                for s in stars {
                    ctx.fill(Path(ellipseIn: CGRect(x: size.width*s.0-s.2, y: size.height*s.1-s.2,
                                                    width: s.2*2, height: s.2*2)),
                             with: .color(Color.white.opacity(0.78)))
                }
                ctx.drawLayer { layer in
                    layer.fill(Path(ellipseIn: CGRect(x: cx-rad, y: cy-rad,
                                                      width: rad*2, height: rad*2)),
                               with: .color(Color(red: 1, green: 214/255, blue: 100/255)))
                    layer.blendMode = .destinationOut
                    let r2 = rad * 0.86
                    layer.fill(Path(ellipseIn: CGRect(x: cx + rad*0.48 - r2, y: cy - rad*0.34 - r2,
                                                      width: r2*2, height: r2*2)),
                               with: .color(.black))
                }
            }
        }
    }
}

struct CreditView: View {
    var body: some View {
        VStack(spacing: 2) {
            Text("تطوير عمر فاروق الزهراني")
            Text("عني وعن والديّ")
            Text("الحقوق محفوظة لـ عالم هواوي huaweiworld")
        }
        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }
}

// MARK: - القبلة (نسخ أندرويد)
struct QiblaView: View {
    @EnvironmentObject var state: AppState
    @ObservedObject var location = LocationService.shared
    var body: some View {
        let bearing = PrayerCalc.qiblaBearing(lat: state.lat, lng: state.lng)
        let heading = location.heading ?? 0
        GeometryReader { geo in
        ScrollView {
            VStack(spacing: 0) {
                Text(state.t("اتجاه القبلة 🕋", "Qibla direction 🕋"))
                    .font(.system(size: fs(28), weight: .bold)).foregroundColor(Theme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                Text("📍 \(state.city)")
                    .font(.system(size: fs(16))).foregroundColor(Theme.muted)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
                // البوصلة تتناسب مع الشاشة الكبيرة بدل 300 ثابتة
                // وسط فراغ كبير؛ الآيفون 300 كما هو تمامًا.
                let d: CGFloat = isPadDevice
                    ? min(540, max(320, min(geo.size.width, geo.size.height) * 0.54))
                    : 300
                VStack(spacing: 10) {
                    ZStack {
                        Circle().stroke(Theme.goldDark, lineWidth: 2)
                        Circle().stroke(Theme.stroke, lineWidth: 1).padding(d * 0.06)
                        ForEach(0..<12, id: \.self) { i in
                            Rectangle().fill(Theme.muted)
                                .frame(width: 2, height: (i % 3 == 0 ? 16 : 9) * d / 300)
                                .offset(y: -d * 0.44)
                                .rotationEffect(.degrees(Double(i) * 30 - heading))
                        }
                        Text(state.t("شمال", "N")).font(.system(size: fs(15), weight: .bold))
                            .foregroundColor(Theme.gold)
                            .offset(y: -d * 0.36)
                            .rotationEffect(.degrees(-heading))
                        VStack(spacing: 0) {
                            DrawnIcon(kind: "kaaba", color: Theme.gold)
                                .frame(width: d * 0.18, height: d * 0.18)
                            Path { p in
                                p.move(to: CGPoint(x: 14, y: 0)); p.addLine(to: CGPoint(x: 28, y: 0))
                                p.addLine(to: CGPoint(x: 21, y: 78)); p.closeSubpath()
                            }
                            .fill(Theme.gold)
                            .frame(width: 42, height: 78)
                            .scaleEffect(d / 300)
                            .frame(width: 42 * d / 300, height: 78 * d / 300)
                        }
                        .offset(y: -d * 0.153)
                        .rotationEffect(.degrees(bearing - heading))
                        Circle().fill(Theme.gold).frame(width: 12, height: 12)
                    }
                    .frame(width: d, height: d)
                    Text("\(Int(bearing.rounded()))°")
                        .font(.system(size: fs(30), weight: .bold)).foregroundColor(Theme.gold)
                    Text(state.t("اتجاه القبلة من الشمال", "Qibla bearing from north"))
                        .font(.system(size: fs(16))).foregroundColor(Theme.text)
                    Text(state.t("ضع الهاتف بشكل مسطح وابتعد عن المعادن، ووجّه السهم الملوّن والكعبة للأمام",
                                 "Lay the phone flat, away from metal, point the arrow forward"))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                    if location.heading == nil {
                        Text(state.t("حرّك الجوال على شكل 8 لمعايرة البوصلة",
                                     "Move the phone in a figure-8 to calibrate"))
                            .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity)
                .androidCard()
            }
            .padding(.bottom, 110)
        }
        }
        .background(Theme.bg)
    }
}

// MARK: - المصحف (نسخ أندرويد تمامًا: متابعة القراءة والعلامة، حفظ آخر
// موضع عند التمرير والضغط، بحث باسم السورة أو رقمها، بطاقات آيات
// بعلامة نهاية الآية المطبوعة ۝ ورقمها داخلها بلون
// التمييز أصغر بخط المجمع، ليلي/نهاري وخط خاص بالمصحف)

let suraNamesEN = ["Al-Fatihah", "Al-Baqarah", "Aal-e-Imran", "An-Nisa", "Al-Ma'idah", "Al-An'am", "Al-A'raf", "Al-Anfal", "At-Tawbah", "Yunus", "Hud", "Yusuf", "Ar-Ra'd", "Ibrahim", "Al-Hijr", "An-Nahl", "Al-Isra", "Al-Kahf", "Maryam", "Ta-Ha", "Al-Anbiya", "Al-Hajj", "Al-Mu'minun", "An-Nur", "Al-Furqan", "Ash-Shu'ara", "An-Naml", "Al-Qasas", "Al-Ankabut", "Ar-Rum", "Luqman", "As-Sajdah", "Al-Ahzab", "Saba", "Fatir", "Ya-Sin", "As-Saffat", "Sad", "Az-Zumar", "Ghafir", "Fussilat", "Ash-Shura", "Az-Zukhruf", "Ad-Dukhan", "Al-Jasiyah", "Al-Ahqaf", "Muhammad", "Al-Fath", "Al-Hujurat", "Qaf", "Adh-Dhariyat", "At-Tur", "An-Najm", "Al-Qamar", "Ar-Rahman", "Al-Waqi'ah", "Al-Hadid", "Al-Mujadila", "Al-Hashr", "Al-Mumtahanah", "As-Saff", "Al-Jumu'ah", "Al-Munafiqun", "At-Taghabun", "At-Talaq", "At-Tahrim", "Al-Mulk", "Al-Qalam", "Al-Haqqah", "Al-Ma'arij", "Nuh", "Al-Jinn", "Al-Muzzammil", "Al-Muddaththir", "Al-Qiyamah", "Al-Insan", "Al-Mursalat", "An-Naba", "An-Nazi'at", "Abasa", "At-Takwir", "Al-Infitar", "Al-Mutaffifin", "Al-Inshiqaq", "Al-Buruj", "At-Tariq", "Al-A'la", "Al-Ghashiyah", "Al-Fajr", "Al-Balad", "Ash-Shams", "Al-Layl", "Ad-Duha", "Ash-Sharh", "At-Tin", "Al-Alaq", "Al-Qadr", "Al-Bayyinah", "Az-Zalzalah", "Al-Adiyat", "Al-Qari'ah", "At-Takathur", "Al-Asr", "Al-Humazah", "Al-Fil", "Quraysh", "Al-Ma'un", "Al-Kawthar", "Al-Kafirun", "An-Nasr", "Al-Masad", "Al-Ikhlas", "Al-Falaq", "An-Nas"]

/// ألوان المصحف من لون التمييز الخام كما Accent في أندرويد.
enum MushafColors {
    static func rgb(_ hex: String) -> (Double, Double, Double) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        var v: UInt64 = 0
        Scanner(string: s).scanHexInt64(&v)
        return (Double((v >> 16) & 0xFF), Double((v >> 8) & 0xFF), Double(v & 0xFF))
    }
    static func color(_ c: (Double, Double, Double)) -> Color {
        Color(red: c.0 / 255, green: c.1 / 255, blue: c.2 / 255)
    }
    static func mix(_ a: (Double, Double, Double),
                    _ b: (Double, Double, Double), _ f: Double) -> (Double, Double, Double) {
        (a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f)
    }
    static func luminance(_ c: (Double, Double, Double)) -> Double {
        func lin(_ x: Double) -> Double {
            let s = x / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2)
    }
    static func contrast(_ a: (Double, Double, Double),
                         _ b: (Double, Double, Double)) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
    /// Accent.onLight: تغميق حتى تباين 4.5 على الورق.
    static func onLight(_ hex: String) -> Color {
        var out = rgb(hex)
        let paper = (247.0, 239.0, 216.0)
        var i = 0
        while i < 24 && contrast(out, paper) < 4.5 {
            out = mix(out, (0, 0, 0), 0.14)
            i += 1
        }
        return color(out)
    }
    /// Accent.muted: خلط نحو رمادي فاتح ثم تفتيح للقراءة.
    static func muted(_ hex: String) -> Color {
        var out = mix(rgb(hex), (190, 185, 175), 0.45)
        let card = (43.0, 28.0, 16.0)
        var i = 0
        while i < 24 && contrast(out, card) < 4.5 {
            out = mix(out, (255, 255, 255), 0.14)
            i += 1
        }
        return color(out)
    }
    /// Accent.stroke: خلط نحو الخلفية الداكنة 60%.
    static func stroke(_ hex: String) -> Color {
        color(mix(rgb(hex), (20, 14, 8), 0.60))
    }
    /// حد نهاري: mix(mAccent, mBg, 0.45) كما أندرويد تقريبًا.
    static func strokeDay(_ hex: String) -> Color {
        var out = rgb(hex)
        let paper = (247.0, 239.0, 216.0)
        var i = 0
        while i < 24 && contrast(out, paper) < 4.5 {
            out = mix(out, (0, 0, 0), 0.14)
            i += 1
        }
        return color(mix(out, paper, 0.45))
    }
}

struct MushafView: View {
    @EnvironmentObject var state: AppState
    @State private var query = ""
    @AppStorage("mushafFont") private var fontSize = 26.0
    @AppStorage("lastSura") private var lastSura = 0
    @AppStorage("lastAya") private var lastAya = 0
    @AppStorage("bookmarkSura") private var bookmarkSura = 0
    @AppStorage("bookmarkAya") private var bookmarkAya = 0
    @AppStorage("mushafNight") private var night = false
    /// شكل عرض المصحف: «صفحات كاملة» افتراضيًا للجديد وبعد
    /// التحديث، ومن يختار «كل آية لحالها» يبقى اختياره
    /// محفوظًا ولا يرجع للافتراضي (طلب عمر).
    @AppStorage("mushafDisplayMode") private var displayMode = "pages"

    init() { QuranData.loadIfNeeded() }

    private var mBg: Color { night ? Theme.mBgNight : Theme.mBgDay }
    private var mCard: Color { night ? Theme.mCardNight : Theme.mCardDay }
    private var mText: Color { night ? Theme.text : Theme.mTextDay }
    private var mMuted: Color { night ? MushafColors.muted(state.accentHex) : Theme.mMutedDay }
    private var mAccent: Color {
        night ? Color(hex: state.accentHex) : MushafColors.onLight(state.accentHex)
    }
    private var mStroke: Color {
        night ? MushafColors.stroke(state.accentHex) : MushafColors.strokeDay(state.accentHex)
    }

    private func suraName(_ s: Sura) -> String {
        state.english && s.n >= 1 && s.n <= 114 ? suraNamesEN[s.n - 1] : s.name
    }
    private func clampedAya(sura n: Int, aya: Int) -> Int {
        guard QuranData.suras.indices.contains(n - 1) else { return max(1, aya) }
        return max(1, min(QuranData.suras[n - 1].ayas, aya))
    }

    /// تطبيع للبحث في أسماء السور فقط كما أندرويد (لا يمس نص الآيات).
    private func normalizeSearch(_ s: String) -> String {
        var out = ""
        for ch in s {
            var c = ch
            if let v = c.unicodeScalars.first?.value, v >= 0x660, v <= 0x669 {
                c = Character(String(v - 0x660))
            }
            if let v = c.unicodeScalars.first?.value,
               (v >= 0x64B && v <= 0x65F) || v == 0x670 || v == 0x640 { continue }
            if c == "آ" || c == "أ" || c == "إ" { c = "ا" }
            else if c == "ة" { c = "ه" }
            else if c == "ى" || c == "ئ" { c = "ي" }
            else if c == "ؤ" { c = "و" }
            out.append(c)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    private var filteredSuras: [Sura] {
        let q = normalizeSearch(query)
        if q.isEmpty { return QuranData.suras }
        let qNoAl = q.hasPrefix("ال") ? String(q.dropFirst(2)) : q
        return QuranData.suras.filter { s in
            let name = normalizeSearch(s.name)
            let nameNoAl = name.hasPrefix("ال") ? String(name.dropFirst(2)) : name
            return name.contains(q) || nameNoAl.contains(qNoAl)
                || (s.n >= 1 && s.n <= 114
                    && suraNamesEN[s.n - 1].lowercased()
                        .contains(query.trimmingCharacters(in: .whitespaces).lowercased()))
                || String(s.n) == q || String(s.n).hasPrefix(q)
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    Text(state.t("المصحف 📖", "Mushaf 📖"))
                        .font(.system(size: fs(28), weight: .bold)).foregroundColor(mText)
                        .padding(.top, 12)
                    Text(state.t("النص العثماني برواية حفص • ١١٤ سورة • يعمل دون إنترنت",
                                 "Uthmani text (Hafs) • 114 surahs • offline"))
                        .font(.system(size: fs(14))).foregroundColor(mMuted)
                    // متابعة القراءة بعرض كامل في سطرها حتى لا تنضغط أو
                    // تختفي، والعلامة ووضع القراءة تحتها كما أندرويد
                    VStack(spacing: 6) {
                        if QuranData.suras.count == 114,
                           lastSura >= 1 && lastSura <= 114 && lastAya >= 1 {
                            NavigationLink {
                                SuraView(sura: QuranData.suras[lastSura - 1],
                                         initialAya: clampedAya(sura: lastSura, aya: lastAya),
                                         fontSize: $fontSize, night: $night,
                                         bookmarkSura: $bookmarkSura,
                                         bookmarkAya: $bookmarkAya,
                                         lastSura: $lastSura, lastAya: $lastAya)
                            } label: {
                                chip(state.t("▶ متابعة القراءة: سورة \(suraName(QuranData.suras[lastSura - 1]))، الآية \(arabicNum(clampedAya(sura: lastSura, aya: lastAya)))",
                                             "▶ Continue reading: Surah \(suraName(QuranData.suras[lastSura - 1])), ayah \(arabicNum(clampedAya(sura: lastSura, aya: lastAya)))"),
                                     gold: true)
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                        }
                        HStack(spacing: 6) {
                            if QuranData.suras.count == 114,
                               bookmarkSura >= 1 && bookmarkSura <= 114 && bookmarkAya >= 1 {
                                NavigationLink {
                                    SuraView(sura: QuranData.suras[bookmarkSura - 1],
                                             initialAya: clampedAya(sura: bookmarkSura, aya: bookmarkAya),
                                             fontSize: $fontSize, night: $night,
                                             bookmarkSura: $bookmarkSura,
                                             bookmarkAya: $bookmarkAya,
                                             lastSura: $lastSura, lastAya: $lastAya)
                                } label: {
                                    chip(state.t("🔖 العلامة: \(suraName(QuranData.suras[bookmarkSura - 1])) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))",
                                                 "🔖 Bookmark: \(suraName(QuranData.suras[bookmarkSura - 1])) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))"),
                                         gold: false)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                            }
                            Button { night.toggle() } label: {
                                chip(night ? state.t("☀️ نهاري", "☀️ Day")
                                           : state.t("🌙 ليلي", "🌙 Night"), gold: false)
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, 11).padding(.top, 8)
                    NavigationLink {
                        AudioMushafView()
                    } label: {
                        chip(state.t("🎧 المصحف الصوتي – \(AudioReciter.selected.nameAr)",
                                     "🎧 Audio Mushaf – \(AudioReciter.selected.nameAr)"), gold: true)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 11).padding(.top, 8)
                    HStack(spacing: 6) {
                        Button { displayMode = "pages" } label: {
                            chip(state.t("📖 صفحات كاملة", "📖 Full pages"),
                                 gold: displayMode == "pages")
                        }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                        Button { displayMode = "ayah" } label: {
                            chip(state.t("كل آية لحالها", "Ayah by ayah"),
                                 gold: displayMode == "ayah")
                        }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, 11).padding(.top, 8)
                    TextField(state.t("ابحث باسم السورة أو رقمها…",
                                      "Search surah name or number…"),
                              text: $query)
                        .font(.system(size: fs(16)))
                        .foregroundColor(mText)
                        .submitLabel(.search)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(mCard)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(mStroke, lineWidth: 1))
                        .cornerRadius(14)
                        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 4)
                    if QuranData.suras.isEmpty {
                        Text(state.t("جارٍ تحميل المصحف…", "Loading the Quran…"))
                            .font(.system(size: fs(16))).foregroundColor(mMuted)
                            .padding(24)
                    } else if filteredSuras.isEmpty {
                        Text(state.t("لا توجد سورة بهذا الاسم أو الرقم",
                                     "No surah with this name or number"))
                            .font(.system(size: fs(16))).foregroundColor(mMuted)
                            .padding(24)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0),
                                                 count: isPadDevice
                                                    ? (geo.size.width >= 1050 ? 3
                                                       : geo.size.width >= 640 ? 2 : 1) : 1),
                                  spacing: 0) {
                            ForEach(filteredSuras) { sura in
                                NavigationLink {
                                    SuraView(sura: sura, initialAya: 1,
                                             fontSize: $fontSize, night: $night,
                                             bookmarkSura: $bookmarkSura,
                                             bookmarkAya: $bookmarkAya,
                                             lastSura: $lastSura, lastAya: $lastAya)
                                } label: { suraRow(sura) }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.bottom, 110)
            }
            }
            .background(mBg)
            .navigationBarHidden(true)
            .onAppear { QuranData.loadIfNeeded() }
        }
    }

    private func chip(_ title: String, gold: Bool) -> some View {
        Text(title)
            .font(.system(size: fs(14), weight: gold ? .bold : .regular))
            .foregroundColor(gold ? Theme.inkOnGold : mText)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(gold
                ? AnyShapeStyle(LinearGradient(colors: [mAccent.opacity(0.96), Theme.goldDark],
                                               startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(mCard))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(gold ? mAccent.opacity(0.65) : mStroke, lineWidth: 1))
            .cornerRadius(14)
    }

    private func suraRow(_ sura: Sura) -> some View {
        HStack(spacing: 12) {
            Text(arabicNum(sura.n))
                .font(.system(size: fs(16), weight: .bold)).foregroundColor(Theme.inkOnGold)
                .frame(minWidth: 48)
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(LinearGradient(colors: [mAccent.opacity(0.96), Theme.goldDark],
                                           startPoint: .top, endPoint: .bottom))
                .cornerRadius(12)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.t("سورة \(suraName(sura))", "Surah \(suraName(sura))"))
                    .font(.system(size: fs(20), weight: .bold)).foregroundColor(mText)
                    .lineLimit(isPadDevice ? 2 : nil)
                    .minimumScaleFactor(isPadDevice ? 0.65 : 1)
                    .fixedSize(horizontal: false, vertical: true)
                Text(state.t("\(arabicNum(sura.ayas)) آية • \(sura.type == "Meccan" ? "مكية" : "مدنية")",
                             "\(arabicNum(sura.ayas)) ayahs • \(sura.type == "Meccan" ? "Meccan" : "Medinan")"))
                    .font(.system(size: fs(14))).foregroundColor(mMuted)
                    .lineLimit(isPadDevice ? 2 : nil)
                    .minimumScaleFactor(isPadDevice ? 0.65 : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Text((lastSura == sura.n ? "▶ " : "") + (bookmarkSura == sura.n ? "🔖" : ""))
                .font(.system(size: fs(16), weight: .bold)).foregroundColor(mAccent)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(mCard)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(mStroke, lineWidth: 1))
        .cornerRadius(16)
        .padding(.horizontal, 14).padding(.vertical, 4)
    }
}

/// الآية حرفيًا ورقمها بعدها بعلامة نهاية الآية المطبوعة
/// ۝ ورقمها داخلها بلون التمييز وبحجم 0.72 كما أندرويد.
func verseWithMarker(_ verse: String, aya: Int, accent: Color = Theme.gold,
                     size: CGFloat = 26) -> AttributedString {
    var s = AttributedString(verse)
    var marker = AttributedString(" ۝\(arabicNum(aya))")
    marker.foregroundColor = accent
    marker.font = mushafFont(size * 0.72)
    s += marker
    return s
}

private struct AyaFrameKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
    }
}

struct SuraView: View {
    let startSura: Sura
    let initialAya: Int
    @Binding var fontSize: Double
    @Binding var night: Bool
    @Binding var bookmarkSura: Int
    @Binding var bookmarkAya: Int
    @Binding var lastSura: Int
    @Binding var lastAya: Int
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var suraNum: Int
    @State private var toast: String?
    @State private var toastWork: DispatchWorkItem?
    @State private var suppressSaveUntil = Date().addingTimeInterval(0.7)
    @State private var lastScrollSaveAt = Date.distantPast
    @State private var currentAya: Int
    @State private var didInitialJump = false
    @State private var pendingSaveWork: DispatchWorkItem?
    @State private var pendingSave: (sura: Int, aya: Int)?
    @State private var jumpWorks: [DispatchWorkItem] = []
    /// نفس خيار العرض المحفوظ: صفحات كاملة (الافتراضي) أو
    /// كل آية لحالها (الشكل الحالي). التبديل لا يفقد الموضع
    /// ولا العلامة ولا حجم الخط.
    @AppStorage("mushafDisplayMode") private var displayMode = "pages"
    @State private var pageIndex: Int
    @State private var suppressPageSave = false
    /// الآية المضغوطة في الصفحة الكاملة بانتظار اختيار عمر:
    /// «علامة» تحفظ موضعه عليها، أو «سماع الآية صوت» تشغّلها
    /// كاملة وتقف عند نهايتها وعند خروج التطبيق.
    @State private var ayaChoice: AyaChoice?
    private struct AyaChoice: Equatable {
        let sura: Int
        let aya: Int
    }
    @ObservedObject private var audio = AudioMushafPlayer.shared

    init(sura: Sura, initialAya: Int = 1, fontSize: Binding<Double>,
         night: Binding<Bool>, bookmarkSura: Binding<Int>, bookmarkAya: Binding<Int>,
         lastSura: Binding<Int>, lastAya: Binding<Int>) {
        self.startSura = sura
        self.initialAya = initialAya
        self._fontSize = fontSize
        self._night = night
        self._bookmarkSura = bookmarkSura
        self._bookmarkAya = bookmarkAya
        self._lastSura = lastSura
        self._lastAya = lastAya
        self._suraNum = State(initialValue: sura.n)
        let startAya = max(1, min(sura.ayas, initialAya))
        self._currentAya = State(initialValue: startAya)
        QuranData.loadIfNeeded()
        // متابعة القراءة/العلامة/البحث تفتح على صفحة الآية نفسها
        self._pageIndex = State(initialValue:
            MushafPages.pageIndex(sura: sura.n, aya: startAya))
    }

    private var sura: Sura {
        QuranData.suras.indices.contains(suraNum - 1)
            ? QuranData.suras[suraNum - 1] : startSura
    }
    private var mBg: Color { night ? Theme.mBgNight : Theme.mBgDay }
    private var mCard: Color { night ? Theme.mCardNight : Theme.mCardDay }
    private var mText: Color { night ? Theme.text : Theme.mTextDay }
    private var mMuted: Color { night ? MushafColors.muted(state.accentHex) : Theme.mMutedDay }
    private var mAccent: Color {
        night ? Color(hex: state.accentHex) : MushafColors.onLight(state.accentHex)
    }
    private var mStroke: Color {
        night ? MushafColors.stroke(state.accentHex) : MushafColors.strokeDay(state.accentHex)
    }
    private func suraName(_ n: Int) -> String {
        guard QuranData.suras.indices.contains(n - 1) else { return "" }
        let s = QuranData.suras[n - 1]
        return state.english ? suraNamesEN[n - 1] : s.name
    }
    private func meta(_ s: Sura) -> String {
        state.t("\(arabicNum(s.ayas)) آية • \(s.type == "Meccan" ? "مكية" : "مدنية")",
                "\(arabicNum(s.ayas)) ayahs • \(s.type == "Meccan" ? "Meccan" : "Medinan")")
    }
    private func clampedAya(sura n: Int, aya: Int) -> Int {
        guard QuranData.suras.indices.contains(n - 1) else { return max(1, aya) }
        return max(1, min(QuranData.suras[n - 1].ayas, aya))
    }
    private func saveLast(sura n: Int, aya: Int) {
        let a = clampedAya(sura: n, aya: aya)
        lastSura = n
        lastAya = a
        if n == suraNum { currentAya = a }
    }
    private func flushPendingSave() {
        pendingSaveWork?.cancel()
        pendingSaveWork = nil
        if let pending = pendingSave {
            pendingSave = nil
            saveLast(sura: pending.sura, aya: pending.aya)
            lastScrollSaveAt = Date()
        }
    }
    private func showToast(_ msg: String) {
        toastWork?.cancel()
        withAnimation { toast = msg }
        let work = DispatchWorkItem { withAnimation { toast = nil } }
        toastWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    var body: some View {
        if displayMode == "pages" { pagesBody }
        else if isPadDevice { largeBody } else { phoneBody }
    }

    /// مبدّل شكل العرض، يظهر في الشكلين حتى يبدّل من مكانه
    /// دون أن يفقد موضعه أو علامته أو حجم خطه.
    private var displayModeToggle: some View {
        HStack(spacing: 6) {
            Button { displayMode = "pages" } label: {
                chip(state.t("📖 صفحات كاملة", "📖 Full pages"),
                     gold: displayMode == "pages")
            }
            .buttonStyle(.plain).frame(maxWidth: .infinity)
            Button { displayMode = "ayah" } label: {
                chip(state.t("كل آية لحالها", "Ayah by ayah"),
                     gold: displayMode == "ayah")
            }
            .buttonStyle(.plain).frame(maxWidth: .infinity)
        }
    }

    private var phoneBody: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                // الترويسة والأدوات والتنقل ثابتة خارج التمرير كما
                // أندرويد، فزر الرجوع ظاهر دائمًا ولا يختفي بالتمرير
                VStack(spacing: 0) {
                        // ترويسة: رجوع للسور، اسم السورة، وضع القراءة
                        // بعرض ثابت للزرين حتى لا ينضغطا بجانب العنوان
                        HStack(spacing: 6) {
                            Button { dismiss() } label: {
                                chip(state.t("☰ السور", "☰ Surahs"), gold: false)
                            }
                                .buttonStyle(.plain)
                                .frame(width: 96)
                            VStack(spacing: 1) {
                                Text(state.t("سورة \(suraName(sura.n))",
                                             "Surah \(suraName(sura.n))"))
                                    .font(.system(size: fs(24), weight: .bold)).foregroundColor(mText)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                Text(meta(sura))
                                    .font(.system(size: fs(13))).foregroundColor(mMuted)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                            Button { night.toggle() } label: {
                                chip(night ? "☀️" : "🌙", gold: false)
                            }
                            .buttonStyle(.plain)
                            .frame(width: 56)
                        }
                        .padding(.horizontal, 11).padding(.top, 10)
                        // أدوات: حجم الخط والعلامة المرجعية
                        HStack(spacing: 6) {
                            Button { changeFont(-2, proxy: proxy) } label: {
                                chip(state.t("الخط −", "Font −"), gold: false)
                            }
                            .frame(maxWidth: .infinity)
                            Text("\(Int(fontSize))")
                                .font(.system(size: fs(15), weight: .bold)).foregroundColor(mMuted)
                                .frame(maxWidth: .infinity)
                            Button { changeFont(2, proxy: proxy) } label: {
                                chip(state.t("الخط +", "Font +"), gold: false)
                            }
                            .frame(maxWidth: .infinity)
                            if bookmarkSura >= 1 && bookmarkSura <= 114 && bookmarkAya >= 1 {
                                Button {
                                    goTo(sura: bookmarkSura,
                                         aya: clampedAya(sura: bookmarkSura, aya: bookmarkAya),
                                         proxy: proxy)
                                } label: {
                                    chip(state.t("🔖 العلامة: \(suraName(bookmarkSura)) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))",
                                                 "🔖 Bookmark: \(suraName(bookmarkSura)) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))"),
                                         gold: false)
                                }
                                .buttonStyle(.plain)
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.horizontal, 11).padding(.top, 6)
                        displayModeToggle
                            .padding(.horizontal, 11).padding(.top, 6)
                        Text(state.t("اضغط أي آية لتشغيلها بصوت \(audio.reciter.nameAr)، وزر 🔖 لوضع العلامة عليها",
                                     "Tap any ayah to play it in \(audio.reciter.nameAr)'s voice, and the 🔖 button to bookmark it"))
                            .font(.system(size: fs(12))).foregroundColor(mMuted)
                            .padding(.top, 6).padding(.bottom, 2)
                        ScrollView {
                        VStack(spacing: 0) {
                        // بطاقة اسم السورة والبسملة عنوانًا غير مرقّم
                        VStack(spacing: 2) {
                            Text(state.t("سورة \(suraName(sura.n))",
                                         "Surah \(suraName(sura.n))"))
                                .font(.system(size: fs(26), weight: .bold)).foregroundColor(mAccent)
                            Text(meta(sura))
                                .font(.system(size: fs(14))).foregroundColor(mMuted)
                            if sura.n != 1 && sura.n != 9 {
                                Text(QuranData.basmala)
                                    .font(mushafFont(fontSize)).foregroundColor(mText)
                                    .multilineTextAlignment(.center)
                                    .padding(.top, 10).padding(.bottom, 2)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(mCard)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(mAccent, lineWidth: 1))
                        .cornerRadius(16)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .environment(\.layoutDirection, .rightToLeft)
                        .id("mushaf-top-\(sura.n)")

                        ForEach(Array((QuranData.verses[sura.n] ?? []).enumerated()),
                                id: \.offset) { i, verse in
                            ayaCard(i: i, verse: verse).id("aya-\(sura.n)-\(i + 1)")
                        }
                        }
                        .padding(.bottom, 18)
                        }
                        .coordinateSpace(name: "mushafScroll")
                        .onPreferenceChange(AyaFrameKey.self) { frames in
                            saveScrollPosition(frames)
                        }
                        // تنقل بين السور بأسمائها ثابتًا كما أندرويد
                        HStack(spacing: 6) {
                            if sura.n > 1 {
                                Button {
                                    goTo(sura: sura.n - 1, aya: 1, proxy: proxy)
                                } label: {
                                    chip(state.t("السورة السابقة: \(suraName(sura.n - 1))",
                                                 "Previous surah: \(suraName(sura.n - 1))"), gold: false)
                                }
                                .frame(maxWidth: .infinity)
                            } else {
                                chip(state.t("لا سورة سابقة", "No previous surah"), gold: false)
                                    .frame(maxWidth: .infinity).opacity(0.5)
                            }
                            if sura.n < 114 {
                                Button {
                                    goTo(sura: sura.n + 1, aya: 1, proxy: proxy)
                                } label: {
                                    chip(state.t("السورة التالية: \(suraName(sura.n + 1))",
                                                 "Next surah: \(suraName(sura.n + 1))"), gold: false)
                                }
                                .frame(maxWidth: .infinity)
                            } else {
                                chip(state.t("لا سورة تالية", "No next surah"), gold: false)
                                    .frame(maxWidth: .infinity).opacity(0.5)
                            }
                        }
                        .padding(.horizontal, 11).padding(.top, 6)
                            .padding(.bottom, 104)
                }
                if audio.currentSura == sura.n {
                    HStack(spacing: 14) {
                        Text(state.t("🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • الآية \(arabicNum(audio.currentAya))" : "")",
                                     "🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • ayah \(arabicNum(audio.currentAya))" : "")"))
                            .font(.system(size: fs(15), weight: .bold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer()
                        Button { audio.toggle(english: state.english) } label: {
                            Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 40)).foregroundColor(Theme.gold)
                        }
                        .accessibilityLabel(audio.isPlaying
                            ? state.t("إيقاف مؤقت", "Pause") : state.t("تشغيل", "Play"))
                        Button { audio.stop(english: state.english) } label: {
                            Image(systemName: "stop.circle.fill")
                                .font(.system(size: 34)).foregroundColor(Theme.gold)
                        }
                        .accessibilityLabel(state.t("إيقاف", "Stop"))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Theme.bar.opacity(0.97))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.gold, lineWidth: 1))
                    .cornerRadius(18)
                    .padding(.horizontal, 14).padding(.bottom, 176)
                }
                if let toast {
                    Text(toast)
                        .font(.system(size: fs(14))).foregroundColor(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.82))
                        .cornerRadius(20)
                        .padding(.bottom, 160)
                        .transition(.opacity)
                }
            }
            .background(mBg)
            .navigationBarHidden(true)
            .onAppear {
                // مرة واحدة فقط: الرجوع للتبويب لا يصفّر موضعك
                // ولا يقفز بك لآية الفتح. وفتح سورة لا يمسح
                // «متابعة القراءة» كما أندرويد؛ الحفظ بالتمرير
                // أو ضغط آية فقط.
                guard !didInitialJump else {
                    // الرجوع من «صفحات كاملة» لنفس الآية تمامًا
                    suppressSaveUntil = Date().addingTimeInterval(1.0)
                    jumpToAya(sura: suraNum,
                              aya: clampedAya(sura: suraNum, aya: currentAya),
                              proxy: proxy)
                    return
                }
                didInitialJump = true
                currentAya = clampedAya(sura: sura.n, aya: initialAya)
                suppressSaveUntil = Date().addingTimeInterval(1.0)
                if currentAya > 1 {
                    jumpToAya(sura: sura.n, aya: currentAya, proxy: proxy)
                }
            }
            .onDisappear { flushPendingSave() }
        }
    }



    // MARK: - صفحات كاملة مثل مصحف المدينة (الشكل الافتراضي)
    // الآيات متصلة في الصفحة بلا بطاقة لكل آية، رقم الآية
    // داخل علامة ۝، واسم السورة والجزء ورقم الصفحة ظاهرون،
    // والتنقل بالسحب. آيفون صفحة واحدة، وآيباد صفحتان جنب
    // بعض. الترقيم ثابت من بيانات الآيات (MushafPages) ولا
    // يتغير بحجم الخط: الخط محفوظ، والأكبر يمرّر داخل
    // الصفحة نفسها بلا قصّ ولا تداخل. ضغط الآية يخيّر عمر
    // «علامة» تحفظ موضعه عليها أو «سماع الآية صوت» تشغّلها
    // كاملة وتقف عند نهايتها وعند خروج التطبيق، والعلامة
    // ومتابعة القراءة تحفظان السورة/الآية وترجعان لنفس الصفحة.
    /// خط الصفحة الكاملة أكبر من خط «كل آية لحالها» حتى تملأ
    /// الآيات الصفحة مثل مصحف المدينة؛ زرّا الخط +/− يغيّرانه
    /// بنفس النسبة ويُحفظ الاختيار كما هو.
    private var pageFontSize: Double {
        isPadDevice ? min(52, max(30, padFontSize * 1.04))
                    : min(48, max(20, fontSize * 1.12))
    }
    private func setPageWithoutSaving(_ index: Int) {
        suppressPageSave = true
        pageIndex = min(max(0, index), max(0, MushafPages.all.count - 1))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            suppressPageSave = false
        }
    }
    private func pageTurned(to index: Int) {
        if suppressPageSave { suppressPageSave = false; return }
        guard MushafPages.all.indices.contains(index),
              let first = MushafPages.all[index].items.first else { return }
        suraNum = first.sura
        currentAya = first.aya
        saveLast(sura: first.sura, aya: first.aya)
    }
    /// ضغط الآية في الصفحة الكاملة يخيّر عمر: «علامة» أو
    /// «سماع الآية صوت»، ولا يحفظ ولا يشغّل شيئًا قبل اختياره.
    private func tapAya(sura n: Int, aya: Int) {
        withAnimation(.easeOut(duration: 0.2)) {
            ayaChoice = AyaChoice(sura: n, aya: aya)
        }
    }
    /// «علامة»: تحفظ موضعه على الآية المضغوطة نفسها
    /// (العلامة ومتابعة القراءة)، وترجع لها من زر العلامة.
    private func chooseBookmark(_ choice: AyaChoice) {
        ayaChoice = nil
        pendingSaveWork?.cancel(); pendingSaveWork = nil; pendingSave = nil
        suraNum = choice.sura
        bookmarkSura = choice.sura
        bookmarkAya = choice.aya
        saveLast(sura: choice.sura, aya: choice.aya)
        let page = MushafPages.pageIndex(sura: choice.sura,
                                         aya: choice.aya) + 1
        showToast(state.t("حُفظت العلامة: سورة \(suraName(choice.sura))، الآية \(arabicNum(choice.aya))، صفحة \(arabicNum(page))",
                          "Bookmark saved: Surah \(suraName(choice.sura)), ayah \(arabicNum(choice.aya)), page \(arabicNum(page))"))
    }
    /// «سماع الآية صوت»: تشغّل الآية وحدها كاملة من أولها،
    /// وتقف عند نهايتها وعند خروج التطبيق (وضع الآية الواحدة
    /// في AudioMushafPlayer كما هو)، بثًّا بلا تنزيل ولا تخمين.
    private func chooseListen(_ choice: AyaChoice) {
        ayaChoice = nil
        pendingSaveWork?.cancel(); pendingSaveWork = nil; pendingSave = nil
        suraNum = choice.sura
        saveLast(sura: choice.sura, aya: choice.aya)
        audio.play(sura: choice.sura, fromAya: choice.aya,
                   english: state.english)
    }
    /// نافذة الاختيار فوق الصفحة الكاملة: عنوانها السورة
    /// والآية المضغوطة، وزرّان كبيران «علامة» و«سماع الآية
    /// صوت» وإلغاء، والضغط خارجها يلغي دون حفظ ولا تشغيل.
    private func ayaChoiceDialog(_ choice: AyaChoice) -> some View {
        ZStack {
            Color.black.opacity(0.38)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.2)) {
                        ayaChoice = nil
                    }
                }
            VStack(spacing: 10) {
                Text(state.t("سورة \(suraName(choice.sura)) • الآية \(arabicNum(choice.aya))",
                             "Surah \(suraName(choice.sura)) • Ayah \(arabicNum(choice.aya))"))
                    .font(.system(size: fs(18), weight: .bold))
                    .foregroundColor(mText)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                Button { chooseBookmark(choice) } label: {
                    Text(state.t("🔖 علامة", "🔖 Bookmark"))
                        .font(.system(size: fs(17), weight: .bold))
                        .foregroundColor(Theme.inkOnGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(LinearGradient(
                            colors: [mAccent.opacity(0.96), Theme.goldDark],
                            startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(mAccent.opacity(0.65), lineWidth: 1))
                        .cornerRadius(14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.t("علامة", "Bookmark"))
                Button { chooseListen(choice) } label: {
                    Text(state.t("🎧 سماع الآية صوت",
                                 "🎧 Listen to the ayah"))
                        .font(.system(size: fs(17), weight: .bold))
                        .foregroundColor(mText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(mCard)
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(mAccent.opacity(0.65), lineWidth: 1))
                        .cornerRadius(14)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.t("سماع الآية صوت",
                                            "Listen to the ayah"))
                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        ayaChoice = nil
                    }
                } label: {
                    Text(state.t("إلغاء", "Cancel"))
                        .font(.system(size: fs(16)))
                        .foregroundColor(mMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .frame(maxWidth: 460)
            .background(mBg)
            .overlay(RoundedRectangle(cornerRadius: 20)
                .stroke(mStroke, lineWidth: 1))
            .cornerRadius(20)
            .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
            .padding(.horizontal, 20)
            .contentShape(Rectangle())
            .onTapGesture { }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity.combined(with: .scale(scale: 0.96)))
    }
    private var bookmarkIsCurrent: Bool {
        bookmarkSura == suraNum && bookmarkAya == currentAya
    }
    private func toggleBookmarkCurrent() {
        if bookmarkIsCurrent {
            bookmarkSura = 0; bookmarkAya = 0
            showToast(state.t("أُزيلت العلامة المرجعية", "Bookmark removed"))
        } else {
            bookmarkSura = suraNum; bookmarkAya = currentAya
            showToast(state.t("حُفظت العلامة: سورة \(suraName(suraNum))، الآية \(arabicNum(currentAya))، صفحة \(arabicNum(pageIndex + 1))",
                              "Bookmark saved: Surah \(suraName(suraNum)), ayah \(arabicNum(currentAya)), page \(arabicNum(pageIndex + 1))"))
        }
    }
    private func goToBookmarkPage() {
        let aya = clampedAya(sura: bookmarkSura, aya: bookmarkAya)
        suraNum = bookmarkSura
        currentAya = aya
        setPageWithoutSaving(
            MushafPages.pageIndex(sura: bookmarkSura, aya: aya))
    }

    /// زر صغير مدمج لشريط أدوات الصفحة حتى لا تزحم الأزرار
    /// الصفحة ولا تصغّرها وسط الشاشة.
    private func smallChip(_ title: String, gold: Bool) -> some View {
        Text(title)
            .font(.system(size: fs(13.5), weight: gold ? .bold : .regular))
            .foregroundColor(gold ? Theme.inkOnGold : mText)
            .lineLimit(1).minimumScaleFactor(0.65)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .padding(.horizontal, 6)
            .background(gold
                ? AnyShapeStyle(LinearGradient(colors: [mAccent.opacity(0.96), Theme.goldDark],
                                               startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(mCard))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .stroke(gold ? mAccent.opacity(0.65) : mStroke, lineWidth: 1))
            .cornerRadius(12)
    }

    /// صفحة المصحف كبيرة أصغر قليلًا من كامل الشاشة (طلب
    /// عمر): مكان واضح للخيارات فوقها (السور، شكل العرض،
    /// الخط، العلامة) وتحتها (الصفحة السابقة/التالية ورقم
    /// الصفحة)، والصفحة بينهما بهوامش صغيرة متناسقة بلا
    /// بطاقة صغيرة وسط الشاشة وبلا فراغات كبيرة.
    private var pagesBody: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Button { dismiss() } label: {
                        smallChip(state.t("☰ السور", "☰ Surahs"), gold: false)
                    }
                    .buttonStyle(.plain)
                    .frame(width: isPadDevice ? 120 : 84)
                    VStack(spacing: 0) {
                        Text(state.t("سورة \(suraName(suraNum))",
                                     "Surah \(suraName(suraNum))"))
                            .font(.system(size: fs(19), weight: .bold))
                            .foregroundColor(mText)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(state.t("الجزء \(arabicNum(MushafPages.juz(sura: suraNum, aya: currentAya))) • صفحة \(arabicNum(pageIndex + 1)) من \(arabicNum(MushafPages.all.count))",
                                     "Juz \(arabicNum(MushafPages.juz(sura: suraNum, aya: currentAya))) • Page \(arabicNum(pageIndex + 1)) of \(arabicNum(MushafPages.all.count))"))
                            .font(.system(size: fs(11.5))).foregroundColor(mMuted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    if bookmarkSura >= 1 && bookmarkSura <= 114
                        && bookmarkAya >= 1 && !bookmarkIsCurrent {
                        Button { goToBookmarkPage() } label: {
                            smallChip(state.t("🔖 \(suraName(bookmarkSura)) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))",
                                              "🔖 \(suraName(bookmarkSura)) \(arabicNum(clampedAya(sura: bookmarkSura, aya: bookmarkAya)))"),
                                      gold: false)
                        }
                        .buttonStyle(.plain)
                        .frame(width: isPadDevice ? 170 : 104)
                    }
                    Button { night.toggle() } label: {
                        smallChip(night ? "☀️" : "🌙", gold: false)
                    }
                    .buttonStyle(.plain).frame(width: 48)
                }
                .padding(.horizontal, 12).padding(.top, 10)
                HStack(spacing: 6) {
                    Button { displayMode = "pages" } label: {
                        smallChip(state.t("📖 صفحات كاملة", "📖 Full pages"),
                                  gold: true)
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    Button { displayMode = "ayah" } label: {
                        smallChip(state.t("كل آية لحالها", "Ayah by ayah"),
                                  gold: false)
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    Button {
                        if isPadDevice {
                            padFont = min(48, max(24, padFontSize - 2))
                        } else {
                            fontSize = max(18, min(42, fontSize - 2))
                        }
                    } label: {
                        smallChip("−", gold: false)
                    }
                    .buttonStyle(.plain).frame(width: isPadDevice ? 64 : 42)
                    .accessibilityLabel(state.t("تصغير الخط", "Smaller font"))
                    Text("\(Int(pageFontSize))")
                        .font(.system(size: fs(14), weight: .bold))
                        .foregroundColor(mMuted)
                        .frame(width: 32)
                    Button {
                        if isPadDevice {
                            padFont = min(48, max(24, padFontSize + 2))
                        } else {
                            fontSize = max(18, min(42, fontSize + 2))
                        }
                    } label: {
                        smallChip("+", gold: false)
                    }
                    .buttonStyle(.plain).frame(width: isPadDevice ? 64 : 42)
                    .accessibilityLabel(state.t("تكبير الخط", "Larger font"))
                    Button { toggleBookmarkCurrent() } label: {
                        smallChip(bookmarkIsCurrent
                                  ? state.t("🔖 محفوظة", "🔖 Saved")
                                  : state.t("🔖 علامة", "🔖 Mark"),
                                  gold: bookmarkIsCurrent)
                    }
                    .buttonStyle(.plain).frame(width: isPadDevice ? 110 : 72)
                }
                .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 10)
                ZStack(alignment: .top) {
                    if isPadDevice {
                        TabView(selection: Binding(
                            get: { pageIndex / 2 },
                            set: { pageIndex = $0 * 2 })) {
                            ForEach(0..<((MushafPages.all.count + 1) / 2),
                                    id: \.self) { spread in
                                fullSpreadView(spread).tag(spread)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .environment(\.layoutDirection, .rightToLeft)
                        .onChange(of: pageIndex) { pageTurned(to: $0) }
                    } else {
                        TabView(selection: $pageIndex) {
                            ForEach(MushafPages.all) { page in
                                fullPageView(page).tag(page.number - 1)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .environment(\.layoutDirection, .rightToLeft)
                        .onChange(of: pageIndex) { pageTurned(to: $0) }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, isPadDevice ? 16 : 12)
                // خيارات أسفل الصفحة في مكانها الواضح: السابقة،
                // رقم الصفحة، التالية، فوق الشريط السفلي العائم
                HStack {
                Button {
                    let step = isPadDevice ? 2 : 1
                    if pageIndex >= step { pageIndex -= step }
                } label: {
                    smallChip(state.t("الصفحة السابقة", "Previous page"),
                              gold: false)
                }
                .buttonStyle(.plain).frame(width: isPadDevice ? 150 : 118)
                .opacity(pageIndex > 0 ? 1 : 0.45)
                Text(state.t("صفحة \(arabicNum(pageIndex + 1)) من \(arabicNum(MushafPages.all.count))",
                             "Page \(arabicNum(pageIndex + 1)) of \(arabicNum(MushafPages.all.count))"))
                    .font(.system(size: fs(13.5), weight: .bold))
                    .foregroundColor(mMuted)
                    .lineLimit(1).minimumScaleFactor(0.65)
                    .frame(maxWidth: .infinity)
                Button {
                    let step = isPadDevice ? 2 : 1
                    if pageIndex + step < MushafPages.all.count {
                        pageIndex += step
                    }
                } label: {
                    smallChip(state.t("الصفحة التالية", "Next page"),
                              gold: false)
                }
                .buttonStyle(.plain).frame(width: isPadDevice ? 150 : 118)
                .opacity(pageIndex + 1 < MushafPages.all.count ? 1 : 0.45)
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 104)
            }
            if audio.currentSura >= 1 {
                HStack(spacing: 14) {
                    Text(state.t("🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • الآية \(arabicNum(audio.currentAya))" : "")",
                                 "🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • ayah \(arabicNum(audio.currentAya))" : "")"))
                        .font(.system(size: fs(15), weight: .bold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Button { audio.toggle(english: state.english) } label: {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 40)).foregroundColor(Theme.gold)
                    }
                    .accessibilityLabel(audio.isPlaying
                        ? state.t("إيقاف مؤقت", "Pause") : state.t("تشغيل", "Play"))
                    Button { audio.stop(english: state.english) } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 34)).foregroundColor(Theme.gold)
                    }
                    .accessibilityLabel(state.t("إيقاف", "Stop"))
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Theme.bar.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 18)
                    .stroke(Theme.gold, lineWidth: 1))
                .cornerRadius(18)
                .frame(maxWidth: isPadDevice ? 720 : .infinity)
                .padding(.horizontal, 14).padding(.bottom, 154)
            }
            if let toast {
                Text(toast)
                    .font(.system(size: fs(14))).foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.82))
                    .cornerRadius(20)
                    .padding(.bottom, 154)
                    .transition(.opacity)
            }
            if let ayaChoice {
                ayaChoiceDialog(ayaChoice)
            }
        }
        .background(mBg)
        .navigationBarHidden(true)
        .animation(.easeOut(duration: 0.2), value: ayaChoice)
        .onAppear {
            // الفتح والتبديل من «كل آية لحالها» يرجعان لنفس
            // صفحة الموضع الحالي دون مسح متابعة القراءة
            didInitialJump = true
            setPageWithoutSaving(
                MushafPages.pageIndex(sura: suraNum, aya: currentAya))
        }
        .onDisappear {
            ayaChoice = nil
            flushPendingSave()
        }
    }

    /// انتشار آيباد: الصفحة اليمنى أولًا ثم اليسرى، بالنص
    /// المتصل نفسه، وبينهما ظل الكعب.
    private func fullSpreadView(_ spread: Int) -> some View {
        let right = spread * 2
        let left = right + 1
        return HStack(spacing: 0) {
            if MushafPages.all.indices.contains(right) {
                fullPageView(MushafPages.all[right])
            }
            Rectangle()
                .fill(LinearGradient(colors: [mStroke.opacity(0.0),
                                              mStroke.opacity(0.55),
                                              mStroke.opacity(0.0)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 8)
            if MushafPages.all.indices.contains(left) {
                fullPageView(MushafPages.all[left])
            } else {
                Rectangle()
                    .fill(mCard)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// صفحة كبيرة مثل مصحف المدينة أصغر قليلًا من كامل
    /// الشاشة حتى يبقى مكان واضح للخيارات حولها: ترويسة
    /// صغيرة (سورة/جزء) وآيات متصلة بخط كبير. النص يمرّر
    /// عموديًا داخل الصفحة عند أكبر خط فلا يُقصّ ولا
    /// يتداخل، والسحب الأفقي لقلبها.
    private func fullPageView(_ page: MushafPage) -> some View {
        let size = pageFontSize
        let first = page.items.first
        let last = page.items.last
        let juz = first.map { MushafPages.juz(sura: $0.sura, aya: $0.aya) } ?? 1
        // تجميع آيات الصفحة بحسب السورة مع الحفاظ على الترتيب
        var groups: [(sura: Int, ayas: [Int])] = []
        for item in page.items {
            if groups.last?.sura == item.sura {
                groups[groups.count - 1].ayas.append(item.aya)
            } else {
                groups.append((sura: item.sura, ayas: [item.aya]))
            }
        }
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(first.map {
                    last != nil && last!.sura != $0.sura
                        ? state.t("سورة \(suraName($0.sura)) – \(suraName(last!.sura))",
                                  "Surah \(suraName($0.sura)) – \(suraName(last!.sura))")
                        : state.t("سورة \(suraName($0.sura))",
                                  "Surah \(suraName($0.sura))")
                } ?? "")
                    .font(.system(size: fs(14), weight: .bold))
                    .foregroundColor(mAccent).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text(state.t("الجزء \(arabicNum(juz))",
                             "Juz \(arabicNum(juz))"))
                    .font(.system(size: fs(12.5), weight: .bold))
                    .foregroundColor(mMuted).lineLimit(1)
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 3)
            Divider().background(mStroke).padding(.horizontal, 16)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                        if group.ayas.first == 1 {
                            VStack(spacing: 2) {
                                Text(state.t("سورة \(suraName(group.sura))",
                                             "Surah \(suraName(group.sura))"))
                                    .font(.system(size: fs(21), weight: .bold))
                                    .foregroundColor(mAccent)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(mAccent.opacity(0.12))
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(mAccent.opacity(0.7), lineWidth: 1))
                                    .cornerRadius(10)
                                if group.sura != 1 && group.sura != 9 {
                                    Text(QuranData.basmala)
                                        .font(mushafFont(size))
                                        .foregroundColor(mText)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity)
                                        .padding(.top, 2)
                                }
                            }
                        }
                        Text(continuousText(sura: group.sura,
                                            ayas: group.ayas, size: size))
                            .lineSpacing(size * 0.45)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .tint(mText)
                            .environment(\.openURL, OpenURLAction { url in
                                guard url.scheme == "mushafaya",
                                      let host = url.host,
                                      let n = Int(host),
                                      let aya = Int(url.lastPathComponent)
                                else { return .systemAction }
                                tapAya(sura: n, aya: aya)
                                return .handled
                            })
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(mCard)
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(mAccent.opacity(0.55), lineWidth: 1.2))
        .cornerRadius(16)
    }

    /// نص آيات متصل حرفيًا كما هو، كل آية رابط ضغط يفتح
    /// اختيار «علامة / سماع الآية صوت»، ورقمها داخل علامة ۝
    /// بلون التمييز. الآية المضغوطة مظللة أثناء الاختيار،
    /// والعلامة المرجعية مظللة، والمشغّلة مظللة بلون آخر.
    private func continuousText(sura n: Int, ayas: [Int],
                                size: Double) -> AttributedString {
        var out = AttributedString()
        let verses = QuranData.verses[n] ?? []
        for aya in ayas where verses.indices.contains(aya - 1) {
            let isPlaying = audio.currentSura == n
                && audio.currentAya == aya && audio.isPlaying
            let isBookmark = bookmarkSura == n && bookmarkAya == aya
            let isChosen = ayaChoice?.sura == n && ayaChoice?.aya == aya
            var run = AttributedString(verses[aya - 1])
            run.font = mushafFont(size)
            run.foregroundColor = mText
            if isChosen {
                run.backgroundColor = mAccent.opacity(0.45)
            } else if isPlaying {
                run.backgroundColor = Theme.soft.opacity(0.65)
            } else if isBookmark {
                run.backgroundColor = mAccent.opacity(0.30)
            }
            run.link = URL(string: "mushafaya://\(n)/\(aya)")
            out += run
            var marker = AttributedString(" ۝\(arabicNum(aya)) ")
            marker.font = mushafFont(size * 0.72)
            marker.foregroundColor = mAccent
            if isChosen {
                marker.backgroundColor = mAccent.opacity(0.45)
            } else if isPlaying {
                marker.backgroundColor = Theme.soft.opacity(0.65)
            } else if isBookmark {
                marker.backgroundColor = mAccent.opacity(0.30)
            }
            marker.link = URL(string: "mushafaya://\(n)/\(aya)")
            out += marker
        }
        return out
    }

    // MARK: - آيباد/شاشة كبيرة: صفحتان متجاورتان كالمصحف المفتوح
    // بالعرض خصوصًا تملأ الصفحتان الشاشة: اليمنى أولًا ثم اليسرى،
    // وقائمة السور تُفتح عند الحاجة فقط فلا تزاحمهما أبدًا.
    @State private var spreadIndex = 0
    @State private var showSuraList = false
    @State private var suppressSpreadSave = false
    /// خط صفحات الآيباد وحده، يُحفظ؛ صفر = لم يُضبط بعد فيُؤخذ
    /// كبيرًا من خط المصحف الحالي دون مساس باختيار سابق.
    @AppStorage("mushafPadFont") private var padFont = 0.0

    private var padFontSize: Double {
        padFont > 0 ? min(48, max(24, padFont)) : max(34, fontSize + 8)
    }

    /// تقسيم آيات السورة صفحاتٍ بحجم نص يناسب الخط، بلا تغيير حرف.
    private var pages: [[Int]] {
        let verses = QuranData.verses[sura.n] ?? []
        let scale = 34.0 / padFontSize
        let capacity = max(380, Int(1050.0 * scale * scale))
        var result: [[Int]] = []
        var current: [Int] = []
        var chars = 0
        for (i, v) in verses.enumerated() {
            let len = v.count + 8
            if !current.isEmpty && chars + len > capacity {
                result.append(current); current = []; chars = 0
            }
            current.append(i + 1); chars += len
        }
        if !current.isEmpty { result.append(current) }
        return result.isEmpty ? [[]] : result
    }
    /// كل انتشار صفحتان: اليمنى زوجية الترتيب واليسرى التي بعدها.
    private var spreadCount: Int { (pages.count + 1) / 2 }
    private func spreadOf(aya: Int) -> Int {
        let page = pages.firstIndex { $0.contains(aya) } ?? 0
        return page / 2
    }
    private func firstAya(ofSpread spread: Int) -> Int? {
        let page = spread * 2
        guard pages.indices.contains(page) else { return nil }
        return pages[page].first
    }

    /// انتقال برمجي (فتح/خط/علامة) لا يحفظ موضعًا جديدًا؛
    /// والعلم يُصفَّر وحده إن لم يتغير الانتشار فلا يبتلع قلبًا بعده.
    private func setSpreadWithoutSaving(_ spread: Int) {
        suppressSpreadSave = true
        spreadIndex = spread
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            suppressSpreadSave = false
        }
    }

    private var largeBody: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                // شريط واحد خفيف: السور، العنوان، الخط، الليلي
                HStack(spacing: 8) {
                    Button { showSuraList = true } label: {
                        chip(state.t("☰ السور", "☰ Surahs"), gold: false)
                    }
                    .buttonStyle(.plain).frame(width: 130)
                    VStack(spacing: 1) {
                        Text(state.t("سورة \(suraName(sura.n))",
                                     "Surah \(suraName(sura.n))"))
                            .font(.system(size: fs(24), weight: .bold)).foregroundColor(mText)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(meta(sura))
                            .font(.system(size: fs(13))).foregroundColor(mMuted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    if bookmarkSura >= 1 && bookmarkSura <= 114 && bookmarkAya >= 1 {
                        Button {
                            suraNum = bookmarkSura
                            currentAya = clampedAya(sura: bookmarkSura, aya: bookmarkAya)
                            setSpreadWithoutSaving(spreadOf(aya: currentAya))
                            saveLast(sura: bookmarkSura, aya: currentAya)
                        } label: {
                            chip("🔖", gold: false)
                        }
                        .buttonStyle(.plain).frame(width: 56)
                        .accessibilityLabel(state.t("العلامة", "Bookmark"))
                    }
                    Button { changePadFont(-2) } label: {
                        chip(state.t("الخط −", "Font −"), gold: false)
                    }
                    .buttonStyle(.plain).frame(width: 104)
                    Text("\(Int(padFontSize))")
                        .font(.system(size: fs(15), weight: .bold)).foregroundColor(mMuted)
                        .frame(width: 36)
                    Button { changePadFont(2) } label: {
                        chip(state.t("الخط +", "Font +"), gold: false)
                    }
                    .buttonStyle(.plain).frame(width: 104)
                    Button { night.toggle() } label: {
                        chip(night ? "☀️" : "🌙", gold: false)
                    }
                    .buttonStyle(.plain).frame(width: 56)
                }
                .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
                displayModeToggle
                    .padding(.horizontal, 16).padding(.bottom, 6)
                // الصفحتان تملآن ما بقي من الشاشة، والقلب بالسحب
                TabView(selection: $spreadIndex) {
                    ForEach(0..<spreadCount, id: \.self) { spread in
                        spreadView(spread).tag(spread)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .environment(\.layoutDirection, .rightToLeft)
                .onChange(of: spreadIndex) { spread in
                    if suppressSpreadSave {
                        suppressSpreadSave = false
                        return
                    }
                    guard let first = firstAya(ofSpread: spread) else { return }
                    currentAya = first
                    saveLast(sura: sura.n, aya: first)
                }
                HStack(spacing: 8) {
                    Button {
                        if spreadIndex > 0 { spreadIndex -= 1 }
                    } label: {
                        chip(state.t("الصفحتان السابقتان", "Previous pages"), gold: false)
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    .opacity(spreadIndex > 0 ? 1 : 0.5)
                    Text(spreadLabel)
                        .font(.system(size: fs(15), weight: .bold)).foregroundColor(mMuted)
                        .frame(width: 230)
                    Button {
                        if spreadIndex < spreadCount - 1 { spreadIndex += 1 }
                    } label: {
                        chip(state.t("الصفحتان التاليتان", "Next pages"), gold: false)
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    .opacity(spreadIndex < spreadCount - 1 ? 1 : 0.5)
                }
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 100)
            }
            if audio.currentSura == sura.n {
                HStack(spacing: 14) {
                    Text(state.t("🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • الآية \(arabicNum(audio.currentAya))" : "")",
                                 "🎧 \(audio.reciter.nameAr)\(audio.currentAya >= 1 ? " • ayah \(arabicNum(audio.currentAya))" : "")"))
                        .font(.system(size: fs(15), weight: .bold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Button { audio.toggle(english: state.english) } label: {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 40)).foregroundColor(Theme.gold)
                    }
                    .accessibilityLabel(audio.isPlaying
                        ? state.t("إيقاف مؤقت", "Pause") : state.t("تشغيل", "Play"))
                    Button { audio.stop(english: state.english) } label: {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 34)).foregroundColor(Theme.gold)
                    }
                    .accessibilityLabel(state.t("إيقاف", "Stop"))
                }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(Theme.bar.opacity(0.97))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.gold, lineWidth: 1))
                .cornerRadius(18)
                .frame(maxWidth: 720)
                .padding(.horizontal, 14).padding(.bottom, 168)
            }
            if let toast {
                Text(toast)
                    .font(.system(size: fs(14))).foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.82))
                    .cornerRadius(20)
                    .padding(.bottom, 152)
                    .transition(.opacity)
            }
        }
        .background(mBg)
        .navigationBarHidden(true)
        .sheet(isPresented: $showSuraList) { suraListSheet }
        .onAppear {
            guard !didInitialJump else {
                setSpreadWithoutSaving(spreadOf(aya: currentAya))
                return
            }
            didInitialJump = true
            currentAya = clampedAya(sura: sura.n, aya: initialAya)
            setSpreadWithoutSaving(spreadOf(aya: currentAya))
        }
    }

    private var spreadLabel: String {
        let right = spreadIndex * 2 + 1
        let left = min(right + 1, pages.count)
        if right == left {
            return state.t("صفحة \(arabicNum(right)) من \(arabicNum(pages.count))",
                           "Page \(arabicNum(right)) of \(arabicNum(pages.count))")
        }
        return state.t("صفحتا \(arabicNum(right))–\(arabicNum(left)) من \(arabicNum(pages.count))",
                       "Pages \(arabicNum(right))–\(arabicNum(left)) of \(arabicNum(pages.count))")
    }

    private func changePadFont(_ delta: Double) {
        let aya = currentAya
        padFont = min(48, max(24, padFontSize + delta))
        // إعادة التقسيم بالخط الجديد تبقيك عند نفس الآية
        setSpreadWithoutSaving(spreadOf(aya: aya))
    }

    /// انتشار المصحف المفتوح: اليمنى أولًا (تظهر يمينًا في RTL)
    /// ثم اليسرى، وبينهما ظل الكعب، وإطار نظيف حول الصفحتين.
    private func spreadView(_ spread: Int) -> some View {
        let rightPage = spread * 2
        let leftPage = rightPage + 1
        return HStack(spacing: 0) {
            pageView(page: rightPage)
            Rectangle()
                .fill(LinearGradient(colors: [mStroke.opacity(0.0),
                                              mStroke.opacity(0.55),
                                              mStroke.opacity(0.0)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 8)
            if pages.indices.contains(leftPage) {
                pageView(page: leftPage)
            } else {
                // آخر صفحة فردية: ورقة خالية نظيفة بجانبها
                Rectangle()
                    .fill(mCard)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func pageView(page: Int) -> some View {
        let ayas = pages.indices.contains(page) ? pages[page] : []
        let verses = QuranData.verses[sura.n] ?? []
        let size = padFontSize
        return VStack(spacing: 0) {
            // ترويسة الصفحة: اسم السورة ومدى آياتها
            HStack(spacing: 8) {
                Text(state.t("سورة \(suraName(sura.n))", "Surah \(suraName(sura.n))"))
                    .font(.system(size: fs(15), weight: .bold)).foregroundColor(mAccent)
                    .lineLimit(1)
                Spacer()
                if let first = ayas.first, let last = ayas.last {
                    Text(state.t("الآيات \(arabicNum(first))–\(arabicNum(last))",
                                 "Ayahs \(arabicNum(first))–\(arabicNum(last))"))
                        .font(.system(size: fs(13))).foregroundColor(mMuted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 4)
            Divider().background(mStroke).padding(.horizontal, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if page == 0 {
                        VStack(spacing: 2) {
                            Text(state.t("سورة \(suraName(sura.n))",
                                         "Surah \(suraName(sura.n))"))
                                .font(.system(size: fs(26), weight: .bold)).foregroundColor(mAccent)
                                .multilineTextAlignment(.center)
                            if sura.n != 1 && sura.n != 9 {
                                Text(QuranData.basmala)
                                    .font(mushafFont(size)).foregroundColor(mText)
                                    .multilineTextAlignment(.center)
                                    .padding(.top, 6)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(ayas, id: \.self) { aya in
                        if verses.indices.contains(aya - 1) {
                            HStack(alignment: .top, spacing: 6) {
                                Button {
                                    if bookmarkSura == sura.n && bookmarkAya == aya {
                                        bookmarkSura = 0; bookmarkAya = 0
                                        showToast(state.t("أُزيلت العلامة المرجعية", "Bookmark removed"))
                                    } else {
                                        bookmarkSura = sura.n; bookmarkAya = aya
                                        showToast(state.t("حُفظت العلامة: سورة \(suraName(sura.n))، الآية \(arabicNum(aya))",
                                                          "Bookmark saved: Surah \(suraName(sura.n)), ayah \(arabicNum(aya))"))
                                    }
                                } label: {
                                    Text(bookmarkSura == sura.n && bookmarkAya == aya ? "🔖" : "🏷️")
                                        .font(.system(size: fs(14)))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(state.t("علامة الآية \(arabicNum(aya))",
                                                            "Bookmark ayah \(arabicNum(aya))"))
                                Text(verseWithMarker(verses[aya - 1], aya: aya,
                                                     accent: mAccent, size: size))
                                    .font(mushafFont(size))
                                    .foregroundColor(mText)
                                    .lineSpacing(size * 0.72)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 8).padding(.vertical, 5)
                                    .background(audio.currentSura == sura.n
                                                && audio.currentAya == aya && audio.isPlaying
                                                ? Theme.soft.opacity(0.55) : Color.clear)
                                    .cornerRadius(10)
                                    .onTapGesture {
                                        // الآية وحدها بصوت القارئ المختار،
                                        // وتقف عند آخرها (AudioMushaf)
                                        saveLast(sura: sura.n, aya: aya)
                                        if audio.currentSura == sura.n
                                            && audio.currentAya == aya && audio.isPlaying {
                                            audio.toggle(english: state.english)
                                        } else {
                                            audio.play(sura: sura.n, fromAya: aya,
                                                       english: state.english)
                                        }
                                    }
                            }
                            .environment(\.layoutDirection, .rightToLeft)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(arabicNum(page + 1))
                .font(.system(size: fs(14), weight: .bold)).foregroundColor(mMuted)
                .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(mCard.opacity(0.5))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(mAccent.opacity(0.75), lineWidth: 1.5))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(mStroke, lineWidth: 1).padding(5))
        .cornerRadius(6)
    }

    /// قائمة السور عند الحاجة فقط: شبكة مرتبة بأسماء كاملة
    /// لا تُقصّ، وتختفي فور الاختيار فتعود الصفحتان وحدهما.
    private var suraListSheet: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(state.t("السور", "Surahs"))
                    .font(.system(size: fs(22), weight: .bold)).foregroundColor(mText)
                Spacer()
                Button { showSuraList = false } label: {
                    chip(state.t("إغلاق", "Close"), gold: false)
                }
                .buttonStyle(.plain).frame(width: 110)
            }
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10)],
                          spacing: 10) {
                    ForEach(QuranData.suras) { item in
                        Button {
                            // فتح سورة لا يمسح «متابعة القراءة»
                            suraNum = item.n
                            currentAya = 1
                            setSpreadWithoutSaving(0)
                            showSuraList = false
                        } label: {
                            HStack(spacing: 10) {
                                Text(arabicNum(item.n))
                                    .font(.system(size: fs(15), weight: .bold))
                                    .foregroundColor(item.n == sura.n ? Theme.inkOnGold : mMuted)
                                    .frame(minWidth: 44)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(state.t("سورة \(suraName(item.n))",
                                                 "Surah \(suraName(item.n))"))
                                        .font(.system(size: fs(18),
                                                      weight: item.n == sura.n ? .bold : .regular))
                                        .foregroundColor(mText)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(state.t("\(arabicNum(item.ayas)) آية",
                                                 "\(arabicNum(item.ayas)) ayahs"))
                                        .font(.system(size: fs(13))).foregroundColor(mMuted)
                                }
                                Spacer()
                                if lastSura == item.n {
                                    Text("▶").font(.system(size: fs(14), weight: .bold))
                                        .foregroundColor(mAccent)
                                }
                                if bookmarkSura == item.n {
                                    Text("🔖").font(.system(size: fs(14)))
                                }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(item.n == sura.n
                                ? AnyShapeStyle(LinearGradient(
                                    colors: [mAccent.opacity(0.96), Theme.goldDark],
                                    startPoint: .top, endPoint: .bottom))
                                : AnyShapeStyle(mCard))
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(item.n == sura.n ? mAccent : mStroke, lineWidth: 1))
                            .cornerRadius(14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
        }
        .background(mBg)
        .environment(\.layoutDirection, state.english ? .leftToRight : .rightToLeft)
    }

    private func goTo(sura n: Int, aya: Int, proxy: ScrollViewProxy) {
        // احفظ آخر تمرير في السورة الحالية قبل الانتقال،
        // والانتقال نفسه لا يمسح موضع المتابعة كما أندرويد
        flushPendingSave()
        suppressSaveUntil = Date().addingTimeInterval(1.0)
        suraNum = n
        currentAya = clampedAya(sura: n, aya: aya)
        jumpToAya(sura: n, aya: currentAya, proxy: proxy)
    }

    private func changeFont(_ delta: Double, proxy: ScrollViewProxy) {
        flushPendingSave()
        fontSize = max(18, min(42, fontSize + delta))
        // تغيير الخط يعيد التخطيط؛ ارجع لنفس الآية ولا تحفظ
        // آية مختلفة بسبب إزاحة التمرير كما أندرويد
        suppressSaveUntil = Date().addingTimeInterval(1.0)
        jumpToAya(sura: sura.n, aya: currentAya, proxy: proxy)
    }

    /// تمرير فوري بلا حركة إلى بطاقة الآية نفسها حتى تكون أول
    /// ما يظهر. يُعاد على دفعات قصيرة لأن تخطيط بطاقات سورة
    /// طويلة وحركة الانتقال قد يبتلعان أول محاولة تمرير.
    private func jumpToAya(sura n: Int, aya: Int, proxy: ScrollViewProxy) {
        jumpWorks.forEach { $0.cancel() }
        jumpWorks = []
        let target = aya <= 1 ? "mushaf-top-\(n)" : "aya-\(n)-\(aya)"
        for delay in [0.0, 0.35, 0.8] {
            let work = DispatchWorkItem {
                var tx = Transaction()
                tx.disablesAnimations = true
                withTransaction(tx) {
                    proxy.scrollTo(target, anchor: .top)
                }
            }
            jumpWorks.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    }

    /// حفظ آخر موضع عند التمرير (أول آية ظاهرة) كما أندرويد.
    private func saveScrollPosition(_ frames: [Int: CGFloat]) {
        let now = Date()
        guard now > suppressSaveUntil else { return }
        let top = frames.filter { $0.value <= 40 }
            .max { $0.value < $1.value }
        guard let top, top.key >= 1 else { return }
        let aya = clampedAya(sura: sura.n, aya: top.key)
        currentAya = aya
        if lastSura == sura.n && lastAya == aya {
            pendingSaveWork?.cancel(); pendingSaveWork = nil; pendingSave = nil
            return
        }
        let elapsed = now.timeIntervalSince(lastScrollSaveAt)
        if elapsed > 0.8 {
            pendingSaveWork?.cancel(); pendingSaveWork = nil; pendingSave = nil
            lastScrollSaveAt = now
            saveLast(sura: sura.n, aya: aya)
        } else {
            // حفظ أخير مؤجل: آخر تمرير سريع ثم توقف لا يضيع
            pendingSave = (sura: sura.n, aya: aya)
            pendingSaveWork?.cancel()
            let work = DispatchWorkItem { flushPendingSave() }
            pendingSaveWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.85 - elapsed),
                                          execute: work)
        }
    }

    private func ayaCard(i: Int, verse: String) -> some View {
        let aya = i + 1
        let isBookmark = bookmarkSura == sura.n && bookmarkAya == aya
        let isLast = lastSura == sura.n && lastAya == aya
        let isPlayingAya = audio.currentSura == sura.n
            && audio.currentAya == aya && audio.isPlaying
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(state.t("الآية \(arabicNum(aya))\(isPlayingAya ? "  🎧" : "")\(isLast ? "  ▶ آخر موضع" : "")",
                             "Ayah \(arabicNum(aya))\(isPlayingAya ? "  🎧" : "")\(isLast ? "  ▶ Last position" : "")"))
                    .font(.system(size: fs(13), weight: .bold)).foregroundColor(mMuted)
                Spacer()
                Button {
                    if isBookmark {
                        bookmarkSura = 0
                        bookmarkAya = 0
                        showToast(state.t("أُزيلت العلامة المرجعية", "Bookmark removed"))
                    } else {
                        bookmarkSura = sura.n
                        bookmarkAya = aya
                        showToast(state.t("حُفظت العلامة: سورة \(suraName(sura.n))، الآية \(arabicNum(aya))",
                                          "Bookmark saved: Surah \(suraName(sura.n)), ayah \(arabicNum(aya))"))
                    }
                } label: {
                    Text(isBookmark ? state.t("🔖 محفوظة", "🔖 Bookmarked")
                                    : state.t("🔖 علامة", "🔖 Bookmark"))
                        .font(.system(size: fs(12), weight: isBookmark ? .bold : .regular))
                        .foregroundColor(isBookmark ? Theme.inkOnGold : mText)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(isBookmark
                            ? AnyShapeStyle(LinearGradient(
                                colors: [mAccent.opacity(0.96), Theme.goldDark],
                                startPoint: .top, endPoint: .bottom))
                            : AnyShapeStyle(mCard))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(isBookmark ? mAccent.opacity(0.65) : mStroke, lineWidth: 1))
                        .cornerRadius(14)
                }
                .buttonStyle(.plain)
            }
            Text(verseWithMarker(verse, aya: aya, accent: mAccent, size: fontSize))
                .font(mushafFont(fontSize))
                .foregroundColor(mText)
                .lineSpacing(fontSize * 0.75)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 12)
        .background(isPlayingAya ? Theme.soft : mCard)
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(isPlayingAya || isBookmark || isLast ? mAccent : mStroke,
                    lineWidth: isPlayingAya ? 2 : 1))
        .cornerRadius(16)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .environment(\.layoutDirection, .rightToLeft)
        .background(GeometryReader { geo in
            Color.clear.preference(
                key: AyaFrameKey.self,
                value: [aya: geo.frame(in: .named("mushafScroll")).minY])
        })
        .onTapGesture {
            pendingSaveWork?.cancel(); pendingSaveWork = nil; pendingSave = nil
            saveLast(sura: sura.n, aya: aya)
            // الضغط يشغّل الآية بصوت القارئ المختار من وقتها
            // (توقيتات MP3Quran)؛ لا صوت يبدأ وحده أبدًا
            if audio.currentSura == sura.n && audio.currentAya == aya
                && audio.isPlaying {
                audio.toggle(english: state.english)
            } else {
                audio.play(sura: sura.n, fromAya: aya, english: state.english)
            }
        }
    }

    private func chip(_ title: String, gold: Bool) -> some View {
        Text(title)
            .font(.system(size: fs(14), weight: gold ? .bold : .regular))
            .foregroundColor(gold ? Theme.inkOnGold : mText)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(gold
                ? AnyShapeStyle(LinearGradient(colors: [mAccent.opacity(0.96), Theme.goldDark],
                                               startPoint: .top, endPoint: .bottom))
                : AnyShapeStyle(mCard))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .stroke(gold ? mAccent.opacity(0.65) : mStroke, lineWidth: 1))
            .cornerRadius(14)
    }
}

// MARK: - الأقسام (شبكة بطاقات أندرويد نفسها)
struct SectionsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        if isPadDevice { padBody } else { phoneBody }
    }

    /// آيباد/شاشة كبيرة طولًا وعرضًا: شبكة بطاقات كلها بنفس
    /// الحجم والشكل، أيقونة بنفس الحجم والمكان، والاسم كامل
    /// بثلاثة أسطر محجوزة بلا قصّ، وارتفاع البطاقة يتمدد
    /// ليملأ الشاشة بدل الفراغ الميت أسفلها.
    private var padBody: some View {
        NavigationStack {
            GeometryReader { geo in
                let items = sectionItems()
                // صفوف صريحة بعرض محسوب من الشاشة نفسها فلا
                // تخرج بطاقة عن الطرف أبدًا (بطاقات الفتاوى
                // آخرها داخل الشبكة)، وارتفاع البطاقة يملأ
                // الشاشة بلا فراغ ميت، ويتمرر عند كبر الخط
                // أو صغر النافذة. الأعمدة بالعرض الفعلي وحده (طول/عرض/تقسيم
                // شاشة): لا بطاقة أضيق من أن تحمل أطول اسم
                // كاملًا، ولا عمودان ممتدان على شاشة عريضة.
                let columns = geo.size.width >= 1240 ? 5
                    : geo.size.width >= 1000 ? 4
                    : geo.size.width >= 700 ? 3
                    : geo.size.width >= 460 ? 2 : 1
                let rows = max(1, (items.count + columns - 1) / columns)
                let headerH = fs(28) * 1.45 + fs(13) * 1.5 + 24
                let bottomH: CGFloat = 104
                let spacing: CGFloat = 12
                let fillH = (geo.size.height - headerH - bottomH
                             - spacing * CGFloat(rows - 1)) / CGFloat(rows)
                // أدنى ارتفاع يحمل العنوان بثلاثة أسطر محجوزة
                // والسطر الثاني كاملين مهما كبر خط التطبيق؛
                // فوقه تتمدد البطاقات بالتساوي لتملأ الشاشة.
                let minCardH = fs(13.5) * 4.55 + fs(11.5) * 1.55 + 8
                let cardH = max(minCardH, fillH)
                let cardW = (geo.size.width - 32
                             - spacing * CGFloat(columns - 1)) / CGFloat(columns)
                ScrollView {
                    VStack(spacing: 0) {
                        Text(state.t("الأقسام", "Sections"))
                            .font(.system(size: fs(28), weight: .bold)).foregroundColor(Theme.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 2)
                        Text(state.t("أذكار وأدعية وأقسام التطبيق كلها هنا",
                                     "All adhkar, duas and sections are here"))
                            .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.bottom, 12)
                        VStack(spacing: spacing) {
                            ForEach(Array(stride(from: 0, to: items.count,
                                                 by: columns)), id: \.self) { r in
                                HStack(spacing: spacing) {
                                    ForEach(r..<min(r + columns, items.count),
                                            id: \.self) { idx in
                                        padSectionCard(items[idx],
                                                       width: cardW, height: cardH)
                                    }
                                    // آخر صف ناقص: فراغات بنفس عرض
                                    // البطاقة حتى تبقى الشبكة مستطيلة
                                    // والبطاقات بمحاذاتها تمامًا.
                                    if r + columns > items.count {
                                        ForEach(0..<(r + columns - items.count),
                                                id: \.self) { _ in
                                            Color.clear
                                                .frame(width: cardW, height: cardH)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .frame(width: geo.size.width)
                    }
                    .frame(width: geo.size.width)
                    .padding(.bottom, bottomH)
                }
                .background(Theme.bg)
                .navigationBarHidden(true)
                .onAppear { QuranData.loadIfNeeded() }
            }
        }
    }

    private func padSectionCard(_ item: Item, width: CGFloat,
                                height: CGFloat) -> some View {
        // عرض النص محسوب صراحة من عرض البطاقة بعد الأيقونة
        // والحشوة، فلا ينضغط العنوان ولا يُقصّ من أي جهة.
        let textW = max(60, width - 54 - 10 - 28)
        return NavigationLink { item.dest } label: {
            HStack(spacing: 10) {
                IconHolder(kind: item.icon, size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    // العنوان كامل دائمًا: ثلاثة أسطر محجوزة
                    // بنفس الارتفاع في كل البطاقات (فتاوى ابن
                    // عثيمين، فتاوى عثمان الخميس، التأكد من صحة
                    // الحديث، أسماء الله الحسنى)، والخط يصغر
                    // عند الحاجة بدل القصّ، بلا إطار ارتفاع
                    // ثابت يقصّ الأسطر العربية من فوق وتحت.
                    Text(item.title)
                        .font(.system(size: fs(13.5), weight: .bold))
                        .foregroundColor(Theme.text)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3, reservesSpace: true)
                        .minimumScaleFactor(0.65)
                        .frame(width: textW, alignment: .leading)
                    Text(item.subtitle.isEmpty ? " " : item.subtitle)
                        .font(.system(size: fs(11.5))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1, reservesSpace: true)
                        .minimumScaleFactor(0.7)
                        .frame(width: textW, alignment: .leading)
                }
            }
            .padding(.horizontal, 14)
            .frame(width: width, height: height, alignment: .leading)
            .background(Theme.card2)
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.stroke, lineWidth: 1))
            .cornerRadius(22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var phoneBody: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    Text(state.t("الأقسام", "Sections"))
                        .font(.system(size: fs(28), weight: .bold)).foregroundColor(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 2)
                    Text(state.t("أذكار وأدعية وأقسام التطبيق كلها هنا",
                                 "All adhkar, duas and sections are here"))
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.bottom, 8)
                    let items = sectionItems()
                    ForEach(Array(stride(from: 0, to: items.count, by: 2)), id: \.self) { r in
                        HStack(spacing: 8) {
                            sectionCard(items[r])
                            if r + 1 < items.count { sectionCard(items[r + 1]) }
                            else { Spacer().frame(maxWidth: .infinity) }
                        }
                        .padding(.horizontal, 11).padding(.vertical, 5)
                    }
                }
                .padding(.bottom, 110)
            }
            .background(Theme.bg)
            .navigationBarHidden(true)
            .onAppear { QuranData.loadIfNeeded() }
        }
    }

    private struct Item {
        let title: String
        var subtitle: String = ""
        let icon: String
        let dest: AnyView
    }
    private func sectionItems() -> [Item] {
        func cat(_ id: String, _ fallback: String) -> AdhkarCategory {
            AdhkarData.file?.categories.first { $0.id == id }
                ?? AdhkarCategory(id: id, title: fallback, items: [])
        }
        return [
            Item(title: state.t("المفضلة", "Favorites"), icon: "star", dest: AnyView(FavoritesView())),
            Item(title: state.t("أذكار الصباح", "Morning adhkar"), icon: "sunrise",
                 dest: AnyView(AdhkarListView(category: cat("sabah", "أذكار الصباح")))),
            Item(title: state.t("أذكار المساء", "Evening adhkar"), icon: "moon",
                 dest: AnyView(AdhkarListView(category: cat("masa", "أذكار المساء")))),
            Item(title: state.t("أذكار بعد الصلاة", "After prayer"), icon: "mosque",
                 dest: AnyView(AdhkarListView(category: cat("after", "أذكار بعد الصلاة")))),
            Item(title: state.t("أذكار النوم", "Sleep adhkar"), icon: "sleep",
                 dest: AnyView(AdhkarListView(category: cat("sleep", "أذكار النوم")))),
            Item(title: state.t("أذكار الاستيقاظ", "Waking adhkar"), icon: "alarm",
                 dest: AnyView(AdhkarListView(category: cat("wake", "أذكار الاستيقاظ")))),
            Item(title: state.t("الأذكار المتنوعة", "Misc adhkar"), icon: "sparkle",
                 dest: AnyView(AdhkarListView(category: cat("misc", "الأذكار المتنوعة")))),
            Item(title: state.t("أسماء الله الحسنى", "99 Names"), icon: "arch", dest: AnyView(NamesView())),
            Item(title: state.t("الرقية", "Ruqyah"), icon: "shield",
                 dest: AnyView(AdhkarListView(category: cat("ruqya", "الرقية الشرعية")))),
            Item(title: state.t("أدعية", "Duas"), icon: "hands",
                 dest: AnyView(AdhkarListView(category: cat("duas", "أدعية مختارة")))),
            Item(title: state.t("تسابيح", "Tasbih"), icon: "beads", dest: AnyView(TasbihView())),
            Item(title: state.t("الاستغفار", "Istighfar"), icon: "sprout", dest: AnyView(IstighfarView())),
            Item(title: state.t("متابعة العبادات", "Worship tracking"), icon: "check",
                 dest: AnyView(TrackingView())),
            Item(title: state.t("التقويم", "Calendar"), icon: "calendar", dest: AnyView(CalendarView())),
            Item(title: state.t("المناسبات", "Occasions"), icon: "lantern", dest: AnyView(OccasionsView())),
            Item(title: state.t("فتاوى ابن باز", "Ibn Baz fatwas"), icon: "book",
                 dest: AnyView(BinBazView())),
            Item(title: state.t("فتاوى ابن عثيمين", "Ibn Uthaymeen fatwas"), icon: "book",
                 dest: AnyView(UthaymeenView())),
            Item(title: state.t("فتاوى عثمان الخميس", "Othman Al-Khamees fatwas"), icon: "book",
                 dest: AnyView(KhameesView())),
            Item(title: state.t("التأكد من صحة الحديث", "Hadith authenticity check"),
                 subtitle: isPadDevice
                    ? state.t("من الدرر السنية", "From Dorar") : "",
                 icon: "check", dest: AnyView(HadithCheckView())),
            // المصحف الصوتي آخر الأقسام تحت، بطلب عمر.
            // بالشاشات الكبيرة اسم القارئ سطر ثانٍ تحت العنوان
            // حتى لا ينقصّ العنوان الطويل؛ الآيفون كما هو.
            Item(title: isPadDevice
                    ? state.t("المصحف الصوتي", "Audio Mushaf")
                    : state.t("المصحف الصوتي – \(AudioReciter.selected.nameAr)", "Audio Mushaf – \(AudioReciter.selected.nameAr)"),
                 subtitle: isPadDevice
                    ? state.t(AudioReciter.selected.nameAr, AudioReciter.selected.nameAr) : "",
                 icon: "book", dest: AnyView(AudioMushafView())),
        ]
    }

    private func sectionCard(_ item: Item) -> some View {
        NavigationLink { item.dest } label: {
            HStack(spacing: 9) {
                IconHolder(kind: item.icon, size: 48)
                Text(item.title)
                    .font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.text)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3).minimumScaleFactor(0.72)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            .padding(10)
            .background(Theme.card2)
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(Theme.stroke, lineWidth: 1))
            .cornerRadius(22)
        }
        .buttonStyle(.plain)
    }
}

/// ترويسة قسم داخلي كما SectionsActivity: شريط BAR وزر رجوع وعنوان ذهبي.
struct SectionHeader: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack {
            Button { dismiss() } label: {
                Text("→ رجوع")
                    .font(.system(size: fs(16))).foregroundColor(Theme.text)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Theme.soft)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
                    .cornerRadius(14)
            }
            .buttonStyle(.plain)
            Text(title)
                .font(.system(size: fs(24), weight: .bold)).foregroundColor(Theme.gold)
                .multilineTextAlignment(.center)
                .lineLimit(isPadDevice ? 2 : 1)
                .minimumScaleFactor(isPadDevice ? 0.6 : 0.7)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            Spacer().frame(width: isPadDevice ? 40 : 86)
        }
        .padding(10)
        .background(Theme.bar)
    }
}

// MARK: - قوائم الأذكار (بطاقات أندرويد + تقدم + عدّ + نجمة)
struct AdhkarListView: View {
    let category: AdhkarCategory
    var body: some View {
        AdhkarItemsView(title: category.title,
                        entries: category.items.enumerated().map {
                            (id: "\(category.id):\($0.offset)", item: $0.element, catTitle: nil)
                        },
                        note: category.id == "ruqya"
                            ? "الآيات من نص المصحف المضمّن في التطبيق حرفيًا دون تغيير. الرقية بالقرآن والأدعية النبوية، وآياتها المجمعة اختيار مشهور عند أهل الرقية لا مجموعة منقولة بترتيبها عن النبي ﷺ. وهي لا تغني عن مراجعة الطبيب عند الحاجة."
                            : nil)
    }
}

struct FavoritesView: View {
    @AppStorage("favorites") private var favsRaw = ""
    private var entries: [(id: String, item: AdhkarItem, catTitle: String?)] {
        let favs = Set(favsRaw.split(separator: ",").map(String.init))
        var result: [(id: String, item: AdhkarItem, catTitle: String?)] = []
        for cat in AdhkarData.file?.categories ?? [] {
            for (i, item) in cat.items.enumerated() where favs.contains("\(cat.id):\(i)") {
                result.append((id: "\(cat.id):\(i)", item: item, catTitle: cat.title))
            }
        }
        return result
    }
    var body: some View {
        AdhkarItemsView(title: "المفضلة ⭐", entries: entries, note: nil)
    }
}

struct AdhkarItemsView: View {
    let title: String
    let entries: [(id: String, item: AdhkarItem, catTitle: String?)]
    let note: String?
    @State private var counts: [String: Int] = [:]
    @AppStorage("favorites") private var favsRaw = ""

    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(title: title)
            ScrollView {
                VStack(spacing: 0) {
                    if let note {
                        Text(note).font(.system(size: fs(14))).foregroundColor(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 2)
                    }
                    if entries.isEmpty {
                        Text("لا توجد عناصر بعد.\nاضغط نجمة ☆ على أي ذكر أو دعاء ليظهر هنا في المفضلة.")
                            .font(.system(size: fs(17))).foregroundColor(Theme.muted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20).padding(.vertical, 30)
                    } else {
                        // بطاقة التقدم
                        VStack(spacing: 8) {
                            Text(progressText())
                                .font(.system(size: fs(16), weight: .bold)).foregroundColor(Theme.gold)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 5).fill(Theme.soft)
                                    RoundedRectangle(cornerRadius: 5).fill(Theme.gold)
                                        .frame(width: geo.size.width * progressFraction())
                                }
                            }
                            .frame(height: 10)
                            AndroidButton(title: "↺ إعادة من البداية") { counts = [:] }
                        }
                        .androidCard()
                        ForEach(entries, id: \.id) { entry in itemCard(entry) }
                    }
                }
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func progressFraction() -> CGFloat {
        let total = entries.reduce(0) { $0 + $1.item.repeatCount }
        guard total > 0 else { return 0 }
        let done = entries.reduce(0) { $0 + min(counts[$1.id] ?? 0, $1.item.repeatCount) }
        return CGFloat(done) / CGFloat(total)
    }
    private func progressText() -> String {
        let doneItems = entries.filter { (counts[$0.id] ?? 0) >= $0.item.repeatCount }.count
        let pct = Int((progressFraction() * 100).rounded())
        return "أنجزت \(doneItems) من \(entries.count)  •  التقدم \(pct)%"
    }
    private func isFav(_ id: String) -> Bool {
        favsRaw.split(separator: ",").map(String.init).contains(id)
    }
    private func toggleFav(_ id: String) {
        var set = Set(favsRaw.split(separator: ",").map(String.init))
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
        favsRaw = set.sorted().joined(separator: ",")
    }

    private func itemCard(_ entry: (id: String, item: AdhkarItem, catTitle: String?)) -> some View {
        let item = entry.item
        let count = counts[entry.id] ?? 0
        let done = count >= item.repeatCount
        return VStack(alignment: .leading, spacing: 0) {
            if !item.title.isEmpty {
                Text(item.title).font(.system(size: fs(17), weight: .bold)).foregroundColor(Theme.gold)
            } else if let cat = entry.catTitle {
                Text(cat).font(.system(size: fs(14), weight: .bold)).foregroundColor(Theme.gold)
            }
            Text(itemDisplay(item))
                .font(item.sura > 0 ? mushafFont(fs(21)) : .system(size: fs(19)))
                .foregroundColor(Theme.text)
                .lineSpacing(fs(9))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.source).font(.system(size: fs(13))).foregroundColor(Theme.muted)
                .padding(.top, 6).padding(.bottom, 2)
            HStack(spacing: 6) {
                AndroidButton(
                    title: done ? "✓ اكتمل (\(item.repeatCount)/\(item.repeatCount)) — اضغط للإعادة"
                                : "عدّ: \(count) / \(item.repeatCount)",
                    gold: done, fontSize: 17) {
                    counts[entry.id] = done ? 0 : count + 1
                }
                .frame(maxWidth: .infinity)
                Button { toggleFav(entry.id) } label: {
                    Text(isFav(entry.id) ? "★" : "☆")
                        .font(.system(size: fs(22))).foregroundColor(Theme.gold)
                        .frame(width: 64)
                        .padding(.vertical, 7)
                        .background(Theme.soft)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
                        .cornerRadius(14)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .androidCard()
    }

    private func itemDisplay(_ item: AdhkarItem) -> AttributedString {
        guard item.sura > 0 else { return AttributedString(item.text) }
        var out = AttributedString("")
        for aya in item.from...item.to {
            if aya > item.from { out += AttributedString(" ") }
            out += verseWithMarker(QuranData.verse(sura: item.sura, aya: aya),
                                   aya: aya, size: fs(21))
        }
        return out
    }
}

struct NamesView: View {
    @State private var query = ""
    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(title: "أسماء الله الحسنى")
            ScrollView {
                VStack(spacing: 0) {
                    Text("«إن لله تسعة وتسعين اسمًا، من أحصاها دخل الجنة» — العدد والفضل متفق عليهما، وسرد الأسماء بالترتيب المشهور في رواية الترمذي مختلف في ثبوته مرفوعًا، وأسماء الله لا تنحصر فيها.")
                        .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.top, 8)
                    TextField("ابحث عن اسم…", text: $query)
                        .font(.system(size: fs(16))).foregroundColor(Theme.text)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Theme.card)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.stroke, lineWidth: 1))
                        .cornerRadius(14)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .submitLabel(.search)
                    let shown = (AdhkarData.file?.names99 ?? []).enumerated().filter {
                        let q = query.trimmingCharacters(in: .whitespaces)
                        return q.isEmpty || $0.element.contains(q) || String($0.offset + 1) == q
                    }
                    if shown.isEmpty {
                        Text("لا نتائج").font(.system(size: fs(16))).foregroundColor(Theme.muted)
                            .padding(.top, 10)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(
                        minimum: isPadDevice ? 150 : 100), spacing: 8)], spacing: 8) {
                        ForEach(Array(shown), id: \.offset) { i, name in
                            VStack(spacing: 2) {
                                Text(name).font(.system(size: fs(19), weight: .bold))
                                    .foregroundColor(Theme.gold)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(isPadDevice ? 2 : nil)
                                    .minimumScaleFactor(isPadDevice ? 0.7 : 1)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(arabicNum(i + 1)).font(.system(size: fs(13)))
                                    .foregroundColor(Theme.muted)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(Theme.card2)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.stroke, lineWidth: 1))
                            .cornerRadius(16)
                        }
                    }
                    .padding(.horizontal, 14).padding(.top, 10)
                }
                .padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct TasbihView: View {
    @AppStorage("tasbihCount", store: SharedStore.defaults) private var count = 0
    @AppStorage("tasbihStage", store: SharedStore.defaults) private var stage = 0
    @AppStorage("tasbihRound", store: SharedStore.defaults) private var round = 1
    private let phrases = ["سبحان الله", "الحمد لله", "الله أكبر",
                           "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد وهو على كل شيء قدير"]
    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(title: "التسابيح 📿")
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 10) {
                        Text(phrases[min(stage, 3)])
                            .font(.system(size: fs(stage == 3 ? 18 : 22), weight: .bold)).foregroundColor(Theme.gold)
                            .multilineTextAlignment(.center)
                        Text("\(count)")
                            .font(.system(size: fs(64), weight: .bold)).foregroundColor(Theme.gold)
                        Text(stage == 3 ? "مرة واحدة • الجولة \(round)" : "من 33 • الجولة \(round)")
                            .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                        HStack(spacing: 6) {
                            AndroidButton(title: "＋ سبّح", gold: true, fontSize: 19) {
                                count += 1
                                let target = stage == 3 ? 1 : 33
                                if count >= target {
                                    count = 0; stage += 1
                                    if stage > 3 { stage = 0; round += 1 }
                                }
                                AppState.shared.syncSnapshot()
                            }
                            .frame(maxWidth: .infinity)
                            AndroidButton(title: "تصفير") {
                                count = 0; stage = 0; round = 1
                                AppState.shared.syncSnapshot()
                            }
                            .frame(width: 110)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .androidCard()
                    Text("سبحان الله 33، الحمد لله 33، الله أكبر 33، ثم التهليل مرة واحدة، ثم جولة جديدة. العداد نفسه في الويدجت.")
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18).padding(.top, 8)
                }
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct IstighfarView: View {
    @State private var count = 0
    var body: some View {
        VStack(spacing: 0) {
            SectionHeader(title: "الاستغفار")
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 10) {
                        Text("أستغفر الله وأتوب إليه")
                            .font(.system(size: fs(26), weight: .bold)).foregroundColor(Theme.gold)
                        Text("\(count)")
                            .font(.system(size: fs(64), weight: .bold)).foregroundColor(Theme.gold)
                        Text(count >= 100 ? "✓ اكتملت المائة، تقبل الله" : "عدّاد مشترك مع الويدجتات • بدون حد")
                            .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                        HStack(spacing: 6) {
                            AndroidButton(title: "＋ استغفر", gold: true, fontSize: 19) {
                                IstighfarStore.increment()
                                count = IstighfarStore.count
                                WidgetCenter.shared.reloadTimelines(ofKind: "Istighfar")
                                WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
                            }
                            .frame(maxWidth: .infinity)
                            AndroidButton(title: "تصفير") {
                                IstighfarStore.reset()
                                count = 0
                                WidgetCenter.shared.reloadTimelines(ofKind: "Istighfar")
                                WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
                            }
                                .frame(width: 110)
                        }
                        Text("«والله إني لأستغفر الله وأتوب إليه في اليوم أكثر من سبعين مرة» — رواه البخاري، وفي رواية مسلم: مائة مرة.")
                            .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .androidCard()
                }
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
        .onAppear { count = IstighfarStore.count }
    }
}

struct TrackingView: View {
    @EnvironmentObject var state: AppState
    /// يوم الجمعة «صلاة الجمعة» بدل «صلاة الظهر»، وبقية
    /// الأيام «صلاة الظهر» كما هي (بتوقيت المدينة).
    private var tasks: [String] {
        ["صلاة الفجر",
         PrayerCalc.isFriday(Date(), timeZone: state.timeZone)
            ? "صلاة الجمعة" : "صلاة الظهر",
         "صلاة العصر", "صلاة المغرب", "صلاة العشاء",
                         "أذكار الصباح", "أذكار المساء", "ورد من القرآن", "صلاة الضحى",
                         "تسبيح واستغفار", "الوتر قبل النوم"]
    }
    @State private var mask = 0
    private var dayKey: String {
        let f = DateFormatter(); f.timeZone = state.timeZone; f.dateFormat = "yyyy-MM-dd"
        return "track-" + f.string(from: Date())
    }
    var body: some View {
        let done = mask.nonzeroBitCount
        let pct = Int((Double(done) * 100 / Double(tasks.count)).rounded())
        VStack(spacing: 0) {
            SectionHeader(title: "متابعة العبادات")
            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 8) {
                        Text("عبادات اليوم")
                            .font(.system(size: fs(22), weight: .bold)).foregroundColor(Theme.gold)
                        let h = Hijri.from(date: Date(), timeZone: state.timeZone,
                                           adjust: state.hijriAdjust)
                        Text("\(h.2) \(Hijri.months[h.1]) \(h.0) هـ")
                            .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                        Text("إنجاز اليوم: \(pct)%  (\(done) من \(tasks.count))")
                            .font(.system(size: fs(30), weight: .bold)).foregroundColor(Theme.gold)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 6).fill(Theme.soft)
                                RoundedRectangle(cornerRadius: 6).fill(Theme.gold)
                                    .frame(width: geo.size.width * CGFloat(pct) / 100)
                            }
                        }
                        .frame(height: 12)
                        Text("متوسط آخر 7 أيام: \(average7())%")
                            .font(.system(size: fs(15))).foregroundColor(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .androidCard()
                    ForEach(Array(tasks.enumerated()), id: \.offset) { i, task in
                        Button {
                            mask ^= (1 << i)
                            UserDefaults.standard.set(mask, forKey: dayKey)
                        } label: {
                            HStack {
                                Text(mask & (1 << i) != 0 ? "✓" : "○")
                                    .font(.system(size: fs(20), weight: .bold))
                                    .foregroundColor(mask & (1 << i) != 0 ? Theme.gold : Theme.muted)
                                Text(task).font(.system(size: fs(17))).foregroundColor(Theme.text)
                                Spacer()
                            }
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .background(Theme.card)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.stroke, lineWidth: 1))
                            .cornerRadius(16)
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 14).padding(.vertical, 4)
                    }
                    Text("اضغط أي مهمة لتحديدها منجزة أو إلغائها. تُحفظ المتابعة بالتاريخ، وتبدأ كل يوم من جديد.")
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .padding(.horizontal, 18).padding(.vertical, 8)
                }
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .environment(\.layoutDirection, .rightToLeft)
        .onAppear { mask = UserDefaults.standard.integer(forKey: dayKey) }
    }
    private func average7() -> Int {
        let f = DateFormatter(); f.timeZone = state.timeZone; f.dateFormat = "yyyy-MM-dd"
        var sum = 0.0
        for k in 0..<7 {
            let date = Date().addingTimeInterval(-Double(k) * 86400)
            let m = k == 0 ? mask
                : UserDefaults.standard.integer(forKey: "track-" + f.string(from: date))
            sum += 100.0 * Double(m.nonzeroBitCount) / Double(tasks.count)
        }
        return Int((sum / 7).rounded())
    }
}
// MARK: - التقويم هجري/ميلادي
struct CalendarView: View {
    @EnvironmentObject var state: AppState
    @State private var hijriMode = true
    @State private var monthOffset = 0
    @State private var selectedDetail: String? = nil
    private let weekdaysAr = ["أحد","اثنين","ثلاثاء","أربعاء","خميس","جمعة","سبت"]
    private let weekdaysEn = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]

    var body: some View {
        let now = Date()
        let todayH = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = state.timeZone; return c }()
        let base = cal.date(byAdding: .month, value: monthOffset, to: now) ?? now

        VStack(spacing: 0) {
          SectionHeader(title: state.t("التقويم", "Calendar"))
          ScrollView {
           VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach([true, false], id: \.self) { mode in
                    Button { hijriMode = mode } label: {
                        Text(mode ? state.t("هجري", "Hijri")
                                  : state.t("ميلادي", "Gregorian"))
                            .font(.system(size: fs(15),
                                          weight: hijriMode == mode ? .bold : .regular))
                            .foregroundColor(hijriMode == mode ? Theme.inkOnGold : Theme.text)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(hijriMode == mode ? Theme.gold : Color.clear)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Theme.soft)
            .cornerRadius(10)
            HStack {
                Button { monthOffset -= 1 } label: {
                    Image(systemName: "chevron.right").font(.system(size: fs(17), weight: .bold))
                }
                Spacer()
                Text(title(todayH: todayH, base: base, cal: cal)).font(.system(size: fs(19), weight: .bold)).foregroundColor(Theme.gold)
                Spacer()
                Button { monthOffset += 1 } label: {
                    Image(systemName: "chevron.left").font(.system(size: fs(17), weight: .bold))
                }
            }
            HStack {
                ForEach(state.english ? weekdaysEn : weekdaysAr, id: \.self) {
                    Text($0).font(.system(size: fs(12))).frame(maxWidth: .infinity)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 6) {
                ForEach(cells(todayH: todayH, base: base, cal: cal), id: \.id) { cell in
                    Button { if !cell.detail.isEmpty { selectedDetail = cell.detail } } label: {
                    VStack(spacing: 1) {
                        Text(cell.main)
                            .font(.system(size: fs(17), weight: cell.isToday ? .bold : .regular))
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(cell.sub).font(.system(size: fs(11)))
                            .foregroundColor(cell.isToday ? Theme.inkOnGold.opacity(0.8) : Theme.muted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        if let occ = cell.occasion {
                            Text(occ).font(.system(size: fs(11)))
                                .foregroundColor(cell.isToday ? Theme.inkOnGold : Theme.gold)
                                .multilineTextAlignment(.center)
                                .lineLimit(isPadDevice ? 2 : 1)
                                .minimumScaleFactor(isPadDevice ? 0.55 : 0.6)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(cell.isToday ? Theme.gold : Theme.card2)
                    .foregroundColor(cell.isToday ? Theme.inkOnGold : Theme.text)
                    .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let selectedDetail {
                Text(selectedDetail).font(.system(size: fs(15), weight: .bold))
                    .foregroundColor(Theme.gold)
                    .multilineTextAlignment(.center)
            }
            let monthOccasions = Array(Set(cells(todayH: todayH, base: base, cal: cal)
                .compactMap { $0.occasion })).sorted()
            if !monthOccasions.isEmpty {
                Text(state.t("مناسبات هذا الشهر: ", "This month: ")
                     + monthOccasions.joined(separator: "، "))
                    .font(.system(size: fs(14))).foregroundColor(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            if state.hijriAdjust != 0 {
                Text(state.t("تعديل الهجري مفعّل: \(state.hijriAdjust) يوم",
                             "Hijri adjustment on: \(state.hijriAdjust) day"))
                    .font(.system(size: fs(13))).foregroundColor(Theme.gold)
            }
            Button { monthOffset = 0; selectedDetail = nil } label: {
                Text(state.t("اليوم", "Today")).font(.system(size: fs(17)))
            }
            Text(state.t("التقويم الهجري حسابي، وقد يختلف يومًا عن رؤية الهلال الرسمية.",
                         "Hijri calendar is calculated and may differ by a day from official sighting."))
                .font(.system(size: fs(12))).foregroundColor(Theme.muted)
           }
           .padding(.bottom, 110)
          }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
        .padding(14)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.stroke, lineWidth: 1))
        .cornerRadius(18)
        .padding(.horizontal, 14).padding(.top, 8)
        .foregroundColor(Theme.text)
    }

    private func title(todayH: (Int, Int, Int), base: Date, cal: Calendar) -> String {
        if hijriMode {
            let total = todayH.0 * 12 + todayH.1 + monthOffset
            let y = total / 12, m = total % 12
            return "\(state.english ? Hijri.monthsEN[m] : Hijri.months[m]) \(y) \(state.english ? "AH" : "هـ")"
        }
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = state.timeZone
        f.locale = Locale(identifier: state.english ? "en_US" : "ar_SA")
        f.dateFormat = "MMMM yyyy"
        return f.string(from: base)
    }

    private struct Cell: Identifiable {
        let id: String; let main: String; let sub: String
        let isToday: Bool; let occasion: String?; var detail: String = ""
    }
    private func cells(todayH: (Int, Int, Int), base: Date, cal: Calendar) -> [Cell] {
        var out: [Cell] = []
        if hijriMode {
            let total = todayH.0 * 12 + todayH.1 + monthOffset
            let y = total / 12, m = total % 12
            let g1 = adjustedGregorian(year: y, month0: m, day: 1)
            var comps = DateComponents(); comps.year = g1.0; comps.month = g1.1 + 1; comps.day = g1.2
            comps.timeZone = TimeZone(identifier: "UTC")
            let first = Calendar(identifier: .gregorian).date(from: comps) ?? Date()
            let weekday = Calendar(identifier: .gregorian).component(.weekday, from: first) - 1
            for i in 0..<weekday { out.append(Cell(id: "e\(i)", main: "", sub: "", isToday: false, occasion: nil)) }
            for day in 1...Hijri.monthLength(year: y, month0: m) {
                let g = adjustedGregorian(year: y, month0: m, day: day)
                let occ = Hijri.occasion(month0: m, day: day)
                out.append(Cell(id: "h\(day)", main: "\(day)", sub: "\(g.2)/\(g.1 + 1)",
                                isToday: y == todayH.0 && m == todayH.1 && day == todayH.2,
                                occasion: occ,
                                detail: "\(day) \(Hijri.months[m]) \(y) هـ = \(g.2)/\(g.1 + 1)/\(g.0) م"
                                    + (occ.map { " — \($0)" } ?? "")))
            }
        } else {
            let range = cal.range(of: .day, in: .month, for: base) ?? 1..<31
            let first = cal.date(from: cal.dateComponents([.year, .month], from: base)) ?? base
            let weekday = cal.component(.weekday, from: first) - 1
            for i in 0..<weekday { out.append(Cell(id: "e\(i)", main: "", sub: "", isToday: false, occasion: nil)) }
            for day in range {
                let date = cal.date(byAdding: .day, value: day - 1, to: first) ?? first
                let h = Hijri.from(date: date, timeZone: state.timeZone, adjust: state.hijriAdjust)
                let occ = Hijri.occasion(month0: h.1, day: h.2)
                out.append(Cell(id: "g\(day)", main: "\(day)", sub: "\(h.2)/\(h.1 + 1)",
                                isToday: cal.isDateInToday(date),
                                occasion: occ,
                                detail: "\(day)/\(cal.component(.month, from: date))/\(cal.component(.year, from: date)) م = \(h.2) \(Hijri.months[h.1]) \(h.0) هـ"
                                    + (occ.map { " — \($0)" } ?? "")))
            }
        }
        return out
    }
    private func adjustedGregorian(year: Int, month0: Int, day: Int) -> (Int, Int, Int) {
        let g = Hijri.toGregorian(year: year, month0: month0, day: day)
        var comps = DateComponents(); comps.year = g.0; comps.month = g.1 + 1; comps.day = g.2
        comps.timeZone = TimeZone(identifier: "UTC")
        let cal = Calendar(identifier: .gregorian)
        guard let date = cal.date(from: comps),
              let adjusted = cal.date(byAdding: .day, value: -state.hijriAdjust, to: date)
        else { return g }
        return (cal.component(.year, from: adjusted),
                cal.component(.month, from: adjusted) - 1,
                cal.component(.day, from: adjusted))
    }
}

struct OccasionsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        let now = Date()
        let h = Hijri.from(date: now, timeZone: state.timeZone, adjust: state.hijriAdjust)
        let items: [(String, Int, String)] = [
            ("🌙 رمضان", daysUntil(h, 8, 1), "1 رمضان"),
            ("🎉 عيد الفطر", daysUntil(h, 9, 1), "1 شوال"),
            ("🕋 يوم عرفة", daysUntil(h, 11, 9), "9 ذو الحجة"),
            ("🐑 عيد الأضحى", daysUntil(h, 11, 10), "10 ذو الحجة"),
            ("🌕 صيام الأيام البيض", whiteDaysLeft(h), whiteDaysSub(h)),
            ("يوم عاشوراء", daysUntil(h, 0, 10), "10 محرم"),
        ]
        VStack(spacing: 0) {
            SectionHeader(title: state.t("المناسبات والعدّادات", "Occasions"))
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(items, id: \.0) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.0).font(.system(size: fs(18), weight: .bold))
                                    .foregroundColor(Theme.text)
                                Text(item.2).font(.system(size: fs(13))).foregroundColor(Theme.muted)
                            }
                            Spacer()
                            Text(item.1 == 0 ? "اليوم" : "\(item.1) يوم")
                                .font(.system(size: fs(20), weight: .bold)).foregroundColor(Theme.gold)
                        }
                        .androidCard()
                    }
                    Text("العدّادات بالتقويم الهجري الحسابي، وقد تختلف يومًا عن رؤية الهلال الرسمية.")
                        .font(.system(size: fs(13))).foregroundColor(Theme.muted)
                        .padding(.horizontal, 18).padding(.vertical, 8)
                }
                .padding(.top, 6).padding(.bottom, 110)
            }
        }
        .background(Theme.bg)
        .navigationBarHidden(true)
    }
    private func whiteDaysLeft(_ h: (Int, Int, Int)) -> Int {
        if h.1 == 11 && h.2 == 13 { return 1 }
        if h.2 >= 13 && h.2 <= 15 { return 0 }
        if h.2 < 13 { return (h.1 == 11 ? 14 : 13) - h.2 }
        let nm = (h.1 + 1) % 12
        return Hijri.monthLength(year: h.0, month0: h.1) - h.2 + (nm == 11 ? 14 : 13)
    }
    private func whiteDaysSub(_ h: (Int, Int, Int)) -> String {
        if h.1 == 11 && h.2 == 13 {
            return "اليوم 13 ذو الحجة من أيام التشريق ويحرم صومه؛ الأيام البيض 14-15 ذو الحجة"
        }
        if h.2 >= 13 && h.2 <= 15 {
            return h.1 == 8 ? "اليوم من الأيام البيض في رمضان — صومه فرض"
                : "اليوم من الأيام البيض (\(h.1 == 11 ? "14-15" : "13-15") \(Hijri.months[h.1])) — صيامها سنة"
        }
        if h.2 < 13 {
            return "تبدأ \(h.1 == 11 ? 14 : 13) \(Hijri.months[h.1])"
                + (h.1 == 8 ? " — صوم رمضان فرض" : "")
        }
        let nm = (h.1 + 1) % 12
        return "تبدأ \(nm == 11 ? 14 : 13) \(Hijri.months[nm])"
            + (nm == 8 ? " — صوم رمضان فرض" : "")
    }
    private func dayOfYear(_ y: Int, _ m: Int, _ d: Int) -> Int {
        (0..<m).reduce(0) { $0 + Hijri.monthLength(year: y, month0: $1) } + d
    }
    private func daysUntil(_ h: (Int, Int, Int), _ m: Int, _ d: Int) -> Int {
        let today = dayOfYear(h.0, h.1, h.2)
        let target = dayOfYear(h.0, m, d)
        if target >= today { return target - today }
        let yearLen = dayOfYear(h.0, 11, Hijri.monthLength(year: h.0, month0: 11))
        return yearLen - today + dayOfYear(h.0 + 1, m, d)
    }
}
