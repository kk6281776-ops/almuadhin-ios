import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let next: NextPrayer
    let times: DayTimes
    let hijri: (Int, Int, Int)
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { make(Date()) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(make(Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date()
        var entries: [Entry] = []
        // كل دقيقة لست ساعات حتى يتحرك العدّاد، ثم تحديث
        for i in 0..<72 {
            entries.append(make(now.addingTimeInterval(Double(i) * 300)))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
    private func make(_ date: Date) -> Entry {
        let s = SharedStore.load()
        let tz = TimeZone(identifier: s.timeZoneID) ?? .current
        return Entry(date: date, snapshot: s,
                     next: NextPrayer.current(snapshot: s, now: date),
                     times: DayTimes.compute(snapshot: s, on: date),
                     hijri: Hijri.from(date: date, timeZone: tz, adjust: s.hijriAdjust))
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

// الويدجت الصغير: يوم/هجري/صلاة جاية ووقت وأيقونة/عدّاد/مدينة
struct SmallWidgetView: View {
    let entry: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(wWeekday(entry)).font(.caption.bold())
            Text(wHijri(entry)).font(.caption2).foregroundColor(.secondary)
            HStack(spacing: 4) {
                Image(systemName: entry.next.index == 4 || entry.next.index == 5
                      ? "moon.fill" : "sun.max.fill")
                    .foregroundColor(.orange)
                Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot))")
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(entry.next.date, style: .timer)
                .font(.title3.monospacedDigit())
            Text(entry.snapshot.city).font(.caption2).foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// ويدجت مواقيت اليوم
struct TimesWidgetView: View {
    let entry: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.snapshot.city).font(.headline)
                Spacer()
                Text(wHijri(entry)).font(.caption).foregroundColor(.secondary)
            }
            ForEach(PrayerCalc.prayers, id: \.self) { i in
                HStack {
                    Text(entry.snapshot.english ? PrayerCalc.namesEN[i] : PrayerCalc.names[i])
                        .fontWeight(i == entry.next.index ? .bold : .regular)
                    Spacer()
                    Text(wTime(entry.times.dates[i], entry.snapshot)).monospacedDigit()
                }
                .font(.subheadline)
            }
            HStack {
                Text(entry.next.isIqama ? "إقامة \(wName(entry))" : wName(entry))
                Spacer()
                Text(entry.next.date, style: .timer).monospacedDigit()
            }
            .font(.caption.bold())
        }
    }
}

// ويدجت التسبيح
struct TasbihWidgetView: View {
    let entry: Entry
    private let phrases = ["سبحان الله", "الحمد لله", "الله أكبر", "لا إله إلا الله"]
    var body: some View {
        VStack(spacing: 4) {
            Text(phrases[min(entry.snapshot.tasbihStage, 3)]).font(.headline)
            Text("\(entry.snapshot.tasbihCount)")
                .font(.system(size: 36, weight: .bold, design: .rounded))
            Text(entry.snapshot.tasbihStage == 3 ? "من 1" : "من 33")
                .font(.caption).foregroundColor(.secondary)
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
                    .font(.headline).lineLimit(1)
            }
            HStack(spacing: 6) {
                Text(entry.next.date, style: .timer).monospacedDigit()
                Text(wHijri(entry)).font(.caption)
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
                .font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(wName(entry)).font(.caption2).lineLimit(1)
        }
    }
}
struct LockInlineView: View {
    let entry: Entry
    var body: some View {
        Text("\(wName(entry)) \(wTime(entry.next.date, entry.snapshot)) • \(wHijri(entry))")
    }
}

struct SmallWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SmallPrayer", provider: Provider()) { entry in
            SmallWidgetView(entry: entry)
        }
        .configurationDisplayName("الصلاة القادمة – صغير")
        .description("اليوم والتاريخ الهجري والصلاة القادمة والعدّاد والمدينة")
        .supportedFamilies([.systemSmall])
    }
}
struct TimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayTimes", provider: Provider()) { entry in
            TimesWidgetView(entry: entry)
        }
        .configurationDisplayName("مواقيت اليوم")
        .description("مواقيت الصلوات الخمس والعدّاد")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
struct TasbihWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Tasbih", provider: Provider()) { entry in
            TasbihWidgetView(entry: entry)
        }
        .configurationDisplayName("المسبحة")
        .description("عدّاد التسبيح الحالي")
        .supportedFamilies([.systemSmall, .accessoryCircular])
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
        TimesWidget()
        TasbihWidget()
        LockWidget()
    }
}
