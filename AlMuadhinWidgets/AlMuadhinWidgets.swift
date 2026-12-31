import WidgetKit
import SwiftUI
import AppIntents

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let next: NextPrayer
    let times: DayTimes
    let hijri: (Int, Int, Int)
    let weather: WeatherInfo?
}

struct Provider: TimelineProvider {
    /// معاينة ثابتة خفيفة: بلا قراءة تخزين وبلا حساب، حتى لا
    /// تعلّق إضافة الويدجت على الشاشات الكبيرة.
    func placeholder(in context: Context) -> Entry {
        let now = Date()
        return Entry(date: now, snapshot: WidgetSnapshot(),
                     next: NextPrayer(index: 2, date: now.addingTimeInterval(3600),
                                      isIqama: false),
                     times: DayTimes(dates: Array(repeating: now, count: 6),
                                     minutes: []),
                     hijri: (1448, 0, 1), weather: nil)
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make(Date(), context: makeContext()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // لا انتظار شبكة أبدًا قبل إرجاع الخط الزمني: كان جلب
        // الطقس (حتى 10 ثوانٍ) يعلّق إضافة الويدجت، وكانت 72
        // مدخلًا تعيد قراءة التخزين وحساب المواقيت 72 مرة.
        // الآن: قراءة واحدة، حساب مواقيت اليوم/الغد مرة،
        // ومداخل عند حدود الصلاة/الإقامة فقط، والعدّاد نفسه
        // يتحرك بنص المؤقّت. الطقس من الكاش، وتحديثه في
        // الخلفية ثم إعادة تحميل إن نجح فعلًا (بلا حلقة فشل).
        let ctx = makeContext()
        let now = Date()
        var dates: [Date] = [now]
        let horizon = now.addingTimeInterval(3 * 3600)
        for dayOffset in [0, 86400] {
            let times = ctx.times(on: now.addingTimeInterval(Double(dayOffset)))
            for (order, idx) in PrayerCalc.prayers.enumerated() {
                let adhan = times.dates[idx]
                let iqama = adhan.addingTimeInterval(
                    Double(ctx.snapshot.iqama[order]) * 60)
                if adhan > now && adhan <= horizon { dates.append(adhan) }
                if iqama > now && iqama <= horizon { dates.append(iqama) }
            }
        }
        dates = Array(Set(dates)).sorted()
        let entries = dates.map { make($0, context: ctx) }
        completion(Timeline(entries: entries,
                            policy: .after(now.addingTimeInterval(30 * 60))))
        if !WeatherStore.isFresh(lat: ctx.snapshot.lat, lng: ctx.snapshot.lng) {
            let lat = ctx.snapshot.lat, lng = ctx.snapshot.lng
            Task {
                await WeatherStore.refreshIfNeeded(lat: lat, lng: lng)
                if WeatherStore.isFresh(lat: lat, lng: lng) {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
        }
    }

    /// سياق واحد لكل خط زمني: لقطة وطقس مقروءان مرة، ومواقيت
    /// كل يوم محسوبة مرة ومخزّنة، بدل إعادة كل شيء لكل مدخل.
    private final class ContextBox {
        let snapshot: WidgetSnapshot
        let weather: WeatherInfo?
        private var cache: [Date: DayTimes] = [:]
        init(snapshot: WidgetSnapshot, weather: WeatherInfo?) {
            self.snapshot = snapshot
            self.weather = weather
        }
        func times(on day: Date) -> DayTimes {
            let tz = TimeZone(identifier: snapshot.timeZoneID) ?? .current
            var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
            let key = cal.startOfDay(for: day)
            if let hit = cache[key] { return hit }
            let computed = DayTimes.compute(snapshot: snapshot, on: day)
            cache[key] = computed
            return computed
        }
    }
    private func makeContext() -> ContextBox {
        let s = SharedStore.load()
        return ContextBox(snapshot: s,
                          weather: WeatherStore.displayable(lat: s.lat, lng: s.lng))
    }
    private func make(_ date: Date, context ctx: ContextBox) -> Entry {
        let s = ctx.snapshot
        let tz = TimeZone(identifier: s.timeZoneID) ?? .current
        let today = ctx.times(on: date)
        var next: NextPrayer? = nil
        for (order, idx) in PrayerCalc.prayers.enumerated() {
            let t = today.dates[idx]
            let iqamaDate = t.addingTimeInterval(Double(s.iqama[order]) * 60)
            if date < t { next = NextPrayer(index: idx, date: t, isIqama: false); break }
            if date < iqamaDate {
                next = NextPrayer(index: idx, date: iqamaDate, isIqama: true); break
            }
        }
        if next == nil {
            let tomorrow = ctx.times(on: date.addingTimeInterval(86400))
            next = NextPrayer(index: 0, date: tomorrow.dates[0], isIqama: false)
        }
        return Entry(date: date, snapshot: s, next: next!, times: today,
                     hijri: Hijri.from(date: date, timeZone: tz, adjust: s.hijriAdjust),
                     weather: ctx.weather)
    }
}

/// مزوّد خفيف لويدجتات العدّ (المسبحة/الاستغفار): مدخل واحد
/// من اللقطة المشتركة فقط، بلا جلب طقس وبلا حساب مواقيت وبلا
/// 72 مدخلًا. هذا كان سبب بطء الاستجابة للنقر: كل ضغطة كانت
/// تعيد بناء الخط الزمني الثقيل (طقس شبكي + مواقيت) قبل ظهور
/// العدد الجديد. الآن النقر يزيد العدّاد ويعيد التحميل فورًا.
struct CounterProvider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { make() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [make()], policy: .never))
    }
    private func make() -> Entry {
        let now = Date()
        return Entry(date: now, snapshot: SharedStore.load(),
                     next: NextPrayer(index: 0, date: now, isIqama: false),
                     times: DayTimes(dates: Array(repeating: now, count: 6),
                                     minutes: []),
                     hijri: (1448, 0, 1), weather: nil)
    }
}

