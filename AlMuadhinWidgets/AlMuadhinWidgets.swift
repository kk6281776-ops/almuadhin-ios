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
    /// خيارات تحرير هذا الويدجت بالضغط المطول (لكل ويدجت
    /// على حدة، يحفظها النظام لكل نسخة موضوعة).
    var config = WidgetConfig()
}

/// خيارات ويدجت واحد من تحريره بالضغط المطول: لونه وخيارات
/// إظهار/إخفاء عناصره. الافتراضي هو شكل الويدجت الحالي تمامًا.
struct WidgetConfig {
    var colorName = "app"
    var showCity = true
    var showWeather = true
    var showHijri = true
    var showCountdown = true
    var showIqama = true
    var showHint = true
    var showReset = true
    var showSunTimes = true
    /// «خلفية زجاجية» من تحرير الويدجت بالضغط المطول
    /// (طلب عمر): يختارها المستخدم لكل ويدجت على حدة أو
    /// يلغيها؛ مفعّلة = خامة زجاجية بلا إطار ولا حدود
    /// بطاقات ولا أسود صلب، ملغاة = الداكنة كما هي.
    /// نسخ «زجاجي» أصلًا يبدأ خيارها مفعّلًا.
    var glassBackground = false
    /// لون هذا الويدجت وحده؛ «لون التطبيق» هو لون التمييز
    /// المختار في إعدادات التطبيق كما كان.
    func accent(_ s: WidgetSnapshot) -> Color {
        switch colorName {
        case "gold": return WTheme.gold
        case "white": return WTheme.text
        case "green": return Color(red: 0.35, green: 0.85, blue: 0.45)
        case "blue": return Color(red: 0.40, green: 0.70, blue: 1.00)
        case "pink": return Color(red: 1.00, green: 0.55, blue: 0.70)
        case "purple": return Color(red: 0.75, green: 0.60, blue: 1.00)
        case "orange": return Color(red: 1.00, green: 0.65, blue: 0.30)
        default: return WTheme.accent(s)
        }
    }
    /// لون شاشة القفل: النظام يتحكم بلونها الشفاف، فلا يطبق
    /// إلا لون اختاره المستخدم صراحة في تحرير الويدجت.
    func lockColor(_ s: WidgetSnapshot) -> Color? {
        colorName == "app" ? nil : accent(s)
    }
}

/// ألوان تحرير الويدجت بالضغط المطول.
enum WidgetColorChoice: String, AppEnum {
    case app, gold, white, green, blue, pink, purple, orange
    static var typeDisplayRepresentation =
        TypeDisplayRepresentation(name: "اللون")
    static var caseDisplayRepresentations: [WidgetColorChoice: DisplayRepresentation] = [
        .app: "لون التطبيق",
        .gold: "ذهبي",
        .white: "أبيض",
        .green: "أخضر",
        .blue: "أزرق",
        .pink: "وردي",
        .purple: "بنفسجي",
        .orange: "برتقالي",
    ]
}

