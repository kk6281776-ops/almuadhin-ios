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
    func placeholder(in context: Context) -> Entry { make(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make(Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // الطقس الصغير: جلب عند تحديث الويدجت إن قدم الكاش
        // (30 دقيقة)، والفشل صامت ويُعرض الكاش أو يختفي.
        let s = SharedStore.load()
        Task {
            await WeatherStore.refreshIfNeeded(lat: s.lat, lng: s.lng)
            let now = Date()
            var entries: [Entry] = []
            // كل 5 دقائق لست ساعات حتى يتحرك العدّاد، ثم تحديث
            for i in 0..<72 {
                entries.append(make(now.addingTimeInterval(Double(i) * 300)))
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }
    private func make(_ date: Date) -> Entry {
        let s = SharedStore.load()
        let tz = TimeZone(identifier: s.timeZoneID) ?? .current
        return Entry(date: date, snapshot: s,
                     next: NextPrayer.current(snapshot: s, now: date),
                     times: DayTimes.compute(snapshot: s, on: date),
                     hijri: Hijri.from(date: date, timeZone: tz, adjust: s.hijriAdjust),
                     weather: WeatherStore.displayable(lat: s.lat, lng: s.lng))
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
struct SmallWidgetView: View {
    let entry: Entry
    var body: some View {
        let accent = WTheme.accent(entry.snapshot)
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(wWeekday(entry)).font(.caption.bold()).foregroundColor(accent)
                Text(wGregorian(entry)).font(.caption2).foregroundColor(WTheme.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Text(wHijri(entry)).font(.caption2).foregroundColor(WTheme.muted)
            HStack(spacing: 4) {
                Text(prayerEmoji[entry.next.index])
                Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot))")
                    .font(.subheadline.bold()).foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(entry.next.date, style: .timer)
                .font(.headline.bold().monospacedDigit()).foregroundColor(accent)
            HStack(spacing: 4) {
                Text("📍 \(entry.snapshot.city)").font(.caption2)
                    .foregroundColor(WTheme.muted).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let w = entry.weather {
                    Text(w.text(english: entry.snapshot.english))
                        .font(.caption2.bold()).foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// ويدجت مواقيت اليوم: بطاقات كما أندرويد، والقادمة بالذهبي،
// مضغوطة حتى لا تُقص في أي حجم (الوسط عمودان، الكبير عمود واحد)
struct TimesWidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        let accent = WTheme.accent(entry.snapshot)
        let large = family == .systemLarge
        VStack(spacing: large ? 5 : 4) {
            HStack(spacing: 4) {
                Text("📍 \(entry.snapshot.city)")
                    .font(large ? .headline : .caption.bold())
                    .foregroundColor(WTheme.text).lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let w = entry.weather {
                    // الكبير بالوصف، والمتوسط أيقونة ودرجة فقط حتى لا يزدحم
                    Text(w.text(english: entry.snapshot.english, withDesc: large))
                        .font(large ? .subheadline.bold() : .caption.bold())
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 2)
                Text(wHijri(entry)).font(.caption2).foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            if large {
                ForEach(PrayerCalc.prayers, id: \.self) { i in
                    card(i, accent, large: true)
                }
            } else {
                ForEach([0, 2, 4], id: \.self) { i in
                    HStack(spacing: 6) {
                        card(i, accent, large: false)
                        card(i + 1, accent, large: false)
                    }
                }
            }
            HStack {
                Text(entry.next.isIqama
                     ? (entry.snapshot.english ? "Iqama \(wName(entry))" : "إقامة \(wName(entry))")
                     : (entry.snapshot.english ? "Adhan \(wName(entry))" : "أذان \(wName(entry))"))
                    .lineLimit(1)
                Spacer()
                Text(entry.next.date, style: .timer).monospacedDigit()
            }
            .font(large ? .headline : .caption.bold())
            .foregroundColor(WTheme.inkOnGold)
            .padding(.horizontal, 10).padding(.vertical, large ? 6 : 3)
            .background(accent).cornerRadius(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    @ViewBuilder
    private func card(_ i: Int, _ accent: Color, large: Bool) -> some View {
        let isNext = i == entry.next.index
        HStack(spacing: 3) {
            Text("\(prayerEmoji[i]) \(entry.snapshot.english ? PrayerCalc.namesEN[i] : PrayerCalc.names[i])")
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 2)
            if isNext && large {
                Text(entry.next.isIqama
                     ? (entry.snapshot.english ? "Iqama" : "إقامة")
                     : (entry.snapshot.english ? "Next" : "القادمة"))
                    .font(.caption2.bold())
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(accent).foregroundColor(WTheme.inkOnGold)
                    .cornerRadius(8)
            }
            Text(wTime(entry.times.dates[i], entry.snapshot)).monospacedDigit()
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(large ? .headline : .caption)
        .foregroundColor(isNext ? accent : WTheme.text)
        .padding(.horizontal, large ? 10 : 7)
        .padding(.vertical, large ? 5 : 4)
        .frame(maxWidth: .infinity)
        .background(isNext ? WTheme.soft : WTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 10)
            .stroke(isNext ? accent : WTheme.stroke, lineWidth: 1))
        .cornerRadius(10)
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
        let accent = WTheme.accent(entry.snapshot)
        let stage = min(entry.snapshot.tasbihStage, 3)
        let target = stage == 3 ? 1 : 33
        return VStack(spacing: 2) {
            if family != .accessoryCircular {
                Text("📿").font(.headline)
            }
            Text(phrases[stage])
                .font(family == .accessoryCircular
                      ? .system(size: 14, weight: .bold) : .headline)
                .foregroundColor(accent).lineLimit(1)
                .minimumScaleFactor(family == .accessoryCircular ? 0.55 : 0.7)
            Text("\(entry.snapshot.tasbihCount)")
                .font(.system(size: family == .accessoryCircular ? 28 : 34,
                              weight: .bold, design: .rounded))
                .foregroundColor(WTheme.text)
                .lineLimit(1).minimumScaleFactor(0.5)
            if family != .accessoryCircular {
                Text(entry.snapshot.english ? "of \(target) • tap to count"
                                            : "من \(target) • اضغط للتسبيح")
                    .font(.caption2).foregroundColor(WTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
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
                        .frame(width: 26, height: 26)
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
        let accent = WTheme.accent(entry.snapshot)
        return VStack(spacing: 2) {
            Text("📿").font(.headline)
            Text(entry.snapshot.english ? "Astaghfirullah" : "استغفر الله")
                .font(.headline).foregroundColor(accent)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text("\(entry.snapshot.istighfarCount)")
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundColor(WTheme.text)
                .lineLimit(1).minimumScaleFactor(0.5)
            Text(entry.snapshot.english ? "tap to count • no limit"
                                        : "اضغط للعدّ • بدون حد")
                .font(.caption2).foregroundColor(WTheme.muted)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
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
        // الصغير الكثيف غير مهيأ لكار بلاي؛ ويدجت كار بلاي
        // المخصص هو المهيأ، فيُعلَّم هذا disfavored في iOS 26+.
        StaticConfiguration(kind: "SmallPrayer", provider: Provider()) { entry in
            SmallWidgetView(entry: entry).widgetBackground()
        }
        .configurationDisplayName("الصلاة القادمة – صغير")
        .description("اليوم والتاريخان الميلادي والهجري والصلاة القادمة والعدّاد والمدينة")
        .supportedFamilies([.systemSmall])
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
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
struct TasbihWidget: Widget {
    var body: some WidgetConfiguration {
        // العدّ بالنقر غير مناسب أثناء القيادة: disfavored لكار بلاي.
        StaticConfiguration(kind: "Tasbih", provider: CounterProvider()) { entry in
            TasbihEntryView(entry: entry)
        }
        .configurationDisplayName("المسبحة")
        .description("اضغط الويدجت للتسبيح بدون فتح التطبيق")
        .supportedFamilies([.systemSmall, .accessoryCircular])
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
        // العدّ بالنقر غير مناسب أثناء القيادة: disfavored لكار بلاي.
        StaticConfiguration(kind: "Istighfar", provider: CounterProvider()) { entry in
            IstighfarEntryView(entry: entry)
        }
        .configurationDisplayName("استغفر الله")
        .description("اضغط الويدجت للعدّ بدون حد وبدون فتح التطبيق، والسهم للإعادة لصفر")
        .supportedFamilies([.systemSmall])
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

@available(iOSApplicationExtension 26.0, *)
struct SmallWidgetCarPlayDisfavored: Widget {
    var body: some WidgetConfiguration {
        // الصغير الكثيف غير مهيأ لكار بلاي؛ ويدجت كار بلاي
        // المخصص هو المهيأ، فيُعلَّم هذا disfavored في iOS 26+.
        StaticConfiguration(kind: "SmallPrayer", provider: Provider()) { entry in
            SmallWidgetView(entry: entry).widgetBackground()
        }
        .configurationDisplayName("الصلاة القادمة – صغير")
        .description("اليوم والتاريخان الميلادي والهجري والصلاة القادمة والعدّاد والمدينة")
        .supportedFamilies([.systemSmall])
        .disfavoredLocations([.carPlay], for: [.systemSmall])
    }
}

@available(iOSApplicationExtension 26.0, *)
struct TasbihWidgetCarPlayDisfavored: Widget {
    var body: some WidgetConfiguration {
        // العدّ بالنقر غير مناسب أثناء القيادة: disfavored لكار بلاي.
        StaticConfiguration(kind: "Tasbih", provider: CounterProvider()) { entry in
            TasbihEntryView(entry: entry)
        }
        .configurationDisplayName("المسبحة")
        .description("اضغط الويدجت للتسبيح بدون فتح التطبيق")
        .supportedFamilies([.systemSmall, .accessoryCircular])
        .disfavoredLocations([.carPlay], for: [.systemSmall])
    }
}

@available(iOSApplicationExtension 26.0, *)
struct IstighfarWidgetCarPlayDisfavored: Widget {
    var body: some WidgetConfiguration {
        // العدّ بالنقر غير مناسب أثناء القيادة: disfavored لكار بلاي.
        StaticConfiguration(kind: "Istighfar", provider: CounterProvider()) { entry in
            IstighfarEntryView(entry: entry)
        }
        .configurationDisplayName("استغفر الله")
        .description("اضغط الويدجت للعدّ بدون حد وبدون فتح التطبيق، والسهم للإعادة لصفر")
        .supportedFamilies([.systemSmall])
        .disfavoredLocations([.carPlay], for: [.systemSmall])
    }
}

@main
struct AlMuadhinWidgetBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOSApplicationExtension 26.0, *) {
            SmallWidgetCarPlayDisfavored()
        } else {
            SmallWidget()
        }
        CarPlayWidget()
        TimesWidget()
        if #available(iOSApplicationExtension 26.0, *) {
            TasbihWidgetCarPlayDisfavored()
        } else {
            TasbihWidget()
        }
        if #available(iOSApplicationExtension 26.0, *) {
            IstighfarWidgetCarPlayDisfavored()
        } else {
            IstighfarWidget()
        }
        LockWidget()
    }
}