/// لوحة أندرويد البنية الداكنة والذهبي الهادئ نفسها في الويدجتات.
enum WTheme {
    static let bg = Color(red: 20/255, green: 14/255, blue: 8/255)
    static let card = Color(red: 43/255, green: 28/255, blue: 16/255)
    static let text = Color(red: 245/255, green: 234/255, blue: 214/255)
    static let gold = Color(red: 201/255, green: 173/255, blue: 122/255)
    static let muted = Color(red: 197/255, green: 183/255, blue: 158/255)
    static let stroke = Color(red: 92/255, green: 78/255, blue: 54/255)
    static let soft = Color(red: 69/255, green: 53/255, blue: 34/255)
    static let inkOnGold = Color(red: 32/255, green: 24/255, blue: 14/255)
    static func accent(_ s: WidgetSnapshot) -> Color {
        // الأزرق القديم قبل مطابقة أندرويد يرجع للذهبي الافتراضي
        if s.accentHex.uppercased() == "#1B4F9C" { return gold }
        var hex = s.accentHex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        guard hex.count == 6, let v = UInt64(hex, radix: 16) else { return gold }
        return Color(red: Double((v >> 16) & 0xFF) / 255,
                     green: Double((v >> 8) & 0xFF) / 255,
                     blue: Double(v & 0xFF) / 255)
    }
}

/// خلفية الويدجت البنية كما أندرويد (containerBackground في iOS 17+).
struct WidgetBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(WTheme.bg, for: .widget)
        } else {
            content.background(WTheme.bg)
        }
    }
}
extension View {
    func widgetBackground() -> some View { modifier(WidgetBackground()) }
    /// خلفية ويدجت كار بلاي: قابلة للإزالة حتى يعرضها كار بلاي
    /// بألوان كاملة وبدون خلفية كما توصي آبل (iOS 17+).
    @ViewBuilder
    func carPlayWidgetBackground() -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            // containerBackground وحده يجعل الخلفية قابلة
            // للإزالة افتراضيًا في كار بلاي/StandBy.
            self.containerBackground(WTheme.bg, for: .widget)
        } else {
            self.background(WTheme.bg)
        }
    }
}