struct Provider: TimelineProvider {
    /// المعاينة مدخل حقيقي محسوب من اللقطة المشتركة نفسها:
    /// المعاينة الوهمية السابقة كانت تظهر هيكلًا رماديًا
    /// فارغًا على الشاشة الرئيسية كلما تأخر الخط الزمني أو
    /// سقط الامتداد، فصارت المعاينة بيانات فعلية خفيفة
    /// (قراءة واحدة وحساب مواقيت يوم واحد، بلا شبكة).
    func placeholder(in context: Context) -> Entry {
        // معاينة خفيفة محسوبة من الافتراضيات فقط، بلا قراءة
        // تخزين مشترك: إن تأخر الخط الزمني أو غابت مجموعة
        // التطبيق عن شهادة التوقيع ظهرت بيانات حقيقية لا
        // هيكل رمادي فارغ.
        let s = WidgetSnapshot()
        return make(Date(), context: ContextBox(snapshot: s, weather: nil))
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make(Date(), context: makeContext()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(makeTimeline(config: WidgetConfig()))
    }
    func makeTimeline(config: WidgetConfig) -> Timeline<Entry> {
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
        let entries = dates.map { make($0, context: ctx, config: config) }
        // بلا أي شبكة وبلا إعادة تحميل من داخل الامتداد:
        // جلب الطقس وإعادة التحميل من الويدجت كانا يستهلكان
        // ميزانية تحديث الويدجتات وقد يتركانها على الهيكل
        // الرمادي. التطبيق يجلب الطقس عند فتحه ويعيد تحميل
        // الويدجتات، والويدجت يقرأ الكاش فقط.
        return Timeline(entries: entries,
                        policy: .after(now.addingTimeInterval(30 * 60)))
    }
    func snapshotEntry(config: WidgetConfig) -> Entry {
        make(Date(), context: makeContext(), config: config)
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
    private func make(_ date: Date, context ctx: ContextBox,
                      config: WidgetConfig = WidgetConfig()) -> Entry {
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
                     weather: ctx.weather, config: config)
    }
}

/// مزوّد خفيف لويدجتات العدّ (المسبحة/الاستغفار): مدخل واحد
/// من اللقطة المشتركة فقط، بلا جلب طقس وبلا حساب مواقيت وبلا
/// 72 مدخلًا. هذا كان سبب بطء الاستجابة للنقر: كل ضغطة كانت
/// تعيد بناء الخط الزمني الثقيل (طقس شبكي + مواقيت) قبل ظهور
/// العدد الجديد. الآن النقر يزيد العدّاد ويعيد التحميل فورًا.
struct CounterProvider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        // بلا قراءة تخزين: عدّاد صفر حقيقي بدل هيكل رمادي
        let now = Date()
        return Entry(date: now, snapshot: WidgetSnapshot(),
                     next: NextPrayer(index: 0, date: now, isIqama: false),
                     times: DayTimes(dates: Array(repeating: now, count: 6),
                                     minutes: []),
                     hijri: (1448, 0, 1), weather: nil, config: WidgetConfig())
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(makeTimeline(config: WidgetConfig()))
    }
    func makeTimeline(config: WidgetConfig) -> Timeline<Entry> {
        Timeline(entries: [make(config: config)], policy: .never)
    }
    func make(config: WidgetConfig = WidgetConfig()) -> Entry {
        let now = Date()
        return Entry(date: now, snapshot: SharedStore.load(),
                     next: NextPrayer(index: 0, date: now, isIqama: false),
                     times: DayTimes(dates: Array(repeating: now, count: 6),
                                     minutes: []),
                     hijri: (1448, 0, 1), weather: nil, config: config)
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
/// إزالة الخلفية فعليًا بالطريقة الرسمية في WidgetKit —
/// حاوية خلفية فارغة تمامًا. هذه لشاشة القفل وكار بلاي
/// فقط، حيث يزيلها النظام فعليًا (vibrant/StandBy/CarPlay).
/// في الشاشة الرئيسية الافتراضية (fullColor) فرض النظام
/// سطحًا أسود/معتمًا فوق الحاوية الفارغة فظهرت سوداء
/// (ملاحظة عمر)، فلا تُستخدم هناك.
struct TransparentWidgetBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { }
        } else {
            content
        }
    }
}
/// الخلفية الزجاجية في الشاشة الرئيسية (إصلاح 1.68):
/// كانت خامة Material.ultraThinMaterial، لكن الويدجت يُرسم
/// لقطة بلا خلفية شاشة خلفه يموّهها، فرسمها النظام سطحًا
/// معتمًا داكنًا لا يختلف عن الخلفية العادية — قال عمر
/// «خلفية زجاجية ما تشتغل». صارت الآن طبقات شفافة صريحة:
/// صبغة زجاج مدخّن شفافة فوقها لمعة قطرية بيضاء، فيظهر
/// الفرق فورًا عند التفعيل في أي مظهر، وتُظهر خلفية
/// الشاشة من خلالها حيث يسمح النظام (Clear/Tinted)،
/// بلا إطار وبلا حدود وبلا ظل وبلا أسود صلب. ليست شفافية
/// كاملة في الافتراضي: iOS لا يسمح بذلك لويدجت واحد،
/// والشفافية الحقيقية هناك قرار مظهر النظام كله. ومع
/// `containerBackgroundRemovable(true)` في كل الويدجتات
/// يزيل النظام هذه الخلفية في accented/Clear وStandBy
/// حيث يدعم الإزالة.
struct GlassWidgetBackground: ViewModifier {
    /// طبقات الزجاج نفسها لكل الأنظمة: صبغة مدخّنة شفافة
    /// ولمعة قطرية، بلا Material يُرسم معتمًا في الويدجت.
    private var glassLayers: some View {
        ZStack {
            Rectangle()
                .fill(Color(red: 0.10, green: 0.10, blue: 0.11)
                    .opacity(0.42))
            LinearGradient(
                colors: [Color.white.opacity(0.30),
                         Color.white.opacity(0.08),
                         Color.white.opacity(0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing)
        }
    }
    func body(content: Content) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) { glassLayers }
        } else {
            content.background(glassLayers)
        }
    }
}
extension View {
    func widgetBackground() -> some View { modifier(WidgetBackground()) }
    /// خلفية ويدجت الشاشة الرئيسية: «خلفية زجاجية» عند
    /// تفعيلها في تحرير الويدجت، بلا إطار ولا أسود صلب،
    /// وملغاةً الداكنة كما هي. (القفل له الإزالة الفارغة
    /// الرسمية أدناه، لا الزجاج.)
    @ViewBuilder
    func widgetBackground(glass: Bool) -> some View {
        if glass {
            modifier(GlassWidgetBackground())
        } else {
            widgetBackground()
        }
    }
    func transparentWidgetBackground() -> some View {
        // شاشة القفل فقط: إزالة فارغة رسمية
        // يزيلها النظام هناك، بلا إطار وبلا هالة داكنة.
        modifier(TransparentWidgetBackground())
    }
    /// خلفية ويدجت كار بلاي: قابلة للإزالة حتى يعرضها كار بلاي
    /// بألوان كاملة وبدون خلفية كما توصي آبل (iOS 17+).
    @ViewBuilder
    func carPlayWidgetBackground(glass: Bool = false) -> some View {
        if glass {
            modifier(GlassWidgetBackground())
        } else if #available(iOSApplicationExtension 17.0, *) {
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
/// اسم الصلاة القادمة المستقل: الجمعة ظهرًا «صلاة الجمعة».
func wName(_ e: Entry) -> String {
    PrayerCalc.displayName(e.next.index, on: e.next.date,
        timeZone: TimeZone(identifier: e.snapshot.timeZoneID) ?? .current,
        english: e.snapshot.english)
}
/// الاسم القصير داخل عبارة: «أذان الجمعة»/«إقامة الجمعة».
func wShortName(_ e: Entry) -> String {
    PrayerCalc.shortName(e.next.index, on: e.next.date,
        timeZone: TimeZone(identifier: e.snapshot.timeZoneID) ?? .current,
        english: e.snapshot.english)
}
/// عبارة المرحلة كاملة: في الإقامة «إقامة الجمعة» يوم
/// الجمعة (لا «صلاة الجمعة» وحدها ولا «الإقامة» منفصلة
/// عنها)، و«إقامة الظهر» بقية الأيام؛ وقبلها «أذان …».
func wPhaseName(_ e: Entry) -> String {
    if e.next.isIqama {
        return e.snapshot.english ? "Iqama \(wShortName(e))"
                                  : "إقامة \(wShortName(e))"
    }
    return e.snapshot.english ? "Adhan \(wShortName(e))"
                              : "أذان \(wShortName(e))"
}
/// الاسم المعروض للصلاة القادمة: في مرحلة الإقامة العبارة
/// كاملة «إقامة الجمعة»، وقبل الأذان الاسم المستقل
/// («صلاة الجمعة» الجمعة، «الظهر» بقية الأيام).
func wNextLabel(_ e: Entry) -> String {
    e.next.isIqama ? wPhaseName(e) : wName(e)
}
/// اسم بطاقة في مواقيت اليوم بتاريخ وقتها نفسه.
func wCardName(_ e: Entry, _ i: Int) -> String {
    PrayerCalc.displayName(i, on: e.times.dates[i],
        timeZone: TimeZone(identifier: e.snapshot.timeZoneID) ?? .current,
        english: e.snapshot.english)
}
func wHijri(_ e: Entry) -> String {
    let month = min(11, max(0, e.hijri.1))
    let m = e.snapshot.english ? Hijri.monthsEN[month] : Hijri.months[month]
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
// العائلة الكبيرة جدًا على الآيباد عريضة (نحو ضعف العرض)،
// فتخطيطها عمودان يملآن العرض والارتفاع بخطوط من الارتفاع
// الفعلي، بدل نصوص صغيرة متفرقة على الأطراف وفراغات ضخمة.
// والمربع الصغير خطوطه من حجمه الفعلي وتتوزع على ارتفاعه.
struct SmallWidgetView: View {
    let entry: Entry
    var transparent = false
    @Environment(\.widgetRenderingMode) private var renderingMode
    var body: some View {
        GeometryReader { geo in
            if geo.size.width > geo.size.height * 1.35 {
                wide(geo.size)
            } else {
                square(geo.size)
            }
        }
    }

    private func square(_ size: CGSize) -> some View {
        let m = min(size.width, size.height)
        let s = min(1.9, max(0.85, m / 112))
        let accent = entry.config.accent(entry.snapshot)
        return VStack(alignment: .leading, spacing: 3 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(wWeekday(entry))
                    .font(.system(size: 14 * s, weight: .bold)).foregroundColor(accent)
                Text(wGregorian(entry))
                    .font(.system(size: 11.5 * s)).foregroundColor(WTheme.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            if entry.config.showHijri {
                Text(wHijri(entry))
                    .font(.system(size: 11.5 * s)).foregroundColor(WTheme.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Text(prayerEmoji[entry.next.index])
                    .font(.system(size: 17 * s))
                Text("\(wNextLabel(entry)) \(wTime(entry.next.date, entry.snapshot))")
                    .font(.system(size: 17 * s, weight: .bold))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            if entry.config.showCountdown {
                Text(entry.next.date, style: .timer)
                    .font(.system(size: 23 * s, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.65)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                if entry.config.showCity {
                    Text("📍 \(entry.snapshot.city)")
                        .font(.system(size: 11.5 * s))
                        .foregroundColor(WTheme.muted).lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                Spacer(minLength: 2)
                if entry.config.showWeather, let w = entry.weather {
                    Text(w.text(english: entry.snapshot.english))
                        .font(.system(size: 11.5 * s, weight: .bold))
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.55)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .leading)
    }

    /// الكبير جدًا (آيباد): عمود تاريخ/مدينة/طقس وعمود صلاة
    /// قادمة بخطوط كبيرة من الارتفاع، يملآن الويدجت بتناسق.
    private func wide(_ size: CGSize) -> some View {
        let h = size.height
        let accent = entry.config.accent(entry.snapshot)
        return HStack(spacing: h * 0.07) {
            VStack(alignment: .leading, spacing: h * 0.035) {
                HStack(alignment: .firstTextBaseline, spacing: h * 0.03) {
                    Text(wWeekday(entry))
                        .font(.system(size: h * 0.085, weight: .bold))
                        .foregroundColor(accent)
                    Text(wGregorian(entry))
                        .font(.system(size: h * 0.065))
                        .foregroundColor(WTheme.muted)
                }
                .lineLimit(1).minimumScaleFactor(0.65)
                if entry.config.showHijri {
                    Text(wHijri(entry))
                        .font(.system(size: h * 0.065))
                        .foregroundColor(WTheme.muted)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                Spacer(minLength: 0)
                if entry.config.showCity {
                    Text("📍 \(entry.snapshot.city)")
                        .font(.system(size: h * 0.07, weight: .bold))
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                if entry.config.showWeather, let w = entry.weather {
                    Text(w.text(english: entry.snapshot.english, withDesc: true))
                        .font(.system(size: h * 0.07, weight: .bold))
                        .foregroundColor(accent)
                        .lineLimit(1).minimumScaleFactor(0.55)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !transparent && renderingMode == .fullColor {
                Rectangle().fill(WTheme.stroke)
                    .frame(width: 1.5)
                    .padding(.vertical, h * 0.04)
            }
            VStack(spacing: h * 0.04) {
                Text(entry.next.isIqama
                     ? (entry.snapshot.english ? "Iqama time" : "وقت الإقامة")
                     : (entry.snapshot.english ? "Next prayer" : "الصلاة القادمة"))
                    .font(.system(size: h * 0.07, weight: .bold))
                    .foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.65)
                HStack(spacing: h * 0.03) {
                    Text(prayerEmoji[entry.next.index])
                        .font(.system(size: h * 0.14))
                    Text(wNextLabel(entry))
                        .font(.system(size: h * 0.16, weight: .bold))
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Text(wTime(entry.next.date, entry.snapshot))
                    .font(.system(size: h * 0.15, weight: .bold,
                                  design: .rounded).monospacedDigit())
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if entry.config.showCountdown {
                    Text(entry.next.date, style: .timer)
                        .font(.system(size: h * 0.13, weight: .bold).monospacedDigit())
                        .foregroundColor(accent)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: size.width, height: size.height)
    }
}

// ويدجت مواقيت اليوم: بطاقات كما أندرويد، والقادمة بالذهبي.
// البطاقات تتمدد بالتساوي لتملأ ارتفاع الويدجت كله في كل
// حجم (متوسط/كبير، آيفون/آيباد) والخطوط تتناسب مع الحجم،
// بدل بطاقات صغيرة وفراغ ميت كبير في الويدجت الكبير.
struct TimesWidgetView: View {
    let entry: Entry
    var transparent = false
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    /// الشفاف (أو وضع شفاف/ملوّن النظام): بلا إطار ولا حدود
    /// ولا خلفيات بطاقات في كل الأحجام؛ الداكن كما هو.
    private var frameless: Bool {
        transparent || renderingMode != .fullColor
    }
    var body: some View {
        GeometryReader { geo in
            let extraLarge = family == .systemExtraLarge
            let large = family == .systemLarge || extraLarge
            let h = geo.size.height
            // أحجام متناسبة مع ارتفاع الويدجت الفعلي: الترويسة
            // والتذييل وخط البطاقة كلها من الارتفاع نفسه،
            // والبطاقات تتمدد بالتساوي لتملأ الباقي كله.
            let headerFont = extraLarge ? min(27, max(16, h * 0.072))
                : large ? min(21, max(13, h * 0.055))
                        : min(15, max(11, h * 0.085))
            let footerFont = extraLarge ? min(29, max(16, h * 0.078))
                : large ? min(23, max(14, h * 0.060))
                        : min(16, max(12, h * 0.095))
            let spacing: CGFloat = large ? max(6, h * 0.018) : 6
            let rows: CGFloat = extraLarge ? 2 : (large ? 5 : 3)
            let rowH = max(18, (h - headerFont * 1.3
                                 - (footerFont * 1.3 + 16)
                                 - spacing * (rows + 1)) / rows)
            let cardFont = extraLarge ? min(34, max(16, rowH * 0.24))
                : large ? min(30, max(16, rowH * 0.48))
                        : min(18, max(12, rowH * 0.60))
            let accent = entry.config.accent(entry.snapshot)
            VStack(spacing: spacing) {
                HStack(spacing: 4) {
                    if entry.config.showCity {
                        Text("📍 \(entry.snapshot.city)")
                            .font(.system(size: headerFont, weight: .bold))
                            .foregroundColor(WTheme.text).lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    Spacer(minLength: 2)
                    if entry.config.showWeather, let w = entry.weather {
                        Text(w.text(english: entry.snapshot.english, withDesc: large))
                            .font(.system(size: headerFont * 0.9, weight: .bold))
                            .foregroundColor(WTheme.text)
                            .lineLimit(1).minimumScaleFactor(0.55)
                    }
                    Spacer(minLength: 2)
                    if entry.config.showHijri {
                        Text(wHijri(entry))
                            .font(.system(size: headerFont * 0.78)).foregroundColor(accent)
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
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
                    Text(wPhaseName(entry))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    if entry.config.showCountdown {
                        Text(entry.next.date, style: .timer).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .font(.system(size: footerFont, weight: .bold))
                .foregroundColor(frameless ? accent : WTheme.inkOnGold)
                .padding(.horizontal, 12)
                .padding(.vertical, max(8, footerFont * 0.36))
                .background(frameless ? Color.clear : accent).cornerRadius(12)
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
            Text("\(prayerEmoji[i]) \(wCardName(entry, i))")
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength: 2)
            if large, entry.config.showIqama, let iqama = iqamaTime(i) {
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
                    .background(frameless ? Color.clear : accent)
                    .foregroundColor(frameless ? accent : WTheme.inkOnGold)
                    .cornerRadius(8)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(wTime(entry.times.dates[i], entry.snapshot)).monospacedDigit()
                .fontWeight(isNext ? .bold : .regular)
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .font(.system(size: font))
        .foregroundColor(isNext ? accent : WTheme.text)
        .padding(.horizontal, max(11, font * 0.5))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(frameless ? Color.clear
                    : (isNext ? WTheme.soft : WTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(frameless ? Color.clear
                    : (isNext ? accent : WTheme.stroke), lineWidth: 1))
        .cornerRadius(12)
    }

    @ViewBuilder
    private func bigCard(_ i: Int, _ accent: Color, font: CGFloat,
                         rowH: CGFloat) -> some View {
        let isNext = i == entry.next.index
        VStack(spacing: max(2, rowH * 0.05)) {
            Text("\(prayerEmoji[i]) \(wCardName(entry, i))")
                .font(.system(size: font, weight: isNext ? .bold : .regular))
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(wTime(entry.times.dates[i], entry.snapshot))
                .font(.system(size: min(62, max(22, rowH * 0.42)),
                              weight: .bold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(entry.config.showIqama ? (iqamaTime(i).map {
                    entry.snapshot.english ? "Iqama \($0)" : "الإقامة \($0)"
                 } ?? "—") : " ")
                .font(.system(size: font * 0.72))
                .foregroundColor(isNext ? accent : WTheme.muted)
                .lineLimit(1).minimumScaleFactor(0.65)
                .frame(height: font * 0.72 * 1.35)
        }
        .foregroundColor(isNext ? accent : WTheme.text)
        .padding(.horizontal, 8).padding(.vertical, rowH * 0.04)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(frameless ? Color.clear
                    : (isNext ? WTheme.soft : WTheme.card))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(frameless ? Color.clear
                    : (isNext ? accent : WTheme.stroke), lineWidth: 1))
        .cornerRadius(14)
    }
}

/// ضغطة ويدجت التسبيح تعدّ بدون فتح التطبيق (ويدجتات تفاعلية iOS 17+).
struct TasbihIntent: AppIntent {
    static var title: LocalizedStringResource = "سبّح"
    static var description = IntentDescription("يزيد عدّاد التسبيح واحدًا")
    func perform() async throws -> some IntentResult {
        TasbihStore.increment()
        // العادي والزجاجي معًا حتى يتحدث العدد فورًا في أي شكل
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        WidgetCenter.shared.reloadTimelines(ofKind: "TasbihTransparent")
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
            // العريض الكبير جدًا: المقياس من الارتفاع حتى
            // تكبر الخطوط وتملأ الويدجت، لا من أصغر بعد بسقف
            // صغير يترك فراغات جانبية ضخمة.
            let basis = geo.size.width > geo.size.height * 1.35
                ? geo.size.height : min(geo.size.width, geo.size.height)
            let s = family == .accessoryCircular ? 1
                : min(2.9, max(0.85, basis / 126))
            let accent = entry.config.accent(entry.snapshot)
            let stage = min(3, max(0, entry.snapshot.tasbihStage))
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
                if family != .accessoryCircular, entry.config.showHint {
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
        WidgetCenter.shared.reloadTimelines(ofKind: "IstighfarTransparent")
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        WidgetCenter.shared.reloadTimelines(ofKind: "TasbihTransparent")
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
        WidgetCenter.shared.reloadTimelines(ofKind: "IstighfarTransparent")
        WidgetCenter.shared.reloadTimelines(ofKind: "Tasbih")
        WidgetCenter.shared.reloadTimelines(ofKind: "TasbihTransparent")
        return .result()
    }
}

// ويدجت «استغفر الله»: مثل المسبحة، عدّ مفتوح وزر إعادة لصفر
struct IstighfarWidgetView: View {
    let entry: Entry
    var body: some View {
        GeometryReader { geo in
            // سهم الإعادة يكبر مع الويدجت (كان ٣٠ ثابتة تصغر
            // جدًا على الكبير جدًا في الآيباد).
            let buttonSize = min(72, max(30, min(geo.size.width,
                                                 geo.size.height) * 0.20))
            if #available(iOSApplicationExtension 17.0, *) {
                ZStack(alignment: .topTrailing) {
                    Button(intent: IstighfarIntent()) { content }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    if entry.config.showReset {
                    Button(intent: IstighfarResetIntent()) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: buttonSize * 0.45, weight: .bold))
                            .foregroundColor(WTheme.inkOnGold)
                            .frame(width: buttonSize, height: buttonSize)
                            .background(entry.config.accent(entry.snapshot))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(buttonSize * 0.16)
                    .accessibilityLabel(entry.snapshot.english ? "Reset" : "إعادة لصفر")
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            } else {
                content
            }
        }
    }
    private var content: some View {
        GeometryReader { geo in
            let basis = geo.size.width > geo.size.height * 1.35
                ? geo.size.height : min(geo.size.width, geo.size.height)
            let s = min(2.9, max(0.85, basis / 126))
            let accent = entry.config.accent(entry.snapshot)
            VStack(spacing: 4 * s) {
                Text("📿").font(.system(size: 20 * s))
                Text(entry.snapshot.english ? "Astaghfirullah" : "استغفر الله")
                    .font(.system(size: 19 * s, weight: .bold)).foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text("\(entry.snapshot.istighfarCount)")
                    .font(.system(size: 44 * s, weight: .bold, design: .rounded))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.45)
                if entry.config.showHint {
                    Text(entry.snapshot.english ? "tap to count • no limit"
                                                : "اضغط للعدّ • بدون حد")
                        .font(.system(size: 12 * s)).foregroundColor(WTheme.muted)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
        }
    }
}

// ويدجتات شاشة القفل: أيقونة التطبيق نفسها تظهر فيها
// (طلب عمر) بنفس طريقة الويدجت، صغيرة مدوّرة الزوايا
// بجانب النصوص دون مزاحمتها أو قصّها، مع صلاة جاية/وقت/
// عدّاد/هجري بخطوط تتناسب مع حجم العائلة الفعلي.
struct LockAppIcon: View {
    let size: CGFloat
    var body: some View {
        // شاشة القفل تلوّن الويدجتات عادة بلون واحد؛ من
        // iOS 18 نطلب إبقاء أيقونة التطبيق بألوانها كاملة
        // حتى تظهر كما هي، وقبلها يعرضها النظام ملوّنة.
        Group {
            if #available(iOSApplicationExtension 18.0, *) {
                Image("AppIconMark").resizable()
                    .widgetAccentedRenderingMode(.fullColor)
            } else {
                Image("AppIconMark").resizable()
            }
        }
        .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24,
                                    style: .continuous))
        .accessibilityHidden(true)
    }
}
struct LockRectView: View {
    let entry: Entry
    var body: some View {
        GeometryReader { geo in
            let s = min(1.7, max(0.85, geo.size.height / 72))
            HStack(spacing: 7 * s) {
                LockAppIcon(size: min(42 * s, geo.size.height * 0.58))
                VStack(alignment: .leading, spacing: 3 * s) {
                    HStack(spacing: 4 * s) {
                        Image(systemName: entry.next.index >= 4 ? "moon.fill" : "sun.max.fill")
                            .font(.system(size: 15 * s, weight: .bold))
                        Text("\(wNextLabel(entry)) \(wTime(entry.next.date, entry.snapshot))")
                            .font(.system(size: 16.5 * s, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    HStack(spacing: 6 * s) {
                        if entry.config.showCountdown {
                            Text(entry.next.date, style: .timer)
                                .font(.system(size: 15.5 * s, weight: .bold).monospacedDigit())
                                .lineLimit(1).minimumScaleFactor(0.65)
                        }
                        if entry.config.showHijri {
                            Text(wHijri(entry))
                                .font(.system(size: 12.5 * s))
                                .lineLimit(1).minimumScaleFactor(0.65)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: geo.size.width, height: geo.size.height,
                   alignment: .leading)
            .foregroundColor(entry.config.lockColor(entry.snapshot))
        }
    }
}
struct LockCircleView: View {
    let entry: Entry
    var body: some View {
        GeometryReader { geo in
            let m = min(geo.size.width, geo.size.height)
            VStack(spacing: m * 0.02) {
                LockAppIcon(size: m * 0.30)
                Text(wTime(entry.next.date, entry.snapshot))
                    .font(.system(size: m * 0.23, weight: .bold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(wNextLabel(entry))
                    .font(.system(size: m * 0.19, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .foregroundColor(entry.config.lockColor(entry.snapshot))
        }
    }
}
struct LockInlineView: View {
    let entry: Entry
    var body: some View {
        HStack(spacing: 4) {
            LockAppIcon(size: 15)
            Text(entry.config.showHijri
                 ? "\(wNextLabel(entry)) \(wTime(entry.next.date, entry.snapshot)) • \(wHijri(entry))"
                 : "\(wNextLabel(entry)) \(wTime(entry.next.date, entry.snapshot))")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// ويدجت كار بلاي (iOS 26): كار بلاي يستخدم عائلة systemSmall
// ويكبّرها على شاشة السيارة، فالمحتوى لمحة واحدة بخط كبير:
// المدينة والطقس، الصلاة القادمة/الإقامة ووقتها، والعدّاد،
// والشروق/المغرب. الخطوط والمسافات من حجم الويدجت الفعلي
// وتتوزع على ارتفاعه كله بلا قصّ وبلا فراغ ميت.
struct CarPlayWidgetView: View {
    let entry: Entry
    var body: some View {
        GeometryReader { geo in
            let s = min(2.4, max(0.8, min(geo.size.width, geo.size.height) / 158))
            let accent = entry.config.accent(entry.snapshot)
            VStack(alignment: .leading, spacing: 3.5 * s) {
                HStack(spacing: 4) {
                    if entry.config.showCity {
                        Text("📍 \(entry.snapshot.city)")
                            .font(.system(size: 13 * s, weight: .bold))
                            .foregroundColor(WTheme.muted)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 2)
                    if entry.config.showWeather, let w = entry.weather {
                        Text(w.text(english: entry.snapshot.english))
                            .font(.system(size: 13 * s, weight: .bold))
                            .foregroundColor(WTheme.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                Spacer(minLength: 0)
                Text(entry.next.isIqama
                     ? (entry.snapshot.english ? "Iqama time" : "وقت الإقامة")
                     : (entry.snapshot.english ? "Next prayer" : "الصلاة القادمة"))
                    .font(.system(size: 13 * s, weight: .bold)).foregroundColor(accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(prayerEmoji[entry.next.index]).font(.system(size: 26 * s))
                    Text(wNextLabel(entry))
                        .font(.system(size: 32 * s, weight: .bold))
                        .foregroundColor(WTheme.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Text(wTime(entry.next.date, entry.snapshot))
                    .font(.system(size: 36 * s, weight: .bold, design: .rounded))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if entry.config.showCountdown {
                HStack(spacing: 4) {
                    Image(systemName: "timer")
                        .font(.system(size: 14 * s, weight: .bold))
                    Text(entry.next.date, style: .timer)
                        .font(.system(size: 20 * s, weight: .bold).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundColor(accent)
                }
                Spacer(minLength: 0)
                if entry.config.showSunTimes {
                HStack(spacing: 8) {
                    Text("\(entry.snapshot.english ? "Sunrise" : "الشروق") \(wTime(entry.times.dates[1], entry.snapshot))")
                    Text("\(entry.snapshot.english ? "Maghrib" : "المغرب") \(wTime(entry.times.dates[4], entry.snapshot))")
                }
                .font(.system(size: 12.5 * s)).foregroundColor(WTheme.muted)
                .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height,
                   alignment: .leading)
        }
    }
}


// MARK: - تحرير الويدجت بالضغط المطول (iOS 17+)
// كل ويدجت موضوع له لونه وخياراته وحده، يحفظها النظام لكل
// نسخة. أقل نظام صار iOS 17 لأن AppIntentConfiguration
// (تحرير الويدجت) غير موجودة في iOS 16.

@available(iOSApplicationExtension 17.0, *)
struct PrayerSmallConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار المدينة والطقس والتاريخ الهجري والعدّاد")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: false) var glassBackground: Bool
    @Parameter(title: "إظهار المدينة", default: true) var showCity: Bool
    @Parameter(title: "إظهار الطقس", default: true) var showWeather: Bool
    @Parameter(title: "إظهار التاريخ الهجري", default: true) var showHijri: Bool
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showCity = showCity; c.showWeather = showWeather
        c.showHijri = showHijri; c.showCountdown = showCountdown
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct CarPlayConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار المدينة والطقس والعدّاد والشروق والمغرب")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: false) var glassBackground: Bool
    @Parameter(title: "إظهار المدينة", default: true) var showCity: Bool
    @Parameter(title: "إظهار الطقس", default: true) var showWeather: Bool
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    @Parameter(title: "إظهار الشروق والمغرب", default: true) var showSunTimes: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showCity = showCity; c.showWeather = showWeather
        c.showCountdown = showCountdown; c.showSunTimes = showSunTimes
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct TimesConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار المدينة والطقس والتاريخ الهجري والإقامة والعدّاد")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: false) var glassBackground: Bool
    @Parameter(title: "إظهار المدينة", default: true) var showCity: Bool
    @Parameter(title: "إظهار الطقس", default: true) var showWeather: Bool
    @Parameter(title: "إظهار التاريخ الهجري", default: true) var showHijri: Bool
    @Parameter(title: "إظهار الإقامة", default: true) var showIqama: Bool
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showCity = showCity; c.showWeather = showWeather
        c.showHijri = showHijri; c.showIqama = showIqama
        c.showCountdown = showCountdown
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct TasbihConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار التلميح")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: false) var glassBackground: Bool
    @Parameter(title: "إظهار التلميح", default: true) var showHint: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue; c.showHint = showHint
        c.glassBackground = glassBackground
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct IstighfarConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار التلميح وسهم الإعادة")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: false) var glassBackground: Bool
    @Parameter(title: "إظهار التلميح", default: true) var showHint: Bool
    @Parameter(title: "إظهار سهم الإعادة", default: true) var showReset: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showHint = showHint; c.showReset = showReset
        return c
    }
}


/// نسخ الويدجتات الزجاجية أصلًا: خيار «خلفية زجاجية» فيها
/// يبدأ مفعّلًا في تحرير الويدجت، ويقدر المستخدم يلغيه.
@available(iOSApplicationExtension 17.0, *)
struct PrayerSmallTransparentConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار المدينة والطقس والتاريخ الهجري والعدّاد")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: true) var glassBackground: Bool
    @Parameter(title: "إظهار المدينة", default: true) var showCity: Bool
    @Parameter(title: "إظهار الطقس", default: true) var showWeather: Bool
    @Parameter(title: "إظهار التاريخ الهجري", default: true) var showHijri: Bool
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showCity = showCity; c.showWeather = showWeather
        c.showHijri = showHijri; c.showCountdown = showCountdown
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct TimesTransparentConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار المدينة والطقس والتاريخ الهجري والإقامة والعدّاد")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: true) var glassBackground: Bool
    @Parameter(title: "إظهار المدينة", default: true) var showCity: Bool
    @Parameter(title: "إظهار الطقس", default: true) var showWeather: Bool
    @Parameter(title: "إظهار التاريخ الهجري", default: true) var showHijri: Bool
    @Parameter(title: "إظهار الإقامة", default: true) var showIqama: Bool
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showCity = showCity; c.showWeather = showWeather
        c.showHijri = showHijri; c.showIqama = showIqama
        c.showCountdown = showCountdown
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct TasbihTransparentConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار التلميح")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: true) var glassBackground: Bool
    @Parameter(title: "إظهار التلميح", default: true) var showHint: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue; c.showHint = showHint
        c.glassBackground = glassBackground
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct IstighfarTransparentConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("لون الويدجت والخلفية الزجاجية وإظهار التلميح وسهم الإعادة")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "خلفية زجاجية", default: true) var glassBackground: Bool
    @Parameter(title: "إظهار التلميح", default: true) var showHint: Bool
    @Parameter(title: "إظهار سهم الإعادة", default: true) var showReset: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.glassBackground = glassBackground
        c.showHint = showHint; c.showReset = showReset
        return c
    }
}

@available(iOSApplicationExtension 17.0, *)
struct LockConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "تحرير الويدجت"
    static var description = IntentDescription("إظهار العدّاد والتاريخ الهجري؛ لون شاشة القفل يتحكم به النظام")
    @Parameter(title: "اللون", default: .app) var color: WidgetColorChoice
    @Parameter(title: "إظهار العدّاد", default: true) var showCountdown: Bool
    @Parameter(title: "إظهار التاريخ الهجري", default: true) var showHijri: Bool
    var config: WidgetConfig {
        var c = WidgetConfig()
        c.colorName = color.rawValue
        c.showCountdown = showCountdown; c.showHijri = showHijri
        return c
    }
}

/// مزوّد ويدجتات المواقيت مع خيارات تحرير كل نسخة.
@available(iOSApplicationExtension 17.0, *)
struct PrayerIntentProvider<Intent: WidgetConfigurationIntent>: AppIntentTimelineProvider
where Intent: ConfigIntent {
    func placeholder(in context: Context) -> Entry {
        Provider().placeholder(in: context)
    }
    func snapshot(for configuration: Intent,
                  in context: Context) async -> Entry {
        Provider().snapshotEntry(config: configuration.config)
    }
    func timeline(for configuration: Intent,
                  in context: Context) async -> Timeline<Entry> {
        Provider().makeTimeline(config: configuration.config)
    }
}

/// مزوّد ويدجتات العدّ مع خيارات تحرير كل نسخة (خفيف كما هو).
@available(iOSApplicationExtension 17.0, *)
struct CounterIntentProvider<Intent: WidgetConfigurationIntent>: AppIntentTimelineProvider
where Intent: ConfigIntent {
    func placeholder(in context: Context) -> Entry {
        CounterProvider().make()
    }
    func snapshot(for configuration: Intent,
                  in context: Context) async -> Entry {
        CounterProvider().make(config: configuration.config)
    }
    func timeline(for configuration: Intent,
                  in context: Context) async -> Timeline<Entry> {
        CounterProvider().makeTimeline(config: configuration.config)
    }
}

@available(iOSApplicationExtension 17.0, *)
protocol ConfigIntent {
    var config: WidgetConfig { get }
}
@available(iOSApplicationExtension 17.0, *)
extension PrayerSmallConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension CarPlayConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension TimesConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension TasbihConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension IstighfarConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension PrayerSmallTransparentConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension TimesTransparentConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension TasbihTransparentConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension IstighfarTransparentConfigIntent: ConfigIntent {}
@available(iOSApplicationExtension 17.0, *)
extension LockConfigIntent: ConfigIntent {}

// ويدجت كار بلاي المخصص هو المهيأ للسيارة بخط كبير.
struct SmallWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SmallPrayer",
                               intent: PrayerSmallConfigIntent.self,
                               provider: PrayerIntentProvider<PrayerSmallConfigIntent>()) { entry in
            SmallWidgetView(entry: entry, transparent: entry.config.glassBackground)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("الصلاة القادمة – صغير")
        .description("اليوم والتاريخان الميلادي والهجري والصلاة القادمة والعدّاد والمدينة. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
/// الصلاة القادمة – زجاجي بدون إطار، بكل أحجام الصغير.
struct SmallTransparentWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SmallPrayerTransparent",
                               intent: PrayerSmallTransparentConfigIntent.self,
                               provider: PrayerIntentProvider<PrayerSmallTransparentConfigIntent>()) { entry in
            SmallWidgetView(entry: entry, transparent: entry.config.glassBackground)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("الصلاة القادمة – زجاجي")
        .description("زجاجي بدون إطار: اليوم والتاريخان والصلاة القادمة والعدّاد والمدينة. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
// دعم كار بلاي الرسمي للويدجتات (iOS 26): عائلة systemSmall وحدها.
struct CarPlayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "CarPlayPrayer",
                               intent: CarPlayConfigIntent.self,
                               provider: PrayerIntentProvider<CarPlayConfigIntent>()) { entry in
            CarPlayWidgetView(entry: entry)
                .carPlayWidgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("الصلاة القادمة – كار بلاي")
        .description("لمحة كبيرة للسيارة: الصلاة القادمة ووقتها والعدّاد والمدينة. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall])
        .containerBackgroundRemovable(true)
    }
}
struct TimesWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "TodayTimes",
                               intent: TimesConfigIntent.self,
                               provider: PrayerIntentProvider<TimesConfigIntent>()) { entry in
            TimesWidgetView(entry: entry, transparent: entry.config.glassBackground)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("مواقيت اليوم")
        .description("مواقيت الصلوات الخمس والعدّاد. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
/// مواقيت اليوم – زجاجي بدون إطار ولا حدود بطاقات، بكل الأحجام.
struct TimesTransparentWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "TodayTimesTransparent",
                               intent: TimesTransparentConfigIntent.self,
                               provider: PrayerIntentProvider<TimesTransparentConfigIntent>()) { entry in
            TimesWidgetView(entry: entry, transparent: entry.config.glassBackground)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("مواقيت اليوم – زجاجي")
        .description("زجاجي بدون إطار: مواقيت الصلوات الخمس والعدّاد. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
struct TasbihWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Tasbih",
                               intent: TasbihConfigIntent.self,
                               provider: CounterIntentProvider<TasbihConfigIntent>()) { entry in
            TasbihEntryView(entry: entry).unredacted()
        }
        .configurationDisplayName("المسبحة")
        .description("اضغط الويدجت للتسبيح بدون فتح التطبيق. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge, .accessoryCircular])
        .containerBackgroundRemovable(true)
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
                .transparentWidgetBackground()
        } else {
            TasbihWidgetView(entry: entry)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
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
        GeometryReader { geo in
            let m = min(geo.size.width, geo.size.height)
            VStack(spacing: m * 0.015) {
                // أيقونة التطبيق صغيرة أعلى العدّاد (طلب عمر)
                // دون مزاحمة النص أو العدد.
                LockAppIcon(size: m * 0.17)
                Text(entry.snapshot.english ? "Astaghfirullah" : "استغفر الله")
                    .font(.system(size: m * 0.20, weight: .bold))
                    .foregroundColor(entry.config.accent(entry.snapshot))
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .allowsTightening(true)
                Text("\(entry.snapshot.istighfarCount)")
                    .font(.system(size: m * 0.44, weight: .bold, design: .rounded))
                    .foregroundColor(WTheme.text)
                    .lineLimit(1).minimumScaleFactor(0.3)
                    .allowsTightening(true)
            }
            .padding(.horizontal, 1)
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
        }
    }
}
/// المسبحة – زجاجي بدون إطار، بكل أحجام الشاشة الرئيسية.
struct TasbihTransparentWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "TasbihTransparent",
                               intent: TasbihTransparentConfigIntent.self,
                               provider: CounterIntentProvider<TasbihTransparentConfigIntent>()) { entry in
            TasbihWidgetView(entry: entry)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("المسبحة – زجاجي")
        .description("زجاجي بدون إطار: اضغط الويدجت للتسبيح بدون فتح التطبيق. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
/// استغفر الله – زجاجي بدون إطار، بكل أحجام الشاشة الرئيسية.
struct IstighfarTransparentWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "IstighfarTransparent",
                               intent: IstighfarTransparentConfigIntent.self,
                               provider: CounterIntentProvider<IstighfarTransparentConfigIntent>()) { entry in
            IstighfarWidgetView(entry: entry)
                .widgetBackground(glass: entry.config.glassBackground)
                .unredacted()
        }
        .configurationDisplayName("استغفر الله – زجاجي")
        .description("زجاجي بدون إطار: اضغط للعدّ بدون حد، والسهم للإعادة لصفر. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
struct IstighfarWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Istighfar",
                               intent: IstighfarConfigIntent.self,
                               provider: CounterIntentProvider<IstighfarConfigIntent>()) { entry in
            IstighfarEntryView(entry: entry).unredacted()
        }
        .configurationDisplayName("استغفر الله")
        .description("اضغط الويدجت للعدّ بدون حد وبدون فتح التطبيق، والسهم للإعادة لصفر. اضغط مطولًا لتحرير اللون والخلفية الزجاجية والخيارات")
        .supportedFamilies([.systemSmall, .systemExtraLarge])
        .containerBackgroundRemovable(true)
    }
}
struct IstighfarEntryView: View {
    let entry: Entry
    var body: some View {
        // الشاشة الرئيسية فقط؛ شاشة القفل فيها المسبحة (استغفار)
        // حتى لا يتكرر الاستغفار في المنتقي.
        IstighfarWidgetView(entry: entry)
            .widgetBackground(glass: entry.config.glassBackground)
    }
}
struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "LockPrayer",
                               intent: LockConfigIntent.self,
                               provider: PrayerIntentProvider<LockConfigIntent>()) { entry in
            LockEntryView(entry: entry).unredacted()
        }
        .configurationDisplayName("الصلاة القادمة – شاشة القفل")
        .description("الصلاة القادمة ووقتها والعدّاد والتاريخ الهجري. اضغط مطولًا لتحرير الخيارات")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
        .containerBackgroundRemovable(true)
    }
}
struct LockEntryView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular: LockRectView(entry: entry)
            case .accessoryInline: LockInlineView(entry: entry)
            default: LockCircleView(entry: entry)
            }
        }
        // شاشة القفل شفافة من النظام؛ الحاوية الفارغة تعلن
        // رسميًا أنه لا خلفية للويدجت في كل أحجامها.
        .transparentWidgetBackground()
    }
}

@main
struct AlMuadhinWidgetBundle: WidgetBundle {
    var body: some Widget {
        SmallWidget()
        SmallTransparentWidget()
        CarPlayWidget()
        TimesWidget()
        TimesTransparentWidget()
        TasbihWidget()
        TasbihTransparentWidget()
        IstighfarWidget()
        IstighfarTransparentWidget()
        LockWidget()
    }
}