func wTime(_ d: Date, _ s: WidgetSnapshot) -> String {
    let f = DateFormatter()
    f.timeZone = TimeZone(identifier: s.timeZoneID) ?? .current
    f.locale = Locale(identifier: s.english ? "en_US" : "ar_SA")
    f.dateFormat = "h:mm a"
    return f.string(from: d)
}
func wName(_ e: Entry) -> String {
    e.snapshot.english ? PrayerCalc.namesEN[e.next.index] : PrayerCalc.names[e.next.index]
}
func wHijri(_ e: Entry) -> String {
    let m = e.snapshot.english ? Hijri.monthsEN[e.hijri.1] : Hijri.months[e.hijri.1]
    return "\(e.hijri.2) \(m) \(e.hijri.0)"
}
func wWeekday(_ e: Entry) -> String {
    let f = DateFormatter()
    f.timeZone = TimeZone(identifier: e.snapshot.timeZoneID) ?? .current
    f.locale = Locale(identifier: e.snapshot.english ? "en_US" : "ar_SA")
    f.dateFormat = "EEEE"
    return f.string(from: e.date)
}
func wGregorian(_ e: Entry) -> String {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian) // ar_SA وحده هجري
    f.timeZone = TimeZone(identifier: e.snapshot.timeZoneID) ?? .current
    f.locale = Locale(identifier: e.snapshot.english ? "en_US" : "ar_SA")
    f.dateFormat = "d MMMM"
    return f.string(from: e.date)
}
let prayerEmoji = ["🌅", "🌤️", "☀️", "🌇", "🌆", "🌙"]

// الويدجت الصغير: يوم وميلادي بجانبه/هجري/صلاة جاية ووقت وأيقونة/عدّاد/مدينة
// الخطوط والمسافات تتناسب مع حجم الويدجت الفعلي (آيباد أكبر
// من آيفون) وتتوزع على الارتفاع كله بدل فراغ ميت أسفله.
struct SmallWidgetView: View {
    let entry: Entry
    var body: some View {
        GeometryReader { geo in
            // الخطوط تتناسب مع حجم الويدجت الفعلي بعد هوامشه:
            // مجموع النصوص نحو ٩٠٪ من الارتفاع دائمًا، والباقي
            // يتوزع بمسافات متساوية، فلا نص صغير وسط فراغ
            // ميت على الشاشات الكبيرة ولا قصّ على الصغيرة.
            let m = min(geo.size.width, geo.size.height)
            let s = min(2.1, max(0.85, m / 118))
            let accent = WTheme.accent(entry.snapshot)
            VStack(alignment: .leading, spacing: 3 * s) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(wWeekday(entry))
                        .font(.system(size: 14 * s, weight: .bold)).foregroundColor(accent)
                    Text(wGregorian(entry))
                        .font(.system(size: 11.5 * s)).foregroundColor(WTheme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                Text(wHijri(entry))
                    .font(.system(size: 11.5 * s)).foregroundColor(WTheme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(prayerEmoji[entry.next.index])
                        .font(.system(size: 17 * s))
                    Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot))")
                        .font(.system(size: 17 * s, weight: .bold))
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                Text(entry.next.date, style: .timer)
                    .font(.system(size: 23 * s, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.65)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text("📍 \(entry.snapshot.city)")
                        .font(.system(size: 11.5 * s))
                        .foregroundColor(WTheme.muted).lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer(minLength: 2)
                    if let w = entry.weather {
                        Text(w.text(english: entry.snapshot.english))
                            .font(.system(size: 11.5 * s, weight: .bold))
                            .foregroundColor(WTheme.text)
                            .lineLimit(1).minimumScaleFactor(0.55)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height,
                   alignment: geo.size.width > geo.size.height * 1.5
                       ? .center : .leading)
        }
    }
}

// ويدجت مواقيت اليوم: بطاقات كما أندرويد، والقادمة بالذهبي.
// البطاقات تتمدد بالتساوي لتملأ ارتفاع الويدجت كله في كل
// حجم (متوسط/كبير، آيفون/آيباد) والخطوط تتناسب مع الحجم،
// بدل بطاقات صغيرة وفراغ ميت كبير في الويدجت الكبير.
struct TimesWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        GeometryReader { geo in
            let extraLarge = family == .systemExtraLarge
            let large = family == .systemLarge || extraLarge
            let h = geo.size.height
            // أحجام متناسبة مع ارتفاع الويدجت الفعلي: الترويسة
            // والتذييل وخط البطاقة كلها من الارتفاع نفسه،
            // والبطاقات تتمدد بالتساوي لتملأ الباقي كله.
            let headerFont = large ? min(20, max(13, h * 0.052))
                                   : min(15, max(11, h * 0.085))
            let footerFont = large ? min(22, max(14, h * 0.058))
                                   : min(16, max(12, h * 0.095))
            let spacing: CGFloat = 6
            let rows: CGFloat = extraLarge ? 2 : (large ? 5 : 3)
            let rowH = max(18, (h - headerFont * 1.3
                                 - (footerFont * 1.3 + 16)
                                 - spacing * (rows + 1)) / rows)
            let cardFont = extraLarge ? min(24, max(15, rowH * 0.17))
                : large ? min(27, max(16, rowH * 0.44))
                        : min(17, max(12, rowH * 0.60))
            let accent = WTheme.accent(entry.snapshot)
            VStack(spacing: spacing) {
                HStack(spacing: 4) {
                    Text("📍 \(entry.snapshot.city)")
                        .font(.system(size: headerFont, weight: .bold))
                        .foregroundColor(WTheme.text).lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Spacer(minLength: 2)
                    if let w = entry.weather {
                        Text(w.text(english: entry.snapshot.english, withDesc: large))
                            .font(.system(size: headerFont * 0.9, weight: .bold))
                            .foregroundColor(WTheme.text)
                            .lineLimit(1).minimumScaleFactor(0.55)
                    }
                    Spacer(minLength: 2)
                    Text(wHijri(entry))
                        .font(.system(size: headerFont * 0.78)).foregroundColor(accent)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                if extraLarge {
                    // الكبير جدًا (آيباد): الستة كلها شبكة ٣×٢
                    // ببطاقات كبيرة تملأ الشاشة، وقت وإقامة
                    // بخط متناسب مع حجم البطاقة.
                    ForEach([0, 3], id: \.self) { rowStart in
                        HStack(spacing: spacing) {
                            ForEach(rowStart..<(rowStart + 3), id: \.self) { i in
                                bigCard(i, accent, font: cardFont, rowH: rowH)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                } else if large {
                    ForEach(PrayerCalc.prayers, id: \.self) { i in
                        card(i, accent, large: true, font: cardFont)
                    }
                } else {
                    ForEach([0, 2, 4], id: \.self) { i in
                        HStack(spacing: spacing) {
                            card(i, accent, large: false, font: cardFont)
                            card(i + 1, accent, large: false, font: cardFont)
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                HStack {
                    Text(entry.next.isIqama
                         ? (entry.snapshot.english ? "Iqama \(wName(entry))" : "إقامة \(wName(entry))")
                         : (entry.snapshot.english ? "Adhan \(wName(entry))" : "أذان \(wName(entry))"))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text(entry.next.date, style: .timer).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .font(.system(size: footerFont, weight: .bold))
                .foregroundColor(WTheme.inkOnGold)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(accent).cornerRadius(12)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func iqamaTime(_ i: Int) -> String? {
        guard let order = PrayerCalc.prayers.firstIndex(of: i) else { return nil }
        let t = entry.times.dates[i]
            .addingTimeInterval(Double(entry.snapshot.iqama[order]) * 60)
        return wTime(t, entry.snapshot)
    }

    @ViewBuilder
    private func card(_ i: Int, _ accent: Color, large: Bool,
                      font: CGFloat) -> some View {
        let isNext = i == entry.next.index
        HStack(spacing: 4) {
            Text("\(prayerEmoji[i]) \(entry.snapshot.english ? PrayerCalc.namesEN[i] : PrayerCalc.names[i])")
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength: 2)
            if large, let iqama = iqamaTime(i) {
                // الإقامة وسط البطاقة الكبيرة حتى لا يبقى وسطها
                // فراغًا ميتًا، وبخط أصغر متناسب معها.
                Text(entry.snapshot.english ? "Iqama \(iqama)" : "الإقامة \(iqama)")
                    .font(.system(size: font * 0.62))
                    .foregroundColor(isNext ? accent : WTheme.muted)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 2)
            }
            if isNext && large {
                Text(entry.next.isIqama
                     ? (entry.snapshot.english ? "Iqama" : "إقامة")
                     : (entry.snapshot.english ? "Next" : "القادمة"))
                    .font(.system(size: font * 0.55, weight: .bold))
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(accent).foregroundColor(WTheme.inkOnGold)
                    .cornerRadius(8)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(wTime(entry.times.dates[i], entry.snapshot)).monospacedDigit()
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .font(.system(size: font))
        .foregroundColor(isNext ? accent : WTheme.text)
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isNext ? WTheme.soft : WTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(isNext ? accent : WTheme.stroke, lineWidth: 1))
        .cornerRadius(12)
    }

    @ViewBuilder
    private func bigCard(_ i: Int, _ accent: Color, font: CGFloat,
                         rowH: CGFloat) -> some View {
        let isNext = i == entry.next.index
        VStack(spacing: 2) {
            Text("\(prayerEmoji[i]) \(entry.snapshot.english ? PrayerCalc.namesEN[i] : PrayerCalc.names[i])")
                .font(.system(size: font, weight: isNext ? .bold : .regular))
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(wTime(entry.times.dates[i], entry.snapshot))
                .font(.system(size: min(42, max(20, rowH * 0.30)),
                              weight: .bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(iqamaTime(i).map {
                    entry.snapshot.english ? "Iqama \($0)" : "الإقامة \($0)"
                 } ?? "—")
                .font(.system(size: font * 0.68))
                .foregroundColor(isNext ? accent : WTheme.muted)
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(height: font * 0.68 * 1.35)
        }
        .foregroundColor(isNext ? accent : WTheme.text)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isNext ? WTheme.soft : WTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(isNext ? accent : WTheme.stroke, lineWidth: 1))
        .cornerRadius(14)
    }
}

/// ضغطة ويدجت التسبيح تعدّ بدون فتح التطبيق (ويدجتات تفاعلية iOS 17+).
struct TasbihIntent: AppIntent {
    static var title: LocalizedStringResource = "سبّح"
    static var description = IntentDescription("يزيد عدّاد التسبيح واحدًا")
    func perform() async throws -> some IntentResult {
        TasbihStore.increment()
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        return .result()
    }
}

// ويدجت التسبيح: الضغط يعدّ مباشرة
struct TasbihWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    private let phrases = ["سبحان الله", "الحمد لله", "الله أكبر", "لا إله إلا الله"]
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            Button(intent: TasbihIntent()) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }
    private var content: some View {
        GeometryReader { geo in
            let s = family == .accessoryCircular ? 1
                : min(2.2, max(0.85, min(geo.size.width, geo.size.height) / 128))
            let accent = WTheme.accent(entry.snapshot)
            let stage = min(entry.snapshot.tasbihStage, 3)
            let target = stage == 3 ? 1 : 33
            VStack(spacing: 3 * s) {
                if family != .accessoryCircular {
                    Text("📿").font(.system(size: 20 * s))
                }
                Text(phrases[stage])
                    .font(family == .accessoryCircular
                          ? .system(size: 14, weight: .bold)
                          : .system(size: 19 * s, weight: .bold))
                    .foregroundColor(accent).lineLimit(1)
                    .minimumScaleFactor(family == .accessoryCircular ? 0.55 : 0.65)
                Text("\(entry.snapshot.tasbihCount)")
                    .font(.system(size: family == .accessoryCircular ? 28 : 44 * s,
                                  weight: .bold, design: .rounded))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.45)
                if family != .accessoryCircular {
                    Text(entry.snapshot.english ? "of \(target) • tap to count"
                                                : "من \(target) • اضغط للتسبيح")
                        .font(.system(size: 12 * s)).foregroundColor(WTheme.muted)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
        }
    }
}

/// ضغطة ويدجت الاستغفار تعدّ بدون فتح التطبيق وبدون حد.
struct IstighfarIntent: AppIntent {
    static var title: LocalizedStringResource = "استغفر"
    static var description = IntentDescription("يزيد عدّاد استغفر الله واحدًا")
    func perform() async throws -> some IntentResult {
        IstighfarStore.increment()
        WidgetCenter.shared.reloadTimelines(ofKind: "Istighfar")
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        return .result()
    }
}
/// زر الإعادة (السهم) يرجّع عدّاد الاستغفار لصفر.
struct IstighfarResetIntent: AppIntent {
    static var title: LocalizedStringResource = "إعادة الاستغفار"
    static var description = IntentDescription("يرجّع عدّاد استغفر الله لصفر")
    func perform() async throws -> some IntentResult {
        IstighfarStore.reset()
        WidgetCenter.shared.reloadTimelines(ofKind: "Istighfar")
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        return .result()
    }
}

// ويدجت «استغفر الله»: مثل المسبحة، عدّ مفتوح وزر إعادة لصفر
struct IstighfarWidgetView: View {
    let entry: Entry
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            ZStack(alignment: .topTrailing) {
                Button(intent: IstighfarIntent()) { content }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                Button(intent: IstighfarResetIntent()) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.bold())
                        .foregroundColor(WTheme.inkOnGold)
                        .frame(width: 30, height: 30)
                        .background(WTheme.accent(entry.snapshot))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.snapshot.english ? "Reset" : "إعادة لصفر")
            }
        } else {
            content
        }
    }
    private var content: some View {
        GeometryReader { geo in
            let s = min(2.2, max(0.85, min(geo.size.width, geo.size.height) / 128))
            let accent = WTheme.accent(entry.snapshot)
            VStack(spacing: 3 * s) {
                Text("📿").font(.system(size: 20 * s))
                Text(entry.snapshot.english ? "Astaghfirullah" : "استغفر الله")
                    .font(.system(size: 19 * s, weight: .bold)).foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text("\(entry.snapshot.istighfarCount)")
                    .font(.system(size: 44 * s, weight: .bold, design: .rounded))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.45)
                Text(entry.snapshot.english ? "tap to count • no limit"
                                            : "اضغط للعدّ • بدون حد")
                    .font(.system(size: 12 * s)).foregroundColor(WTheme.muted)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
        }
    }
}

// ويدجتات شاشة القفل: صلاة جاية/وقت/عدّاد/هجري
struct LockRectView: View {
    let entry: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: entry.next.index >= 4 ? "moon.fill" : "sun.max.fill")
                Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot))")
                    .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.8)
            }
            HStack(spacing: 6) {
                Text(entry.next.date, style: .timer)
                    .font(.subheadline.bold()).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(wHijri(entry)).font(.caption)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}
struct LockCircleView: View {
    let entry: Entry
    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: entry.next.index >= 4 ? "moon.fill" : "sun.max.fill")
            Text(wTime(entry.next.date, entry.snapshot))
                .font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(wName(entry)).font(.caption2.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
struct LockInlineView: View {
    let entry: Entry
    var body: some View {
        Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot)) • \(wHijri(entry))")
    }
}


// ويدجت كار بلاي (iOS 26): كار بلاي يستخدم عائلة systemSmall
// ويكبّرها على شاشة السيارة، فالمحتوى لمحة واحدة بخط كبير:
// المدينة، الصلاة القادمة/الإقامة ووقتها، والعدّاد، والشروق/الغروب.
struct CarPlayWidgetView: View {
    let entry: Entry
    var body: some View {
        let accent = WTheme.accent(entry.snapshot)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text("📍 \(entry.snapshot.city)")
                    .font(.caption.bold()).foregroundColor(WTheme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let w = entry.weather {
                    Text(w.text(english: entry.snapshot.english))
                        .font(.caption.bold()).foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            Text(entry.next.isIqama
                 ? (entry.snapshot.english ? "Iqama" : "إقامة")
                 : (entry.snapshot.english ? "Next prayer" : "الصلاة القادمة"))
                .font(.caption.bold()).foregroundColor(accent)
                .lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(prayerEmoji[entry.next.index]).font(.title3)
                Text(wName(entry))
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(wTime(entry.next.date, entry.snapshot))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(WTheme.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 4) {
                Image(systemName: "timer").font(.caption.bold())
                Text(entry.next.date, style: .timer)
                    .font(.title3.bold().monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundColor(accent)
            HStack(spacing: 8) {
                Text("\(entry.snapshot.english ? "Sunrise" : "الشروق") \(wTime(entry.times.dates[1], entry.snapshot))")
                Text("\(entry.snapshot.english ? "Maghrib" : "المغرب") \(wTime(entry.times.dates[4], entry.snapshot))")
            }
            .font(.caption2).foregroundColor(WTheme.muted)
            .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct SmallWidget: Widget {
    var body: some WidgetConfiguration {
        // ويدجت كار بلاي المخصص هو المهيأ للسيارة بخط كبير.
        StaticConfiguration(kind: "SmallPrayer", provider: Provider()) { entry in
            SmallWidgetView(entry: entry).widgetBackground()
        }
        .configurationDisplayName("الصلاة القادمة – صغير")
        .description("اليوم والتاريخان الميلادي والهجري والصلاة القادمة والعدّاد والمدينة")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
    }
}
struct CarPlayWidget: Widget {
    var body: some WidgetConfiguration {
        // دعم كار بلاي الرسمي للويدجتات (iOS 26): عائلة
        // systemSmall وحدها، بلا entitlement وبلا تطبيق كار بلاي.
        StaticConfiguration(kind: "CarPlayPrayer", provider: Provider()) { entry in
            CarPlayWidgetView(entry: entry).carPlayWidgetBackground()
        }
        .configurationDisplayName("الصلاة القادمة – كار بلاي")
        .description("لمحة كبيرة للسيارة: الصلاة القادمة ووقتها والعدّاد والمدينة")
        .supportedFamilies([.systemSmall])
    }
}
struct TimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayTimes", provider: Provider()) { entry in
            TimesWidgetView(entry: entry).widgetBackground()
        }
        .configurationDisplayName("مواقيت اليوم")
        .description("مواقيت الصلوات الخمس والعدّاد")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}
struct TasbihWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Tasbih", provider: CounterProvider()) { entry in
            TasbihEntryView(entry: entry)
        }
        .configurationDisplayName("المسبحة")
        .description("اضغط الويدجت للتسبيح بدون فتح التطبيق")
        .supportedFamilies([.systemSmall, .systemExtraLarge, .accessoryCircular])
    }
}
struct TasbihEntryView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        if family == .accessoryCircular {
            // شاشة القفل: المسبحة تبقى زي ما هي تعرض الاستغفار
            // بعدّاده المشترك (طلب عمر الأخير)، بخط أكبر.
            // ويدجت الاستغفار محذوف من شاشة القفل حتى لا يتكرر.
            LockIstighfarView(entry: entry)
        } else {
            TasbihWidgetView(entry: entry).widgetBackground()
        }
    }
}

/// استغفار شاشة القفل الدائري: الضغط يعدّ بدون فتح التطبيق،
/// والعدّاد نفسه المشترك مع ويدجت الاستغفار الخارجي والتطبيق.
/// بلا سهم إعادة هنا (طلب عمر): التصفير من سهم الويدجت
/// الخارجي فقط، والمساحة المحررة للخط الأكبر.
struct LockIstighfarView: View {
    let entry: Entry
    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            Button(intent: IstighfarIntent()) { content }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        } else {
            content
        }
    }
    private var content: some View {
        // متناسق ومتوازن ومستغل مساحة الدائرة كلها: نص واضح
        // وعدد أكبر منه بمرتين تقريبًا، في شاشة القفل ومعاينة
        // المنتقي معًا (نفس العرض)، مع تقليص تلقائي نظيف
        // للأرقام الكبيرة حتى لا يُقص شيء.
        VStack(spacing: 1) {
            Text(entry.snapshot.english ? "Astaghfirullah" : "استغفر الله")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(WTheme.accent(entry.snapshot))
                .lineLimit(1).minimumScaleFactor(0.5)
                .allowsTightening(true)
            Text("\(entry.snapshot.istighfarCount)")
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .foregroundColor(WTheme.text)
                .lineLimit(1).minimumScaleFactor(0.3)
                .allowsTightening(true)
        }
        .padding(.horizontal, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}
struct IstighfarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Istighfar", provider: CounterProvider()) { entry in
            IstighfarEntryView(entry: entry)
        }
        .configurationDisplayName("استغفر الله")
        .description("اضغط الويدجت للعدّ بدون حد وبدون فتح التطبيق، والسهم للإعادة لصفر")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
    }
}
struct IstighfarEntryView: View {
    let entry: Entry
    var body: some View {
        // الشاشة الرئيسية فقط؛ شاشة القفل فيها المسبحة (استغفار)
        // حتى لا يتكرر الاستغفار في المنتقي.
        IstighfarWidgetView(entry: entry).widgetBackground()
    }
}
struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockPrayer", provider: Provider()) { entry in
            LockEntryView(entry: entry)
        }
        .configurationDisplayName("الصلاة القادمة – شاشة القفل")
        .description("الصلاة القادمة ووقتها والعدّاد والتاريخ الهجري")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
struct LockEntryView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        switch family {
        case .accessoryRectangular: LockRectView(entry: entry)
        case .accessoryInline: LockInlineView(entry: entry)
        default: LockCircleView(entry: entry)
        }
    }
}




@main
struct AlMuadhinWidgetBundle: WidgetBundle {
    var body: some Widget {
        SmallWidget()
        CarPlayWidget()
        TimesWidget()
        TasbihWidget()
        IstighfarWidget()
        LockWidget()
    }
}
